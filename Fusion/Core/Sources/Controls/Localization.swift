//
//  Created by Diney Bomfim on 6/13/23.
//

import Foundation

// MARK: - Extension - NotificationCenter

/// Notification helpers used by the localization system.
public extension NotificationCenter {
	
	/// Posts a notification with the given name and object on a notification center.
	///
	/// This is a shortcut for `center.post(name:object:)`. It posts on `NotificationCenter.default` unless another center is given.
	///
	/// - Parameters:
	///   - name: The notification name.
	///   - object: The object associated with the notification. The default value is `nil`.
	///   - center: The center on which the notification will be posted. The default value is `default`.
	/// - Complexity: O(*n*), where *n* is the number of observers registered for `name`.
	static func post(_ name: Notification.Name, object: Any? = nil, on center: NotificationCenter = .default) {
		center.post(name: name, object: object)
	}
}

// MARK: - Extension - Bundle

/// Localized string lookup with cached language bundles and custom language hints.
public extension Bundle {

// MARK: - Properties
	
	private struct LocalizedKey : Hashable {
		let language: String
		let key: String
		let table: String?
	}
	
	private struct LocalizedCache {
		var generation: Int = 0
		var values: [LocalizedKey : String?] = [:]
	}
	
	private struct ScannedBundles {
		var loaded: [Bundle] = []
		var localizable: [Bundle] = []
	}
	
	private static let scannedBundles = ThreadSafe<ScannedBundles>(wrappedValue: .init())
	
	private static let localizedLimit: Int = 8_192
	
	private static let cachedLanguages = ThreadSafe<[String : [Bundle]]>(wrappedValue: [:])
	
	private static let localizedCache = ThreadSafe<LocalizedCache>(wrappedValue: .init())
	
	private static let localeObserver: NSObjectProtocol = NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification,
																									object: nil,
																									queue: nil) { _ in
		flushLocalizedStrings()
	}
	
	private static let hintsStorage = ThreadSafe<[Bundle]>(wrappedValue: [])
	
	/// The bundles scanned first when resolving localized resources, such as language, image, or URL bundles.
	///
	/// Setting `hints` clears the localized string cache, so the new order applies to the next lookup. Use ``registering(_:at:)`` to add one bundle without replacing the whole array.
	/// - Complexity: O(1) to read the array. Setting it costs time proportional to the number of cached strings, which is at most 8,192.
	static var hints: [Bundle] {
		get { hintsStorage.wrappedValue }
		set {
			hintsStorage.wrappedValue = newValue
			flushLocalizedStrings()
		}
	}
	
	/// Returns the bundles from `Bundle.allBundles` followed by `Bundle.allFrameworks`.
	///
	/// Each read builds a new array, so store the result if you read it in a loop.
	/// - Complexity: O(*b*), where *b* is the number of loaded bundles and frameworks.
	static var allOthers: [Bundle] { allBundles + allFrameworks }
	
	/// Returns ``hints``, then `Bundle.allBundles`, then `Bundle.allFrameworks`. ``localizedString(language:key:table:)`` follows this order but skips Apple system bundles that are not in ``hints``.
	///
	/// Each read builds a new array, so store the result if you read it in a loop.
	/// - Complexity: O(*h* + *b*), where *h* is the number of ``hints`` and *b* is the number of loaded bundles and frameworks.
	static var allAvailable: [Bundle] { hints + allOthers }
	
	internal static var localizableBundles: [Bundle] {
		let loaded = allOthers
		var scanned = scannedBundles.wrappedValue
		if scanned.loaded != loaded {
			scanned = .init(loaded: loaded, localizable: loaded.filter { !$0.bundlePath.contains("/System/Library/") })
			scannedBundles.wrappedValue = scanned
		}
		return hints + scanned.localizable
	}
	
	/// The language codes that the main bundle ships localizations for, such as `"en"` or `"ar"`.
	///
	/// The set is built once, the first time it is read, from `Bundle.main.localizations`. `Locale.preferredLanguage` matches the user's languages against it.
	static var languageSet: Set<String> = { Set(main.localizations) }()
	
// MARK: - Exposed Methods
	
	/// Clears the language bundles and the localized string cache.
	///
	/// Call it when the bundles that provide localizations change at runtime. The next lookup scans the bundles again.
	/// - Complexity: O(*k*), where *k* is the number of cached strings, because the string cache is cleared.
	static func flushCachedLanguages() {
		cachedLanguages.wrappedValue = [:]
		flushLocalizedStrings()
	}
	
	internal static var localizedGeneration: Int { localizedCache.wrappedValue.generation }
	
	internal static func flushLocalizedStrings() {
		localizedCache.mutate {
			$0.generation &+= 1
			$0.values.removeAll(keepingCapacity: true)
		}
	}
	
	/// Returns the `<code>.lproj` bundle inside the receiver, or `nil` if that folder does not exist.
	///
	/// The folder is located with `path(forResource:ofType:)`, so each call checks the file system.
	///
	/// - Parameter languageCode: The language code for the desired language resource.
	/// - Returns: The bundle containing the language resource if found, otherwise `nil`.
	func languages(for code: String) -> Bundle? {
		guard let resourcePath = path(forResource: code, ofType: "lproj") else { return nil }
		return .init(path: resourcePath)
	}
	
	/// Returns the localized string for a key in a table of this bundle.
	///
	/// Returns `nil` when the table has no value for the key, or when the value is empty or equal to the key itself. This method does not use the Fusion cache. For the cached lookup, see `String.localized(for:count:table:)`.
	///
	/// - Parameters:
	///   - key: The key for a string in the specified table.
	///   - table: The receiver's string table to search.
	/// - Returns: A localized version of the string, or `nil` if the key is not found.
	func localizedString(forKey key: String, table: String?) -> String? {
		let value = localizedString(forKey: key, value: nil, table: table)
		return !(value.isEmpty || value == key) ? value : nil
	}
	
	/// Returns the localized string for a key in the `<language>.lproj` folder of this bundle.
	///
	/// A successful lookup records the language bundle in the language cache, so later lookups for the same language check it first.
	///
	/// - Parameters:
	///   - language: The language code alpha-2.
	///   - key: The key for a string in the specified table.
	///   - table: The receiver's string table to search.
	/// - Returns: A localized version of the string designated by `key`, `table`, and the language `code`, or `nil` if the key is not found.
	func localizedString(language: String, key: String, table: String?) -> String? {
		guard
			let languageBundle = languages(for: language),
			let value = languageBundle.localizedString(forKey: key, table: table)
		else { return nil }
		Self.cachedLanguages.mutate { $0[language, default: []].appendOnce(languageBundle) }
		return value
	}
	
	/// Returns the localized string for a key, searching every bundle the app can see.
	///
	/// The search checks the language cache, then the bundles in ``hints``, then the rest of ``allAvailable``, skipping Apple system bundles that are not in ``hints``. The first bundle that has a value wins. Results, including misses, are cached by language, key, and table, up to 8,192 entries. When the cache is full it is cleared.
	///
	/// The cache is cleared when the locale changes, when ``hints`` or `String.localizableTable` is set, or when ``flushCachedLanguages()`` is called. A table name that contains `nocache` skips the cache.
	///
	/// - Parameters:
	///   - language: The language code alpha-2.
	///   - key: The localization key.
	///   - table: The string table file.
	/// - Returns: The localized string, or `nil` if no bundle has a value for the key.
	/// - Complexity: O(1) on a cache hit. On a miss the cost is O(*b*), where *b* is the number of bundles scanned, with one string table lookup per bundle.
	/// - Important: Safe to call from any thread. The caches are guarded by ``ThreadSafe``. Add `nocache` to the table name to bypass the cache.
	/// - SeeAlso: [Apple Loading String Resources Documentation](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/LoadingResources/Strings/Strings.html#//apple_ref/doc/uid/10000051i-CH6-97055-CJBFDJGF)
	static func localizedString(language: String, key: String, table: String?) -> String? {
		guard table?.contains("nocache") != true else { return lookUpLocalizedString(language: language, key: key, table: table) }
		_ = localeObserver
		let cacheKey = LocalizedKey(language: language, key: key, table: table)
		let lookup = localizedCache.mutate { ($0.values[cacheKey], $0.generation) }
		if let cached = lookup.0 { return cached }
		
		let resolved = lookUpLocalizedString(language: language, key: key, table: table)
		
		localizedCache.mutate {
			guard $0.generation == lookup.1 else { return }
			if $0.values.count >= localizedLimit { $0.values.removeAll(keepingCapacity: true) }
			$0.values[cacheKey] = .some(resolved)
		}
		return resolved
	}
	
	private static func lookUpLocalizedString(language: String, key: String, table: String?) -> String? {
		let value = cachedLanguages.wrappedValue[language]?.firstMap({ $0.localizedString(forKey: key, table: table) })
		let find: (Bundle) -> String? = { $0.localizedString(language: language, key: key, table: table) }
		return value ?? hints.firstMap(find) ?? localizableBundles.firstMap(find)
	}
	
	/// Adds a bundle to ``hints`` so that it is scanned first when resolving localized resources.
	///
	/// A bundle already in ``hints`` is not added twice. When `index` is given, the existing entry is moved to that position. The localized string cache is cleared.
	///
	/// - Parameters:
	///   - bundle: The bundle to register.
	///   - index: Optional position in ``hints``. When `nil`, the bundle is appended once at the end.
	/// - Returns: The same `bundle`, for call chaining.
	/// - Complexity: O(*h*), where *h* is the number of ``hints``, because the uniqueness check scans the array.
	@discardableResult
	static func registering(_ bundle: Bundle, at index: Int? = nil) -> Bundle {
		hintsStorage.mutate { hints in
			if let index {
				hints.insertOnce(bundle, at: index)
			} else {
				hints.appendOnce(bundle)
			}
		}
		flushLocalizedStrings()
		return bundle
	}
}

// MARK: - Extension - Bundle

/// Localized key helpers and language matching for strings.
public extension String {

// MARK: - Properties
	
	private static var tableKey: UInt8 = 1
	
	private static let localizableTableStorage = ThreadSafe<String?>(wrappedValue: nil)
	
	/// The string table that ``localized(for:count:table:)`` uses by default.
	///
	/// `nil`, the default, means the system's standard `Localizable` table. Setting this value clears the localized string cache.
	static var localizableTable: String? {
		get { localizableTableStorage.wrappedValue }
		set {
			localizableTableStorage.wrappedValue = newValue
			Bundle.flushLocalizedStrings()
		}
	}
	
	/// The first two characters of the receiver, lowercased.
	///
	/// Use it to reduce a locale identifier such as `"en-US"` to its ISO 639-1 language code, `"en"`.
	/// - Complexity: O(1).
	var codeISO2: String { prefix(2).lowercased() }
	
	/// Returns this identifier if `set` contains it, otherwise its two-letter code if `set` contains that.
	///
	/// For example, `"zh-TW"` matches a set that contains `"zh-TW"`, and `"en-US"` matches a set that contains `"en"`.
	///
	/// - Parameter set: The language codes to match against, such as `Bundle.languageSet`.
	/// - Returns: The matching code, or `nil` if neither form is in `set`.
	/// - Complexity: O(1) on average.
	func matchingLanguage(in set: Set<String>) -> String? { [self, codeISO2].first(where: set.contains) }
	
	/// The key that this string was localized from, or `nil` if the string was not localized.
	///
	/// ``localized(for:count:table:)`` stores the original key on the returned string. Localizing that result again keeps the first key.
	var originalKey: String? {
		get { objc_getAssociatedObject(self, &String.tableKey) as? String }
		set { objc_setAssociatedObject(self, &String.tableKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
	}
	
// MARK: - Protected Methods
	
// MARK: - Exposed Methods
	
	/// Shorthand for ``localized(for:count:table:)``, so that `myKey(for: "pt")` returns the Portuguese value of `myKey`.
	///
	/// - Parameters:
	///   - locale: The iso code for the given locale, matching a valid language folder (lproj). By default it's `preferredLanguage`.
	///   - count: Optional count value used for pluralization via `.stringsdict` files. If `nil`, returns regular localized string.
	/// - Returns: The localized version of the string key (pluralized if count is provided) or the key itself
	func callAsFunction(for locale: String = Locale.preferredLanguage, count: Int? = nil) -> String { localized(for: locale, count: count) }
	
	/// Returns the localized version of the string for a language, optionally pluralized.
	///
	/// The lookup uses `Bundle.localizedString(language:key:table:)` and defaults to the user's language, `Locale.preferredLanguage`.
	/// When `count` is provided, the value is formatted from a `.stringsdict` entry. The result has `amp;` and backslashes removed, and ``originalKey`` is set to the receiver's original key.
	/// If no value is found, the receiver itself is returned.
	///
	/// - Parameters:
	///   - locale: The iso code for the given locale, matching a valid language folder (lproj). By default it's `preferredLanguage`.
	///   - count: Optional count value used for pluralization. If `nil`, returns regular localized string.
	///   - table: The string table to search. Defaults to ``localizableTable``, which is `nil` unless you set it.
	/// - Returns: The localized string (pluralized if `count` is provided), or the receiver if no value is found.
	/// - Complexity: O(1) on a cache hit. The `testLocalized` benchmark measures 886 ns per call on macOS in the 2.1.1 baseline.
	/// - SeeAlso: `Bundle.localizedString(language:key:table:)` and `Locale.preferredLanguage`.
	func localized(for locale: String = Locale.preferredLanguage, count: Int? = nil, table: String? = .localizableTable) -> String {
		guard var string = Bundle.localizedString(language: locale, key: self, table: table) else { return self }
		if let count = count { string = String.localizedStringWithFormat(string, count) }
		string.originalKey = originalKey ?? self
		return string.replacingOccurrences(of: "amp;", with: "").replacingOccurrences(of: "\\", with: "")
	}
}

// MARK: - Extension - Locale

/// Locale helpers for the preferred language and region, text direction, and currency groups.
public extension Locale {

// MARK: - Properties
	
	private struct PreferredResolution {
		let languages: [String]
		let languageSet: Set<String>
		let language: String
		let locale: Locale
	}
	
	private static let preferredResolution = ThreadSafe<PreferredResolution?>(wrappedValue: nil)
	
	private static var resolvedPreferred: PreferredResolution {
		let languages = Locale.preferredLanguages
		let languageSet = Bundle.languageSet
		if let cached = preferredResolution.wrappedValue, cached.languages == languages, cached.languageSet == languageSet { return cached }
		let language = languages.firstMap({ $0.matchingLanguage(in: languageSet) }) ?? "en"
		let resolution = PreferredResolution(languages: languages, languageSet: languageSet, language: language, locale: Locale(identifier: language))
		preferredResolution.wrappedValue = resolution
		return resolution
	}
	
	/// A locale with the identifier `UTC`. Use it for formats that must not depend on the device's region.
	static var utc: Locale { Locale(identifier: "UTC") }
	
	/// The user's preferred language code that the app has a localization for, such as `"en"` or `"zh-TW"`.
	///
	/// The value is the first of `Locale.preferredLanguages` that matches a language in `Bundle.languageSet`. It falls back to `"en"` when nothing matches. Most values are two-letter codes. A regional code is returned only when the app has a localization for that exact region.
	/// - Complexity: O(*p*), where *p* is the number of preferred languages. Each read compares the current list with the cached one, and a new value is resolved only when the list or `Bundle.languageSet` changes.
	/// - SeeAlso: [ISO 639-1](https://en.wikipedia.org/wiki/ISO_639-1)
	static var preferredLanguage: String { resolvedPreferred.language }

	/// The two-letter, lowercase language code of ``preferredLanguage``, such as `"en"` or `"zh"`.
	///
	/// Unlike ``preferredLanguage``, a regional code such as `"zh-TW"` becomes `"zh"`.
	/// - SeeAlso: [ISO 639-1](https://en.wikipedia.org/wiki/ISO_639-1)
	static var preferredLanguageCodeISO2: String { preferredLanguage.codeISO2 }
	
	/// The locale for ``preferredLanguage``, created with `Locale(identifier:)`.
	///
	/// The locale is cached together with the language resolution. The `testPreferredLocale` benchmark measures 828 ns per read on macOS in the 2.1.1 baseline.
	/// - Complexity: Same as ``preferredLanguage``.
	static var preferredLocale: Locale { resolvedPreferred.locale }
	
	/// The language code of this locale without its region, such as `"en"` for `en_US` or `"ar"` for `ar_AE`.
	///
	/// Returns an empty string when the locale has no language.
	/// - SeeAlso: [BCP 47](https://en.wikipedia.org/wiki/BCP_47)
	var languageIdentifier: String { language.languageCode?.identifier ?? "" }
	
	/// The first two lowercase characters of ``languageIdentifier``, which is the ISO 639-1 code for most languages.
	/// - SeeAlso: [ISO 639-1](https://en.wikipedia.org/wiki/ISO_639-1)
	var languageCodeISO2: String { languageIdentifier.codeISO2 }
	
	/// The region subtag of this locale, such as `"US"`, `"DE"`, or `"AE"`.
	///
	/// Returns an empty string if the locale has no region.
	/// - SeeAlso: [BCP 47](https://en.wikipedia.org/wiki/BCP_47)
	var regionIdentifier: String { region?.identifier ?? "" }

	/// The first two characters of ``regionIdentifier``, lowercased, such as `"us"`.
	///
	/// Unlike ``regionIdentifier``, the value is lowercase. ``adjusted(language:)`` uses it to build identifiers such as `"ar_us"`.
	/// - SeeAlso: [ISO 3166-1](https://en.wikipedia.org/wiki/ISO_3166-1)
	var regionCodeISO2: String { regionIdentifier.prefix(2).lowercased() }
	
	/// `true` when the locale's language is not left to right, such as Arabic or Hebrew.
	///
	/// The value is `true` for right-to-left languages, and for any other direction that is not left to right.
	var isRTL: Bool { language.characterDirection != .leftToRight }
	
	/// All available locales grouped by their uppercase currency code, such as `"USD"`.
	///
	/// The dictionary is built once, the first time it is read, from `Locale.availableIdentifiers`. Use it with ``init(currencyCode:languageCode:)``.
	/// - Complexity: O(*n*) once, where *n* is the number of available identifiers.
	static let currencyGroups: [String : [Locale]] = {
		let allLocales = Locale.availableIdentifiers.map(Locale.init)
		return .init(grouping: allLocales) { $0.currencyIdentifier.uppercased() }
	}()
	
	/// Creates a locale that uses the given currency.
	///
	/// Among the locales that use `currencyCode`, the first one whose language matches `languageCode` is chosen. If none matches, the first locale with that currency is used.
	///
	/// - Parameter currencyCode: The currency code to use for initializing the Locale.
	/// - Parameter languageCode: A given language to be used as hint in the search. Serves only as hint and not guarantee.
	/// - Returns: A Locale instance that matches the provided currency code, or nil if no match is found.
	/// - Complexity: O(*m*), where *m* is the number of locales that use the currency.
	init?(currencyCode: String, languageCode: String = Locale.preferredLanguage) {
		let locales = Locale.currencyGroups[currencyCode.uppercased()]
		guard let locale = locales?.first(where: { languageCode.contains($0.languageCodeISO2) }) ?? locales?.first else { return nil }
		self = locale
	}
	
	/// Returns a copy of this locale with a different language and the same region.
	///
	/// The new identifier is the language, an underscore, and the lowercase region, such as `"ar_us"`.
	///
	/// - Parameter language: A new language code. The default is ``preferredLanguageCodeISO2``
	/// - Returns: A new Locale.
	func adjusted(language: String = Locale.preferredLanguageCodeISO2) -> Self { .init(identifier: "\(language.lowercased())_\(regionCodeISO2)") }
}
