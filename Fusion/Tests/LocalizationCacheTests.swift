//
//  Created by Diney Bomfim on 11/12/26.
//

import Foundation
import Testing
#if canImport(CoreText)
import CoreText
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(UIKit)
import UIKit
#endif
@testable import Fusion

// MARK: - Definitions -

private final class CountingBundle: Bundle, @unchecked Sendable {
	
	let pathLookups = ThreadSafe(wrappedValue: 0)
	let urlLookups = ThreadSafe(wrappedValue: 0)
	let stringLookups = ThreadSafe(wrappedValue: 0)
	
	override func path(forResource name: String?, ofType ext: String?) -> String? {
		pathLookups.mutate { $0 += 1 }
		return super.path(forResource: name, ofType: ext)
	}
	
	override func url(forResource name: String?, withExtension ext: String?) -> URL? {
		urlLookups.mutate { $0 += 1 }
		return super.url(forResource: name, withExtension: ext)
	}
	
	override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
		stringLookups.mutate { $0 += 1 }
		return super.localizedString(forKey: key, value: value, table: tableName)
	}
}

private struct RuntimeBundle {
	
	let container: URL
	let root: URL
	let table: String
	
	var bundle: Bundle? { Bundle(path: root.path) }
	
	init(table: String = "Runtime\(UUID().uuidString.prefix(8))", folder: String = "Bundle") {
		self.container = FileManager.default.temporaryDirectory.appendingPathComponent("LocalizationCache-\(UUID().uuidString)")
		self.root = container.appendingPathComponent(folder)
		self.table = table
	}
	
	func write(_ strings: [String : String], language: String) throws {
		let folder = root.appendingPathComponent("\(language).lproj")
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		let content = strings.map { "\"\($0.key)\" = \"\($0.value)\";" }.joined(separator: "\n")
		try Data(content.utf8).write(to: folder.appendingPathComponent("\(table).strings"), options: .atomic)
	}
	
	func writePlural(key: String, one: String, other: String, language: String) throws {
		let folder = root.appendingPathComponent("\(language).lproj")
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		let plist: [String : Any] = [
			key: [
				"NSStringLocalizedFormatKey": "%#@items@",
				"items": [
					"NSStringFormatSpecTypeKey": "NSStringPluralRuleType",
					"NSStringFormatValueTypeKey": "d",
					"one": one,
					"other": other
				]
			]
		]
		let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
		try data.write(to: folder.appendingPathComponent("\(table).stringsdict"), options: .atomic)
	}
	
	func cleanUp() {
		try? FileManager.default.removeItem(at: container)
	}
}

// MARK: - Type -

extension FusionSuite {
	
	@Suite
	struct LocalizationCacheTests {
		
		private func withHint<T>(_ runtime: RuntimeBundle, _ body: () throws -> T) rethrows -> T {
			let previous = Bundle.hints
			if let bundle = runtime.bundle { Bundle.registering(bundle, at: 0) }
			defer {
				Bundle.hints = previous
				Bundle.flushCachedLanguages()
				runtime.cleanUp()
			}
			return try body()
		}
		
		@Test
		func localized_WithANocacheTable_ShouldReadRuntimeUpdatesWithoutAFlush() throws {
			let runtime = RuntimeBundle(table: "Runtime\(UUID().uuidString.prefix(8)).nocache")
			try runtime.write(["greeting": "Hello"], language: "en")
			
			try withHint(runtime) {
				#expect("greeting".localized(for: "en", table: runtime.table) == "Hello")
				
				try runtime.write(["greeting": "Hi there", "late": "Late"], language: "en")
				#expect("greeting".localized(for: "en", table: runtime.table) == "Hi there")
				#expect("late".localized(for: "en", table: runtime.table) == "Late")
			}
		}
		
		@Test
		func localized_WithDifferentLanguages_ShouldSwitchTheResult() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["greeting": "Hello"], language: "en")
			try runtime.write(["greeting": "Marhaba"], language: "ar")
			
			withHint(runtime) {
				#expect("greeting".localized(for: "en", table: runtime.table) == "Hello")
				#expect("greeting".localized(for: "ar", table: runtime.table) == "Marhaba")
				#expect("greeting".localized(for: "en", table: runtime.table) == "Hello")
			}
		}
		
		@Test
		func localized_WithCount_ShouldStillPluralize() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["unused": "unused"], language: "en")
			try runtime.writePlural(key: "items_count", one: "%d item", other: "%d items", language: "en")
			
			withHint(runtime) {
				#expect("items_count".localized(for: "en", count: 1, table: runtime.table) == "1 item")
				#expect("items_count".localized(for: "en", count: 5, table: runtime.table) == "5 items")
				#expect("items_count".localized(for: "en", count: 1, table: runtime.table) == "1 item")
			}
		}
		
		@Test
		func localized_FromCache_ShouldKeepTheOriginalKey() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["greeting": "Hello", "escaped": "Hello &amp;amp; welcome\\\\"], language: "en")
			
			withHint(runtime) {
				let first = "greeting".localized(for: "en", table: runtime.table)
				let second = "greeting".localized(for: "en", table: runtime.table)
				#expect(first == second)
				#expect(first.originalKey == "greeting")
				#expect(second.originalKey == "greeting")
				
				let escaped = "escaped".localized(for: "en", table: runtime.table)
				#expect(escaped == "escaped".localized(for: "en", table: runtime.table))
				#expect(!escaped.contains("amp;"))
				#expect(!escaped.contains("\\"))
			}
		}
		
		@Test
		func localized_WhenAMissIsCachedAndAHintIsRegistered_ShouldFindTheNewString() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["late_key": "Late value"], language: "en")
			let previous = Bundle.hints
			defer {
				Bundle.hints = previous
				Bundle.flushCachedLanguages()
				runtime.cleanUp()
			}
			
			#expect("late_key".localized(for: "en", table: runtime.table) == "late_key")
			#expect("late_key".localized(for: "en", table: runtime.table) == "late_key")
			
			if let bundle = runtime.bundle { Bundle.registering(bundle, at: 0) }
			#expect("late_key".localized(for: "en", table: runtime.table) == "Late value")
		}
		
		@Test
		func localized_WithTheKeyInAHintAndInALoadedBundle_ShouldPreferTheHint() throws {
			let loaded = RuntimeBundle()
			let hinted = RuntimeBundle(table: loaded.table)
			defer { loaded.cleanUp() }
			try loaded.write(["shared_key": "From loaded bundle"], language: "en")
			try hinted.write(["shared_key": "From hint"], language: "en")
			_ = try #require(loaded.bundle)
			
			withHint(hinted) {
				#expect("shared_key".localized(for: "en", table: loaded.table) == "From hint")
			}
		}
		
		@Test
		func allOthers_ShouldSkipSystemBundles() {
			#expect(!Bundle.allOthers.contains { $0.bundlePath.contains("/System/Library/") })
		}
		
		@Test
		func hints_ByDefault_ShouldHoldTheMainBundle() {
			#expect(Bundle.hints.contains(Bundle.main))
		}
		
		@Test
		func url_WithAFileInAHintAndInTheMainBundle_ShouldPreferTheHint() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["unused": "unused"], language: "en")
			let file = runtime.root.appendingPathComponent("Info.plist")
			try PropertyListSerialization.data(fromPropertyList: [String : String](), format: .xml, options: 0).write(to: file)
			
			withHint(runtime) {
				#expect(Bundle.url(named: "Info.plist")?.resolvingSymlinksInPath() == file.resolvingSymlinksInPath())
				if let main = Bundle.main.url(forResource: "Info.plist", withExtension: nil), let hint = runtime.bundle {
					#expect(Bundle.url(named: "Info.plist", bundle: .main) == main)
					Bundle.hints.removeAll { $0 == hint }
					Bundle.registering(hint)
					#expect(Bundle.url(named: "Info.plist") == main)
				}
			}
		}
		
		@Test
		func allOthers_WithABundleCreatedAfterTheFirstRead_ShouldAddItOnceAtTheEnd() throws {
			let runtime = RuntimeBundle()
			defer { runtime.cleanUp() }
			let before = Bundle.allOthers
			
			try runtime.write(["unused": "unused"], language: "en")
			let bundle = try #require(runtime.bundle)
			let after = Bundle.allOthers
			
			#expect(!before.contains(bundle))
			#expect(Array(after.prefix(before.count)) == before)
			#expect(after.filter { $0 == bundle }.count == 1)
			#expect(Bundle.allOthers.filter { $0 == bundle }.count == 1)
		}
		
		@Test
		func localized_WithABundleCreatedAfterTheFirstLookup_ShouldFindOnlyKeysNotMissedBefore() throws {
			let runtime = RuntimeBundle()
			defer {
				Bundle.flushCachedLanguages()
				runtime.cleanUp()
			}
			#expect("missed_before".localized(for: "en", table: runtime.table) == "missed_before")
			
			try runtime.write(["missed_before": "Too late", "never_looked_up": "Found"], language: "en")
			_ = try #require(runtime.bundle)
			
			#expect("never_looked_up".localized(for: "en", table: runtime.table) == "Found")
			#expect("missed_before".localized(for: "en", table: runtime.table) == "missed_before")
			
			Bundle.flushCachedLanguages()
			#expect("missed_before".localized(for: "en", table: runtime.table) == "Too late")
		}
		
		@Test
		func localized_OnASecondLookup_ShouldComeFromTheCache() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["first": "One", "second": "Two"], language: "en")
			let root = try #require(CountingBundle(path: runtime.root.path))
			let english = try #require(CountingBundle(path: runtime.root.appendingPathComponent("en.lproj").path))
			
			withHint(runtime) {
				#expect("first".localized(for: "en", table: runtime.table) == "One")
				#expect(root.pathLookups.wrappedValue == 1)
				#expect(english.stringLookups.wrappedValue == 1)
				
				#expect("first".localized(for: "en", table: runtime.table) == "One")
				#expect(english.stringLookups.wrappedValue == 1)
				
				#expect("second".localized(for: "en", table: runtime.table) == "Two")
				#expect(root.pathLookups.wrappedValue == 1)
				#expect(english.stringLookups.wrappedValue == 2)
				
				#expect("absent".localized(for: "en", table: runtime.table) == "absent")
				#expect("absent".localized(for: "en", table: runtime.table) == "absent")
				#expect(english.stringLookups.wrappedValue == 3)
			}
		}
		
#if canImport(SwiftUI)
		@Test
		func anyColor_OnASecondCall_ShouldComeFromTheCache() {
			let name = "cached-\(UUID().uuidString)"
#if canImport(UIKit) && !os(watchOS)
			InMemoryCache.set(key: "UIColor-\(name)", reference: Bundle.resourceReference, newValue: UIColor.red)
			#expect(UIColor.anyColor(named: name) == .red)
#else
			InMemoryCache.set(key: "Color-\(name)", reference: Bundle.resourceReference, newValue: Color.red)
			#expect(Color.anyColor(named: name) == .red)
#endif
		}
		
		@Test
		func anyColor_WhenAHintIsRegisteredOrTheCacheIsFlushed_ShouldLookUpAgain() throws {
			let name = "cached-\(UUID().uuidString)"
			let runtime = RuntimeBundle()
			try runtime.write(["unused": "unused"], language: "en")
#if canImport(UIKit) && !os(watchOS)
			let store = { _ = InMemoryCache.set(key: "UIColor-\(name)", reference: Bundle.resourceReference, newValue: UIColor.red) }
			let isCached = { UIColor.anyColor(named: name) == .red }
#else
			let store = { _ = InMemoryCache.set(key: "Color-\(name)", reference: Bundle.resourceReference, newValue: Color.red) }
			let isCached = { Color.anyColor(named: name) == .red }
#endif
			store()
			#expect(isCached())
			
			withHint(runtime) {
				#expect(!isCached())
				store()
				#expect(isCached())
				
				Bundle.flushCachedLanguages()
				#expect(!isCached())
			}
		}
#endif
		
#if canImport(UIKit) && !os(watchOS)
		@Test
		func anyImage_OnASecondCall_ShouldComeFromTheCache() {
			let name = "bolt.shield"
			InMemoryCache.flush(key: "UIImage-\(name)")
			
			let first = UIImage.anyImage(named: name)
			#expect(first.size != .zero)
			let stored: UIImage? = InMemoryCache.get(key: "UIImage-\(name)", reference: Bundle.resourceReference)
			#expect(stored === first)
			#expect(UIImage.anyImage(named: name) === first)
			#expect(UIImage.anyImageNonTrait(named: name) === first)
		}
		
		@Test
		func anyImage_WhenAHintIsRegistered_ShouldUseTheImageOfTheNewHint() throws {
			let name = "hinted-\(UUID().uuidString)"
			let first = RuntimeBundle()
			let second = RuntimeBundle()
			for (runtime, side) in [(first, 2.0), (second, 4.0)] {
				try runtime.write(["unused": "unused"], language: "en")
				let format = UIGraphicsImageRendererFormat()
				format.scale = 1
				let data = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { _ in }
				try data.write(to: runtime.root.appendingPathComponent("\(name).png"))
			}
			
			withHint(first) {
				#expect(UIImage.anyImage(named: name).size.width == 2)
				withHint(second) {
					#expect(UIImage.anyImage(named: name).size.width == 4)
				}
			}
		}
		
		@Test
		func fontName_OnASecondRead_ShouldComeFromTheCache() throws {
			let runtime = RuntimeBundle()
			let file = "\(runtime.table).ttf"
			try runtime.write(["unused": "unused"], language: "en")
			let source = try #require(CTFontCopyAttribute(CTFontCreateWithName("Arial" as CFString, 12, nil), kCTFontURLAttribute) as? URL)
			try FileManager.default.copyItem(at: source, to: runtime.root.appendingPathComponent(file))
			let root = try #require(CountingBundle(path: runtime.root.path))
			
			withHint(runtime) {
				let loader = FontLoader(file: file, size: 12)
				let first = loader.fontName
				#expect(!first.isEmpty)
				let lookups = root.urlLookups.wrappedValue
				#expect(lookups > 0)
				
				#expect(loader.fontName == first)
				#expect(root.urlLookups.wrappedValue == lookups)
				
				Bundle.hints = Bundle.hints
				#expect(loader.fontName == first)
				#expect(root.urlLookups.wrappedValue == lookups + 1)
				#expect(loader.fontName == first)
				#expect(root.urlLookups.wrappedValue == lookups + 1)
			}
		}
#endif
		
		@Test
		func localized_WithAHintInASystemLibraryPath_ShouldStillResolve() throws {
			let runtime = RuntimeBundle(folder: "System/Library/Hint")
			try runtime.write(["system_hint_key": "From system path"], language: "en")
			
			try withHint(runtime) {
				let bundle = try #require(runtime.bundle)
				#expect(bundle.bundlePath.contains("/System/Library/"))
				#expect(Bundle.allAvailable.contains(bundle))
				#expect("system_hint_key".localized(for: "en", table: runtime.table) == "From system path")
			}
		}
		
		@Test
		func localized_WhenTheLocalizableTableChanges_ShouldUseTheNewTable() throws {
			let runtime = RuntimeBundle()
			try runtime.write(["table_key": "From table"], language: "en")
			let previousTable = String.localizableTable
			defer { String.localizableTable = previousTable }
			
			try withHint(runtime) {
				String.localizableTable = "Missing\(UUID().uuidString.prefix(8))"
				#expect("table_key".localized(for: "en") == "table_key")
				String.localizableTable = runtime.table
				#expect("table_key".localized(for: "en") == "From table")
				_ = try #require(runtime.bundle)
			}
		}
		
		@Test
		func localized_WhenTheSystemLocaleChanges_ShouldFlushTheCache() {
			_ = "locale_key".localized(for: "en")
			let generation = Bundle.localizedGeneration
			
			NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
			
			#expect(Bundle.localizedGeneration != generation)
		}
		
		@Test
		func preferredLanguage_WhenTheLanguageSetChanges_ShouldResolveAgain() throws {
			let previous = Bundle.languageSet
			defer { Bundle.languageSet = previous }
			let first = try #require(Locale.preferredLanguages.first)
			let expected = first.matchingLanguage(in: [first]) ?? "en"
			
			Bundle.languageSet = []
			#expect(Locale.preferredLanguage == "en")
			#expect(Locale.preferredLocale.identifier == "en")
			
			Bundle.languageSet = [first]
			#expect(Locale.preferredLanguage == expected)
			#expect(Locale.preferredLocale.identifier == Locale(identifier: expected).identifier)
			
			Bundle.languageSet = previous
			let restored = Locale.preferredLanguages.firstMap({ $0.matchingLanguage(in: previous) }) ?? "en"
			#expect(Locale.preferredLanguage == restored)
		}
		
		@Test
		func normalizingDecimals_InARightToLeftLanguage_ShouldKeepTheDigitOrder() {
			let previousSet = Bundle.languageSet
			let previousLanguages = UserDefaults.standard.object(forKey: "AppleLanguages")
			defer {
				Bundle.languageSet = previousSet
				UserDefaults.standard.set(previousLanguages, forKey: "AppleLanguages")
			}
			UserDefaults.standard.set(["ar"], forKey: "AppleLanguages")
			Bundle.languageSet = ["ar"]
			
			#expect(Locale.preferredLocale.isRTL)
			#expect("1,234.56".normalizingDecimals(locale: Locale(identifier: "en_US")) == "1234.56")
		}
	}
}
