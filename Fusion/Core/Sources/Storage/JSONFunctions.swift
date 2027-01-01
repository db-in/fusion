//
//  Created by Diney Bomfim on 5/7/23.
//

import Foundation

// MARK: - Definitions -

/// A protocol for `RawRepresentable` enums that resolve unknown raw values to a fallback case.
///
/// Use it when a server can add enum cases over time. Older apps can still decode new JSON, because an unknown raw value maps to ``defaultCase`` instead of failing the whole payload. Choose it over a plain `Codable` enum when one unexpected value should not discard the surrounding model.
///
/// ```text
/// JSON value ──► decode RawValue ──► Self(rawValue:)
///                                          │
///                         ┌────────────────┴────────────────┐
///                         ▼                                 ▼
///                  matching case                     defaultCase
/// ```
///
/// ## Usage
///
/// ```swift
/// enum Theme: String, CaseDefaultable {
///     case light
///     case dark
///
///     static var defaultCase: Theme { .light }
/// }
///
/// struct Settings: Decodable {
///     let theme: Theme
/// }
///
/// let settings = Settings.load(jsonString: #"{"theme":"neon"}"#)
/// ```
///
/// ## Behind the scenes
///
/// 1. `init(from:)` opens a single-value container and decodes the raw value, whose type is `RawValue`.
/// 2. `Self(rawValue:)` looks up the matching case. If none matches, the result is ``defaultCase``.
/// 3. Types that also conform to `ExpressibleByStringLiteral` get `init(stringLiteral:)`, which uses the same lookup.
///
/// ## Thread safety
///
/// The protocol stores no state. Its initializers only call `Self(rawValue:)` and read ``defaultCase``, so they are safe from any thread. Keep ``defaultCase`` a constant value.
///
/// ## Performance
///
/// The baseline has no measurement for this protocol. Its cost is the raw-value decode plus one `init?(rawValue:)` lookup, which grows with the number of cases.
///
/// - Complexity: O(c) per decoded value in the worst case, where c is the number of cases of the enum.
/// - Important: Only unknown raw values fall back. A JSON value of the wrong type, such as a number for a `String` raw value, still throws.
/// - Important: The fallback is silent. Your code cannot tell that the raw value was unknown, so log it if you need to know.
/// - SeeAlso: ``CaseDefaultable/defaultCase``, ``CaseInsensitive``, `Decodable.load(jsonString:)`
public protocol CaseDefaultable: RawRepresentable, Decodable where RawValue: Decodable {

	/// The case used when a raw value cannot be mapped to a known case.
	///
	/// Return a neutral, safe case, because the app uses it whenever the server sends a value it does not know.
	static var defaultCase: Self { get }
}

/// Default decoding for ``CaseDefaultable`` enums.
public extension CaseDefaultable {

	/// Creates an instance by decoding a single raw value, falling back to ``defaultCase`` for unknown values.
	///
	/// - Parameter decoder: The decoder to read the raw value from.
	/// - Throws: `DecodingError` when the JSON value is not of type `RawValue`.
	/// - Complexity: O(c) in the worst case, where c is the number of cases.
	init(from decoder: Decoder) throws {
		let container = try decoder.singleValueContainer()
		let rawValue = try container.decode(RawValue.self)
		self = Self(rawValue: rawValue) ?? Self.defaultCase
	}
}

/// String literal support for ``CaseDefaultable`` enums with a `String` raw value.
public extension CaseDefaultable where Self: ExpressibleByStringLiteral, RawValue == String {

	/// Creates an instance from a string literal, falling back to ``CaseDefaultable/defaultCase`` for unknown strings.
	///
	/// This initializer never fails. It applies to types that conform to `ExpressibleByStringLiteral`, so a literal such as `let theme: Theme = "dark"` produces a case.
	///
	/// - Parameter value: The string to map to a case.
	/// - Complexity: O(c) in the worst case, where c is the number of cases.
	init(stringLiteral value: String) {
		self = Self(rawValue: value) ?? Self.defaultCase
	}
}

/// A protocol for `String` raw-value enums that match their raw values without regard to letter case.
///
/// Use it when two systems spell the same value differently, such as `DARK_MODE` and `dark_mode`. Combine it with ``CaseDefaultable`` to decode JSON in any case and fall back to a default for unknown values.
///
/// ```swift
/// enum Theme: String, CaseDefaultable, CaseInsensitive {
///     case darkMode = "DARK_MODE"
///     case light = "LIGHT"
///
///     static var defaultCase: Theme { .light }
/// }
///
/// Theme(caseInsensitive: "dark_mode")
/// let theme = Theme.load(jsonString: #""Dark_Mode""#)
/// ```
///
/// - Complexity: O(c) per lookup in the worst case, where c is the number of cases.
/// - Important: Only letter case is ignored. Whitespace and underscores must still match.
/// - SeeAlso: ``CaseDefaultable``
public protocol CaseInsensitive: RawRepresentable, CaseIterable where RawValue == String {}

/// Case-insensitive lookup for ``CaseInsensitive`` enums.
public extension CaseInsensitive {

	/// Creates an instance from a string, ignoring letter case.
	///
	/// The initializer fails when no case has a matching raw value. It uses the declared order of the cases, so the first match wins if two raw values differ only in case.
	///
	/// - Parameter value: The string to match against the raw values of the cases.
	/// - Complexity: O(c) in the worst case, where c is the number of cases.
	init?(caseInsensitive value: String) {
		guard let match = Self.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(value) == .orderedSame }) else { return nil }
		self = match
	}
}

/// Case-insensitive decoding for enums that are also ``CaseDefaultable``.
public extension CaseInsensitive where Self: CaseDefaultable {

	/// Creates an instance by decoding a single string, ignoring letter case and falling back to ``CaseDefaultable/defaultCase`` for unknown values.
	///
	/// This initializer is more specific than the one of ``CaseDefaultable``, so Swift picks it for types that adopt both protocols.
	///
	/// - Parameter decoder: The decoder to read the string from.
	/// - Throws: `DecodingError` when the JSON value is not a string.
	/// - Complexity: O(c) in the worst case, where c is the number of cases.
	init(from decoder: Decoder) throws {
		self = Self(caseInsensitive: try decoder.singleValueContainer().decode(String.self)) ?? Self.defaultCase
	}
}

/// String literal support for enums that are ``CaseInsensitive``, ``CaseDefaultable`` and `ExpressibleByStringLiteral`.
public extension CaseInsensitive where Self: CaseDefaultable & ExpressibleByStringLiteral {

	/// Creates an instance from a string literal, ignoring letter case and falling back to ``CaseDefaultable/defaultCase`` for unknown strings.
	///
	/// This initializer never fails, so a literal such as `let theme: Theme = "dark_mode"` produces a case.
	///
	/// - Parameter value: The string to map to a case.
	/// - Complexity: O(c) in the worst case, where c is the number of cases.
	init(stringLiteral value: String) {
		self = Self(caseInsensitive: value) ?? Self.defaultCase
	}
}

/// Returns a predicate that checks whether the value at a key path equals a given value.
///
/// Use it to filter a collection by one property without writing a closure. The result is a plain `(T) -> Bool` closure, so it works with `filter`, `contains(where:)`, and similar APIs.
///
/// ```swift
/// struct TodoItem {
///     let title: String
///     let isDone: Bool
/// }
///
/// let items = [TodoItem(title: "Ship", isDone: true), TodoItem(title: "Test", isDone: false)]
/// let finished = items.filter(\TodoItem.isDone == true)
/// ```
///
/// - Parameters:
///   - lhs: The key path to the value to compare.
///   - rhs: The value to compare with.
/// - Returns: A closure that returns `true` when the value at `lhs` equals `rhs`.
/// - Complexity: O(1) to build the closure. Each call costs one property read and one equality check.
public func == <T, V: Equatable>(lhs: KeyPath<T, V>, rhs: V) -> (T) -> Bool { { $0[keyPath: lhs] == rhs } }

/// Returns a predicate that checks whether the value at a key path differs from a given value.
///
/// Use it to keep the elements whose property does not match, such as `items.filter(\TodoItem.isDone != true)`. The result is a plain `(T) -> Bool` closure.
///
/// - Parameters:
///   - lhs: The key path to the value to compare.
///   - rhs: The value to compare with.
/// - Returns: A closure that returns `true` when the value at `lhs` differs from `rhs`.
/// - Complexity: O(1) to build the closure. Each call costs one property read and one equality check.
public func != <T, V: Equatable>(lhs: KeyPath<T, V>, rhs: V) -> (T) -> Bool { { $0[keyPath: lhs] != rhs } }

/// Converts key paths into JSON key names.
public extension KeyPath {
	
	/// Returns the key path as a string, without its root type.
	///
	/// For `\Person.name` the result is `name`. Nested paths keep their dots, so `\Person.address.city` gives `address.city`. The result is used as a JSON key by `updating(_:to:)`, so it must match the encoded property name.
	var stringValue: String { "\(self)".replacing(regex: ".*?\\.(.*)", with: "$1") }
}

// MARK: - Extension - Bundle

/// Resource lookup across the app and its frameworks.
public extension Bundle {
	
	/// Finds a resource by its full file name, first in the given bundle and then in every available bundle: the hints, which hold the main bundle by default, and then the others.
	///
	/// The name is matched exactly, including the extension, because the lookup passes no extension. Use it when a resource might live in the app or in a framework bundle.
	///
	/// - Parameters:
	///   - named: The file name of the resource, such as `logo.png`.
	///   - bundle: A bundle to search before `Bundle.hints`. Defaults to `nil`.
	/// - Returns: The URL of the first match, or `nil` if no bundle contains the file.
	/// - Complexity: O(b), where b is the number of bundles searched.
	static func url(named: String, bundle: Bundle? = nil) -> URL? {
		bundle?.url(forResource: named, withExtension: nil) ?? Bundle.allAvailable.firstMap({ $0.url(forResource: named, withExtension: nil) })
	}
}

// MARK: - Extension - DateFormatter

/// UTC formatters and parsing for ISO 8601 style date strings.
public extension DateFormatter {
	
	/// The date formats used to parse and write ISO 8601 style UTC strings, in priority order.
	///
	/// The first format keeps milliseconds, as in `2023-11-14T22:13:00.123+0000`, and is used when writing. The second format has no fraction and is tried only when parsing, after the first one fails.
	///
	/// - Important: This is a mutable static. Set it once at launch, before any parsing or formatting. Reads are not synchronized with writes.
	static var validFormats = ["yyyy-MM-dd'T'HH:mm:ss.SSSZ", "yyyy-MM-dd'T'HH:mm:ssZ"]
	
	/// A new UTC formatter for ISO 8601 style dates, with no date format set.
	///
	/// Each access creates and configures a new `DateFormatter`. Prefer `DateFormatter.utc(format:)`, which caches one formatter per format.
	///
	/// - Returns: A formatter with the ISO 8601 calendar, the UTC time zone, and the `en_US_POSIX` locale.
	/// - Complexity: O(1).
	static var utc: DateFormatter {
		let formatter = DateFormatter()
		formatter.calendar = Calendar(identifier: .iso8601)
		formatter.timeZone = TimeZone(secondsFromGMT: 0)
		formatter.locale = Locale(identifier: "en_US_POSIX")
		return formatter
	}
	
	private static let utcFormatters = ThreadSafe<[String : DateFormatter]>(wrappedValue: [:])
	
	/// Returns a cached UTC formatter for the given date format.
	///
	/// The first call for a format creates the formatter and stores it. Later calls return the same instance. The cache is never trimmed, so do not build formats from unbounded input. Callers should not change the returned formatter, because it is shared.
	///
	/// - Parameter format: A date format such as `yyyy-MM-dd`.
	/// - Returns: The shared formatter for `format`, set to UTC.
	/// - Important: The cache is guarded by a lock, so calls from any thread are safe.
	/// - Complexity: O(f) on average, where f is the length of `format`, for the cache lookup.
	static func utc(format: String) -> DateFormatter {
		if let formatter = utcFormatters.mutate({ $0[format] }) { return formatter }
		let formatter = DateFormatter.utc
		formatter.dateFormat = format
		utcFormatters.mutate { $0[format] = formatter }
		return formatter
	}
	
	/// Parses a UTC date string with the formats in `DateFormatter.validFormats`.
	///
	/// The formats are tried in order, and the first one that parses the string wins. Use it for timestamps from an API, such as `2023-11-14T22:13:00.123+0000`.
	///
	/// - Parameter from: The date string to parse.
	/// - Returns: The parsed date. If no format matches, the current date is returned instead of an error.
	/// - Important: An invalid string never fails. It silently becomes the current date, so validate input when the exact time matters.
	/// - Complexity: O(f) per call, where f is the number of valid formats.
	static func date(from: String) -> Date {
		for format in validFormats {
			guard let date = utc(format: format).date(from: from) else { continue }
			return date
		}
	
		return Date()
	}
	
	/// Formats a date as a UTC string with the first format in `DateFormatter.validFormats`.
	///
	/// - Parameter date: The date to format.
	/// - Returns: A string such as `2023-11-14T22:13:00.123+0000`.
	/// - Complexity: O(1) per call, using the cached formatter.
	static func string(from date: Date) -> String {
		guard let format = validFormats.first else { return DateFormatter.utc.string(from: date) }
		return utc(format: format).string(from: date)
	}
}

// MARK: - Extension - DateDecodingStrategy

/// Date decoding strategies for `JSONDecoder`.
public extension JSONDecoder.DateDecodingStrategy {
	
	/// A date decoding strategy that reads ISO 8601 style UTC strings with `DateFormatter.date(from:)`.
	///
	/// It pairs with `JSONEncoder.DateEncodingStrategy.standardDates`, so values written by that strategy read back to millisecond precision. Use it with `JSONDecoder.standard` or with your own decoder.
	///
	/// - Important: A string that matches no format becomes the current date instead of throwing. A value that is not a string still throws.
	/// - Complexity: O(f) per date, where f is the number of valid formats.
	static var standardDates: JSONDecoder.DateDecodingStrategy {
		.custom({ (decoder) -> Date in
			let container = try decoder.singleValueContainer()
			let string = try container.decode(String.self)
			return DateFormatter.date(from: string)
		})
	}
}

// MARK: - Extension - DateEncodingStrategy

/// Date encoding strategies for `JSONEncoder`.
public extension JSONEncoder.DateEncodingStrategy {
	
	/// A date encoding strategy that writes dates as UTC strings in the first format of `DateFormatter.validFormats`.
	///
	/// The output is read back by `JSONDecoder.DateDecodingStrategy.standardDates`. Precision is one millisecond, so any finer part of the date is lost. Use it with `JSONEncoder.standard` or with your own encoder.
	///
	/// - Complexity: O(1) per date.
	static var standardDates: JSONEncoder.DateEncodingStrategy {
		return .custom({ (date, encoder) in
			var container = encoder.singleValueContainer()
			try container.encode(DateFormatter.string(from: date))
		})
	}
}

// MARK: - Extension - JSONDecoder

/// A shared, preconfigured decoder.
public extension JSONDecoder {
	
	/// A shared decoder that uses the ISO 8601 style date strategy.
	///
	/// The `load` helpers on `Decodable` use this instance. Swift creates it once, the first time it is read, and that creation is thread-safe.
	///
	/// - Important: The instance is shared across the whole process. Do not change its properties at runtime. Create your own `JSONDecoder` when you need different settings.
	/// - Complexity: O(1) per access.
	static var standard: JSONDecoder = {
		let decoder = JSONDecoder()
		decoder.dateDecodingStrategy = .standardDates
		return decoder
	}()
}

// MARK: - Extension - JSONEncoder

/// A shared, preconfigured encoder.
public extension JSONEncoder {
	
	/// A shared encoder that uses the ISO 8601 style date strategy.
	///
	/// The `Encodable.data` helper uses this instance. Swift creates it once, the first time it is read, and that creation is thread-safe.
	///
	/// - Important: The instance is shared across the whole process. Do not change its properties at runtime. Create your own `JSONEncoder` when you need different settings.
	/// - Complexity: O(1) per access.
	static var standard: JSONEncoder = {
		let encoder = JSONEncoder()
		encoder.dateEncodingStrategy = .standardDates
		return encoder
	}()
}

private extension JSONEncoder {
	
	static let fileWriter: JSONEncoder = {
		let encoder = JSONEncoder()
		encoder.dateEncodingStrategy = .standardDates
		encoder.outputFormatting = .sortedKeys
		return encoder
	}()
}

private extension Data {
	
	func isAlreadyStored(at url: URL) -> Bool {
		var fileURL = url
		fileURL.removeAllCachedResourceValues()
		guard
			let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .fileProtectionKey]),
			values.fileSize == count,
			values.fileProtection ?? .completeUntilFirstUserAuthentication == .completeUntilFirstUserAuthentication
		else { return false }
		return (try? Data(contentsOf: fileURL)) == self
	}
}

// MARK: - Extension - Encodable

/// JSON encoding, file persistence, and in-place updates for any `Encodable` type.
public extension Encodable {
	
	/// The value encoded as JSON data with `JSONEncoder.standard`, or `nil` if encoding fails.
	///
	/// Use it to send a value to an API or to store it in a file. Encoding errors are discarded, so check for `nil`. The baseline `testJSONEncode` measures 3,143 ns per encode on macOS and 2,864 ns on iOS, for a small Codable with a `Date`.
	///
	/// - Returns: The JSON data, or `nil` if the value cannot be encoded.
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	var data: Data? { try? JSONEncoder.standard.encode(self) }
	
	/// The value as a JSON object, array, or scalar, parsed into Foundation types.
	///
	/// For a `Data` value, the parser reads the value's own bytes instead of the encoded form. The value is still encoded first, so the cost is the same as for other values. Use `Encodable.dictionaryObject` or `Encodable.arrayObject` when you need a specific container type.
	///
	/// - Returns: The parsed JSON value, or `nil` if the value cannot be encoded or its bytes are not valid JSON.
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	var object: Any? {
		let encoded = try? JSONEncoder.standard.encode(self)
		guard let encodedData = (self as? Data) ?? encoded else { return nil }
		return try? JSONSerialization.jsonObject(with: encodedData, options: .allowFragments)
	}
	
	/// The value as a JSON object dictionary.
	///
	/// - Returns: The `Encodable.object` as `[String: Any]`, or an empty dictionary if the value is not a JSON object.
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	var dictionaryObject: [String : Any] { object as? [String: Any] ?? [:] }
	
	/// The value as a JSON array.
	///
	/// - Returns: The `Encodable.object` as `[Any]`, or an empty array if the value is not a JSON array.
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	var arrayObject: [Any] { object as? [Any] ?? [] }
	
	/// Writes the value to a file in the app group container.
	///
	/// Use it to persist app state so that widgets and extensions can read it later with `Decodable.loadFile(key:)`. The file lives in `FileManager.appGroup`. Its name is derived from the key, so the same key always maps to the same file.
	///
	/// - Parameters:
	///   - key: An optional key unique per file. Identical keys overwrite the same file. If no key is provided, the type name is used as the key.
	///   - isSecure: If `true`, the file uses complete file protection, so it can be read only while the device is unlocked.
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	/// - Important: Errors are written to `Logger.global` and are not thrown. An existing file with the same name is replaced atomically, unless a non-secure write finds the same bytes already stored.
	func writeFile(key: String? = nil, isSecure: Bool = false) {
		let validKey = key ?? "\(type(of: self))"
		let url = FileManager.default.appGroup.appendingPathComponent(validKey.hash.description)
		writeFile(at: url, isSecure: isSecure)
	}
	
	/// Writes the value as base64-encoded JSON to a file at a local URL.
	///
	/// The file is replaced atomically, unless a non-secure write finds the same bytes already stored. Use this overload when you choose the location yourself, for example inside a folder you created.
	///
	/// - Parameters:
	///   - url: The absolute local URL of the file.
	///   - isSecure: If `true`, the file uses complete file protection, so it can be read only while the device is unlocked.
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	/// - Important: Errors are written to `Logger.global` and are not thrown.
	func writeFile(at url: URL, isSecure: Bool = false) {
		do {
			let jsonData = try JSONEncoder.fileWriter.encode(self).base64EncodedData()
			guard isSecure || !jsonData.isAlreadyStored(at: url) else { return }
			try jsonData.write(to: url, options: isSecure ? [.completeFileProtection, .atomic] : .atomic)
		} catch {
			Logger.global.log(basic: "❌ Encodable error \(error)")
		}
	}
	
	/// Sets the value at a writable key path, in place.
	///
	/// Use it to change one property of a value type without writing out the whole value again.
	///
	/// - Parameters:
	///   - keyPath: The writable key path to the property to update.
	///   - value: The new value.
	/// - Complexity: O(1) for the assignment itself.
	mutating func update<T>(_ keyPath: WritableKeyPath<Self, T>, to value: T) {
		self[keyPath: keyPath] = value
	}
	
	/// Returns a copy of the value with a writable key path set to a new value.
	///
	/// The receiver is not changed. Use it to build a modified copy inline, for example `person.updating(\.name, to: "Ana")`.
	///
	/// - Parameters:
	///   - keyPath: The writable key path to the property to update.
	///   - value: The new value.
	/// - Returns: A new copy of the value with the property updated.
	/// - Complexity: O(1) for the copy and the assignment.
	func updating<T>(_ keyPath: WritableKeyPath<Self, T>, to value: T) -> Self {
		var copy = self
		copy.update(keyPath, to: value)
		return copy
	}
}

// MARK: - Type - FileDecodes

private enum FileDecodes {
	
	private static let running = ThreadSafe<[(key: String, data: Data, result: ThreadSafe<Any?>)]>(wrappedValue: [])
	
	static func share<T>(key: String, data: Data, decode: () -> T?) -> T? {
		let shared = running.mutate { running in
			if let same = running.first(where: { $0.key == key && $0.data == data }) { return same.result }
			let result = ThreadSafe<Any?>(wrappedValue: nil)
			running.append((key, data, result))
			return result
		}
		return shared.mutate { result in
			if let value = result as? T { return value }
			let decoded = decode()
			result = decoded
			running.mutate { $0.removeAll { $0.result === shared } }
			return decoded
		}
	}
}

// MARK: - Extension - Decodable

/// JSON loading, file reading, and file removal for any `Decodable` type.
public extension Decodable {
	
	/// Decodes the object from JSON data with `JSONDecoder.standard`.
	///
	/// Use it for data from a network response or a file. Decoding errors are not thrown. They are written to `Logger.global`, and the result is `nil`.
	///
	/// - Parameter data: The JSON data to load the decodable object.
	/// - Returns: The loaded object, or `nil` if decoding fails.
	/// - Complexity: O(s), where s is the size of the JSON data.
	/// - Important: A failed decode logs the error and returns `nil`. Use `JSONDecoder` directly when you need the error itself.
	static func load(data: Data) -> Self? {
		do {
			return try JSONDecoder.standard.decode(self, from: data)
		} catch {
			Logger.global.log(basic: "❌ Decodable error: \(error)")
			return nil
		}
	}
	
	/// Decodes the object from a JSON object, such as a dictionary or array produced by `JSONSerialization`.
	///
	/// The object is serialized back to JSON data and decoded with `Decodable.load(data:)`, so the same rules apply.
	///
	/// - Parameter jsonObject: The JSON object to decode.
	/// - Returns: The loaded object, or `nil` if the object cannot be serialized or decoded.
	/// - Complexity: O(s), where s is the size of the serialized object.
	static func load(jsonObject: Any) -> Self? {
		guard let data = try? JSONSerialization.data(withJSONObject: jsonObject) else { return nil }
		return load(data: data)
	}
	
	/// Decodes the object from a JSON string.
	///
	/// The string is converted to UTF-8 data and decoded with `Decodable.load(data:)`.
	///
	/// - Parameter jsonString: The JSON text to decode.
	/// - Returns: The loaded object, or `nil` if the string cannot be converted to UTF-8 or decoding fails.
	/// - Complexity: O(s), where s is the length of the string.
	static func load(jsonString: String) -> Self? {
		guard let data = jsonString.data(using: .utf8) else { return nil }
		return load(data: data)
	}
	
	/// Reads and decodes the value saved with `Encodable.writeFile(key:isSecure:)`.
	///
	/// The file is read from `FileManager.appGroup`. Both base64 and raw JSON content are accepted. A missing or unreadable file returns `nil` without logging, while a file that fails to decode is logged.
	///
	/// - Parameter key: An optional key. If no key is provided, the type name is used as the key.
	/// - Returns: The decoded value, or `nil` if the file is missing or cannot be decoded.
	/// - Complexity: O(s), where s is the size of the file.
	static func loadFile(key: String? = nil) -> Self? {
		let validKey = key ?? "\(self)"
		let url = FileManager.default.appGroup.appendingPathComponent(validKey.hash.description, isDirectory: false)
		guard FileManager.default.fileExists(atPath: url.path), let data = try? Data(contentsOf: url) else { return nil }
		guard let result = FileDecodes.share(key: validKey, data: data, decode: { load(data: Data(base64Encoded: data) ?? data) }) else {
			Logger.global.log(basic: "❌ Key load failed: \(validKey) - File: \(url)")
			return nil
		}
		return result
	}
	
	/// Reads and decodes the value from a file at a local URL.
	///
	/// Both base64 and raw JSON content are accepted. A missing or unreadable file returns `nil` without logging, while a file that fails to decode is logged.
	///
	/// - Parameters:
	///   - url: The full file URL.
	/// - Returns: The decoded value, or `nil` if the file cannot be read or decoded.
	/// - Complexity: O(s), where s is the size of the file.
	static func loadFile(at url: URL) -> Self? {
		guard let data = try? Data(contentsOf: url) else { return nil }
		guard let result = load(data: Data(base64Encoded: data) ?? data) else {
			Logger.global.log(basic: "❌ File load failed: \(url)")
			return nil
		}
		return result
	}
	
	/// Deletes the file saved for a key.
	///
	/// Errors are ignored, so a missing file is not reported as a failure.
	///
	/// - Parameter key: An optional key. If no key is provided, the type name is used as the key.
	/// - Complexity: O(1) in app code, plus the file system call.
	static func removeFile(key: String? = nil) {
		let validKey = key ?? "\(self)"
		let fileManager = FileManager.default
		let url = fileManager.appGroup.appendingPathComponent(validKey.hash.description)
		try? fileManager.removeItem(at: url)
	}
}

// MARK: - Extension - Codable

/// Copy-based updates for types that are both `Decodable` and `Encodable`.
public extension Decodable where Self : Encodable {
	
	/// Returns a copy with the stored property named by `key` set to a new value.
	///
	/// The copy is built by round-tripping the object through its JSON dictionary. The key must match the encoded property name, and the value must be JSON-compatible and of the property's type. Unknown keys are ignored.
	///
	/// - Parameters:
	///   - key: The JSON key of the property to update.
	///   - value: The new value.
	/// - Returns: A new copy with the property updated, or the receiver if the update cannot be decoded.
	/// - Complexity: O(s), where s is the size of the encoded object.
	/// - Important: This method round-trips through JSON. For a typed update, use the writable key path overload `updating(_:to:)` defined on `Encodable`.
	func updating<T>(_ key: String, to value: T) -> Self {
		var dict = dictionaryObject
		dict[key] = value
		return Self.load(jsonObject: dict) ?? self
	}
	
	/// Returns a copy with the property at a key path set to a new value, matched by its JSON key.
	///
	/// The key path is converted with `KeyPath.stringValue` and the copy is built as in the string overload. Only top-level properties work. A nested key path such as `\Person.address.city` produces the name `address.city`, which is not a JSON key. The key is ignored during decoding, so the copy has the same values as the receiver.
	///
	/// - Parameters:
	///   - keyPath: The key path to the property to update.
	///   - value: The new value.
	/// - Returns: A new copy with the property updated, or the receiver if the update cannot be decoded.
	/// - Complexity: O(s), where s is the size of the encoded object.
	func updating<T>(_ keyPath: KeyPath<Self, T>, to value: T) -> Self {
		updating(keyPath.stringValue, to: value)
	}
}

// MARK: - Extension - String

/// Date, URL, JSON formatting, and resource helpers for `String`.
public extension String {
	
	/// Parses the string as a UTC date with `DateFormatter.date(from:)`, caching the result.
	///
	/// Use it for timestamps that repeat across a list, such as the same date on many rows. Results are kept in an `NSCache` with a count limit of 4096 entries, which the system can also trim under memory pressure.
	///
	/// A cache miss costs one `DateFormatter.date(from:)` call. The baseline `testUTCDateParsing` measures 49,984 ns per call on macOS and 64,405 ns on iOS, for `DateFormatter.date(from:)` on ISO-like strings with fractional seconds.
	///
	/// - Returns: The parsed date, or the current date if no format matches.
	/// - Complexity: O(1) on a cache hit. On a miss, O(f), where f is the number of valid formats.
	/// - Important: The fallback date is cached too, so an invalid string keeps returning the time of its first parse.
	var toDate: Date {
		let key = self as NSString
		if let cached = String.dateCache.object(forKey: key) { return cached as Date }
		let date = DateFormatter.date(from: self)
		String.dateCache.setObject(date as NSDate, forKey: key)
		return date
	}
	
	internal static let dateCache: NSCache<NSString, NSDate> = {
		let cache = NSCache<NSString, NSDate>()
		cache.countLimit = 4096
		return cache
	}()
	
	/// Returns the string as a URL, or a fallback file URL if the string is not a valid URL.
	///
	/// The string is parsed with `URL(string:)`, so characters such as spaces must already be percent-encoded.
	///
	/// - Returns: The parsed URL, or a fallback file URL that does not point to a resource.
	/// - Complexity: O(n), where n is the length of the string.
	/// - Important: Check the result before use. A fallback file URL is not a real resource.
	var toURL: URL { .init(string: self) ?? .init(fileURLWithPath: "") }
	
	/// Returns a pretty-printed JSON representation of the string if it contains valid JSON data.
	///
	/// - Returns: A string with indented JSON representation if the current string is valid JSON; otherwise, returns the original string.
	/// - Complexity: O(n), where n is the length of the string.
	var prettyJSON: String {
		guard
			let data = data(using: .utf8),
			let jsonObject = try? JSONSerialization.jsonObject(with: data, options: []),
			let prettyData = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.prettyPrinted])
		else { return self }
		
		return .init(data: prettyData, encoding: .utf8) ?? self
	}
	
	/// Returns the URL of a bundle resource whose file name is the string.
	///
	/// The string must include the extension, because the lookup passes no extension. Use it for resources shipped with the app, such as a JSON seed file.
	///
	/// - Parameter bundle: The bundle in which to search for the resource. The default value is `.main`.
	/// - Returns: The resource URL, or a fallback file URL if the bundle does not contain the file.
	/// - Complexity: One bundle lookup per call.
	/// - Important: The fallback is not a real resource. Check the result before reading it.
	func toURL(in bundle: Bundle = .main) -> URL {
		bundle.url(forResource: self, withExtension: nil) ?? .init(fileURLWithPath: "")
	}
	
	/// Generates a random string of the specified length.
	///
	/// Use it for test data and placeholder names. The characters come from ASCII letters, digits, and the space character.
	///
	/// - Parameter length: The length of the random string to generate. It must be zero or greater.
	/// - Returns: A random string containing characters from the set of lowercase and uppercase letters, digits, and spaces.
	/// - Complexity: O(length).
	/// - Important: A negative length traps at runtime, because the range `0..<length` is invalid.
	static func randomString(_ length: Int) -> String {
		let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 "
		return .init((0..<length).compactMap { _ in letters.randomElement() })
	}
}

// MARK: - Extension - FileManager

/// App group storage and file helpers for `FileManager`.
public extension FileManager {
	
	private var isInsecureFileSystem: Bool {
		do {
			let file = "/private/file.txt"
			try "-".write(toFile: file, atomically: true, encoding: .utf8)
			try removeItem(atPath: file)
			return true
		} catch {
			return false
		}
	}
	
	/// A heuristic check for a jailbroken or otherwise tampered device.
	///
	/// It looks for known jailbreak apps in `/Applications`, then tries to create and delete a probe file at `/private/file.txt`. A device that hides these traces can pass the check, so treat the result as a signal, not as proof.
	///
	/// - Returns: `true` if a known app is present or the probe write succeeds, otherwise `false`.
	/// - Complexity: O(1), with five path checks and one write and delete.
	/// - Important: The check touches the file system. Run it off the main thread.
	var isInsecureOS: Bool {
		let apps = ["Cydia", "FakeCarrier", "Icy", "IntelliScreen", "SBSettings"]
		let hasInsecureApps = apps.first { access("/Applications/\($0).app", F_OK) != -1 } != nil
		
		return hasInsecureApps || isInsecureFileSystem
	}
	
	private static let appGroupURLs = ThreadSafe<[String : URL]>(wrappedValue: [:])
	
	/// The shared container directory of the app group.
	///
	/// The directory comes from `Bundle.appGroup`. If that value is empty, or the system cannot resolve the group, the temporary directory is used instead, which the system can clear. In debug builds, a `Debug` subfolder is used, and each access creates it when it is missing. Release builds do not create the directory.
	///
	/// The resolved URL is cached per group identifier, so set `Bundle.appGroup` before the first access. The baseline `testAppGroupURL` measures 45 ns on macOS and 41 ns on iOS for 2,000 lookups.
	///
	/// - Returns: The directory URL for the app group.
	/// - Complexity: O(1) after the first call for an identifier. In debug builds, each call also checks the directory on disk.
	var appGroup: URL {
		let group = Bundle.appGroup
		let resolved: URL
		
		if let cached = FileManager.appGroupURLs.mutate({ $0[group] }) {
			resolved = cached
		} else {
			let directory = group.isEmpty ? temporaryDirectory : (containerURL(forSecurityApplicationGroupIdentifier: group) ?? temporaryDirectory)
			resolved = Constant.isDebug ? directory.appendingPathComponent("Debug") : directory
			FileManager.appGroupURLs.mutate { $0[group] = resolved }
		}
		
		if Constant.isDebug, !fileExists(atPath: resolved.path) {
			try? createDirectory(atPath: resolved.path, withIntermediateDirectories: true, attributes: nil)
		}
		
		return resolved
	}
	
	/// Copies a file or folder from one URL to another.
	///
	/// Despite the name, the source is not removed, so this method copies rather than moves. It does nothing when the two URLs are equal or the source does not exist. Copying fails when the destination already exists, and the error is written to `Logger.global` instead of being thrown.
	///
	/// - Parameters:
	///   - from: The URL of the existing file or folder.
	///   - to: The destination URL. It must not exist yet.
	/// - Complexity: O(s), where s is the size of the copied item.
	func move(from: URL, to: URL) {
		guard
			from != to,
			fileExists(atPath: from.path, isDirectory: nil)
		else { return }
		
		do {
			try copyItem(at: from, to: to)
		} catch {
			Logger.global.log(basic: "❌ Moving error \(from) -> \(to) :: \(error)")
		}
	}
	
	/// Removes the immediate contents of a folder, leaving the folder itself in place.
	///
	/// Hidden items are skipped. Each removed item takes its own contents with it when it is a folder. Errors are ignored.
	///
	/// - Parameter at: The folder whose contents are removed.
	/// - Complexity: O(c), where c is the number of items directly inside the folder, plus the cost of removing their contents.
	func removeAllItems(at: URL) {
		let items = try? contentsOfDirectory(at: at, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
		items?.forEach { try? removeItem(at: $0) }
	}
}

// MARK: - Extension - Bundle

/// Version, display name, and app group metadata for `Bundle`.
public extension Bundle {
	
	/// The bundle name from `CFBundleName`, or an empty string when it is missing.
	///
	/// - Complexity: O(1).
	var appName: String { infoDictionary?["CFBundleName"] as? String ?? "" }
	
	/// The display name from `CFBundleDisplayName`, or an empty string when it is missing.
	///
	/// - Complexity: O(1).
	var displayName: String { infoDictionary?["CFBundleDisplayName"] as? String ?? "" }
	
	/// The build number from `CFBundleVersion`, or an empty string when it is missing.
	///
	/// - Complexity: O(1).
	var buildNumber: String { infoDictionary?["CFBundleVersion"] as? String ?? "" }
	
	/// The marketing version from `CFBundleShortVersionString`, or an empty string when it is missing.
	///
	/// - Complexity: O(1).
	var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
	
	/// A display string with the marketing version and build number, such as `v 1.2 (34)`.
	///
	/// - Complexity: O(1).
	var fullVersion: String { "v \(shortVersion) (\(buildNumber))" }
	
	/// The app group identifier used for shared storage, such as `group.com.example.app`.
	///
	/// Set it once at launch, before using `FileManager.appGroup` or `URLCache.appGroup`, because both resolve their locations from this value. An empty string means no app group, so storage falls back to the temporary directory.
	@objc static var appGroup: String = ""
}

// MARK: - Extension - URLCache

/// The shared app group URL cache.
public extension URLCache {
	
	private static let instances = ThreadSafe<[URL : URLCache]>(wrappedValue: [:])
	
	/// The in-memory capacity of `URLCache.appGroup`, in bytes: 32 MB.
	static let appGroupMemoryCapacity: Int = 32 * 1024 * 1024
	
	/// The on-disk capacity of `URLCache.appGroup`, in bytes: 512 MB.
	static let appGroupDiskCapacity: Int = 512 * 1024 * 1024
	
	private static var appGroupDirectory: URL {
		FileManager.default.appGroup.appendingPathComponent("Assets", isDirectory: true)
	}
	
	/// The shared URL cache stored in the app group container.
	///
	/// The cache lives in the `Assets` folder under `FileManager.appGroup`, using the capacities in `URLCache.appGroupMemoryCapacity` and `URLCache.appGroupDiskCapacity`. Each directory gets one instance, created on first access and reused afterward. The baseline `testURLCacheAppGroupAccess` measures 1,148 ns per access on iOS.
	///
	/// - Returns: The shared cache for the app group.
	/// - Complexity: O(1) after the first access. The first access creates the folder.
	/// - Important: The instance table is guarded by a lock, so access from any thread is safe.
	static var appGroup: URLCache {
		let directory = appGroupDirectory
		return instances.mutate { caches in
			if let cache = caches[directory] { return cache }
			try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
			let cache = URLCache(memoryCapacity: appGroupMemoryCapacity, diskCapacity: appGroupDiskCapacity, directory: directory)
			caches[directory] = cache
			return cache
		}
	}
	
	/// Clears the app group URL cache and deletes its folder.
	///
	/// The cached responses are removed, the instance is dropped from the table, and the `Assets` folder is deleted. The next access to `URLCache.appGroup` creates a new cache.
	///
	/// - Important: Do not keep a `URLCache` returned earlier and expect it to keep working after a flush. Read `URLCache.appGroup` again.
	/// - Complexity: O(n), where n is the number of files in the cache folder.
	static func flushAppGroup() {
		let directory = appGroupDirectory
		instances.mutate { caches in
			caches[directory]?.removeAllCachedResponses()
			caches.removeValue(forKey: directory)
		}
		try? FileManager.default.removeItem(at: directory)
	}
}

// MARK: - Extension - NSUserActivity

/// Deep link activities for `NSUserActivity`.
public extension NSUserActivity {
	
	/// Creates a web browsing activity from a deep link stored in a nested dictionary.
	///
	/// Use it to continue a link that arrives in a notification payload or in `userInfo`, when the link sits at a dot-separated key path. The default path is `data.deeplink`.
	///
	/// ```swift
	/// let activity = NSUserActivity(data: ["data": ["deeplink": "https://example.com/offers"]])
	/// ```
	///
	/// - Parameters:
	///   - data: The dictionary to search. Each path segment must be a dictionary key.
	///   - path: The dot-separated keys that lead to the link. The default is `data.deeplink`.
	/// - Returns: An activity of type `NSUserActivityTypeBrowsingWeb` whose `webpageURL` is the link, or `nil` if the path does not end in a string.
	/// - Complexity: O(k), where k is the number of path segments.
	/// - Important: The string is converted with `String.toURL`, so an invalid link becomes a fallback file URL instead of failing. Validate the string first when that matters.
	convenience init?(data: Any, path: String = "data.deeplink") {
		
		func extract(_ obj: Any, _ keys: [String]) -> Any? {
			guard let key = keys.first else { return obj }
			guard let dict = obj as? [String: Any], let value = dict[key] else { return nil }
			return extract(value, Array(keys.dropFirst()))
		}
		
		guard let deeplinkString = extract(data, path.components(separatedBy: ".")) as? String else { return nil }
		self.init(activityType: NSUserActivityTypeBrowsingWeb)
		webpageURL = deeplinkString.toURL
	}
}
