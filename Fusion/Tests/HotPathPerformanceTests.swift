//
//  Created by Diney Bomfim on 11/12/26.
//

import XCTest
#if canImport(SwiftUI)
import SwiftUI
#endif
@testable import Fusion

// MARK: - Definitions -

private struct BenchmarkInstrument : Codable {
	let id: Int
	let symbol: String
	let name: String
	let description: String
	let category: String
	let baseCurrency: String
	let quoteCurrency: String
	let exchange: String
	let price: Double
	let minimumVolume: Double
	let maximumVolume: Double
	let volumeStep: Double
	let contractSize: Double
	let digits: Int
	let isTradable: Bool
	let tags: [String]
	let updated: Date
	
	static func sample(_ id: Int, price: Double = 100.25) -> BenchmarkInstrument {
		.init(id: id, symbol: "SYM\(id)", name: "Instrument \(id)", description: "Synthetic instrument used to measure file writes",
			  category: "Forex", baseCurrency: "EUR", quoteCurrency: "USD", exchange: "MBG", price: price,
			  minimumVolume: 0.01, maximumVolume: 100, volumeStep: 0.01, contractSize: 100_000, digits: 5,
			  isTradable: true, tags: ["major", "spot"], updated: Date(timeIntervalSince1970: 1_700_000_000))
	}
}

// MARK: - Type -

final class HotPathPerformanceTests : PerformanceTestCase {
	
	private let english = Locale(identifier: "en_US")
	private let arabic = Locale(identifier: "ar_SA")
	private let reference = Date(timeIntervalSince1970: 1_700_000_000)
	
	func testNumberToString() {
		measureLoop { _ = (Double($0) + 0.1234).toString(decimals: 2, locale: english, roundingMode: .halfUp) }
	}
	
	func testConvertedDigitsToLocale() {
		measureLoop { _ = "\($0)".convertedDigitsToLocale(arabic) }
	}
	
	func testDateToStringWithFormat() {
		measureLoop { _ = reference.addingTimeInterval(Double($0)).toString(format: "yyyy-MM-dd HH:mm") }
	}
	
	func testUTCDateParsing() {
		measureLoop { _ = DateFormatter.date(from: "2023-11-14T22:13:\(String(format: "%02d", $0 % 60)).123+0000") }
	}
	
	func testUTCDateFormatting() {
		measureLoop { _ = DateFormatter.string(from: reference.addingTimeInterval(Double($0))) }
	}
	
	func testTimeUnits() {
		measureLoop { _ = $0.toTimeUnits() }
	}
	
	func testAppGroupURL() {
		measureLoop { _ in _ = FileManager.default.appGroup }
	}
	
	func testSilentLoggerWithoutSaving() {
		measureLoop { index in Logger.silent.log(basic: "basic \(index)", full: "full \(index)", save: false) }
	}
	
	func testAbsentKeyReads() {
		measureLoop { _ = IndexedFileStorage.value(forKey: IndexedKey(rawValue: "absent.\($0 % 20)")) as String? }
	}
	
	func testPresentKeyColdReads() {
		let keys = (0..<20).map { IndexedKey(rawValue: "present.\($0)") }
		keys.forEach { IndexedFileStorage.set("value \($0.rawValue)", forKey: $0) }
		IndexedFileStorage.flushPendingWrites()
		measureLoop {
			let key = keys[$0 % keys.count]
			InMemoryCache.flush(key: IndexedFileStorage.namespace(key))
			_ = IndexedFileStorage.value(forKey: key) as String?
		}
		IndexedFileStorage.remove(keys: keys)
		IndexedFileStorage.flushPendingWrites()
	}
	
	func testFileStorageWrites() {
		measureLoop { IndexedFileStorage.set($0, forKey: IndexedKey(rawValue: "hot.\($0 % 20)")) }
		IndexedFileStorage.removeAllKeys()
	}
	
	func testFileRewriteUnchanged() {
		let instruments = (0..<20).map { BenchmarkInstrument.sample($0) }
		instruments.forEach { $0.writeFile(key: "rewrite.\($0.id)") }
		measureLoop { instruments[$0 % 20].writeFile(key: "rewrite.\($0 % 20)") }
		(0..<20).forEach { BenchmarkInstrument.removeFile(key: "rewrite.\($0)") }
	}
	
	func testFileRewriteChanged() {
		let instruments = (0..<2_000).map { BenchmarkInstrument.sample($0 % 20, price: Double(100 + $0 % 900) + 0.25) }
		measureLoop { instruments[$0].writeFile(key: "rewrite.\($0 % 20)") }
		(0..<20).forEach { BenchmarkInstrument.removeFile(key: "rewrite.\($0)") }
	}
	
	func testFileCreate() {
		let instrument = BenchmarkInstrument.sample(1)
		measureLoop {
			BenchmarkInstrument.removeFile(key: "rewrite.\($0 % 20)")
			instrument.writeFile(key: "rewrite.\($0 % 20)")
		}
		(0..<20).forEach { BenchmarkInstrument.removeFile(key: "rewrite.\($0)") }
	}
	
	func testFileRead() {
		BenchmarkInstrument.sample(1).writeFile(key: "rewrite.read")
		measureLoop { _ in _ = BenchmarkInstrument.loadFile(key: "rewrite.read") }
		BenchmarkInstrument.removeFile(key: "rewrite.read")
	}
	
	func testFileListRewriteUnchanged() {
		let instruments = (0..<696).map { BenchmarkInstrument.sample($0) }
		instruments.writeFile(key: "rewrite.list")
		measureLoop(iterations: 20) { _ in instruments.writeFile(key: "rewrite.list") }
		[BenchmarkInstrument].removeFile(key: "rewrite.list")
	}
	
	func testFileListRewriteChanged() {
		let lists = [100.25, 200.25].map { price in (0..<696).map { BenchmarkInstrument.sample($0, price: price) } }
		measureLoop(iterations: 20) { lists[$0 % 2].writeFile(key: "rewrite.list") }
		[BenchmarkInstrument].removeFile(key: "rewrite.list")
	}
	
	func testPreferredLocale() {
		measureLoop { _ in _ = Locale.preferredLocale }
	}
	
	func testLocalized() {
		measureLoop { _ = "key_\($0 % 50)".localized() }
	}
	
	func testLocalizedMiss() {
		measureLoop { _ = "missing_key_\($0 % 50)".localized(table: "Missing.nocache") }
	}
	
#if canImport(SwiftUI)
	func testColorHex() {
		measureLoop { _ = Color(hex: "#FF\(String(format: "%02X", $0 % 16))00") }
	}
#endif
}
