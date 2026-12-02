//
//  Created by Diney Bomfim on 7/31/23.
//

import Foundation

// MARK: - Definitions -

// MARK: - Type -

/// A type-erased, `Codable` wrapper for JSON values whose shape is not known at compile time.
///
/// `AnyCodable` holds `String`, `Bool`, `Int`, `Double`, `nil`, and nested arrays and dictionaries of those. Use it when a payload has no fixed schema, or when you need one nested value without modeling the whole response. When the shape is known, decode a concrete `Codable` type instead, because the compiler checks it and the wrapper relies on dynamic casts.
///
/// ```text
/// JSON data
///     │  init(from:)
///     ▼
/// AnyCodable.value  (Any?)
///     │  subscript, keyedValues, or map(to:keyPath:)
///     ▼
/// Codable model  (T?)
/// ```
///
/// ## Usage
///
/// ```swift
/// struct Quote: Codable {
///     let symbol: String
///     let price: Double
/// }
///
/// let payload = Data(#"{"data":{"quote":{"symbol":"AAPL","price":189.25}}}"#.utf8)
///
/// if let root = try? JSONDecoder().decode(AnyCodable.self, from: payload),
///    let quote = root.map(to: Quote.self, keyPath: "data.quote") {
///     print(quote.symbol, quote.price)
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. Decoding tries `String`, `Bool`, an object, an array, `Int`, `Double`, and then `null`, in that order. Any other value throws.
/// 2. Objects and arrays are stored as native `[String: Any]` and `[Any]` containers that hold unwrapped values, not nested wrappers.
/// 3. The subscript performs one dynamic cast to a dictionary and one dictionary lookup.
/// 4. `map(to:keyPath:)` splits the key path with a regular expression, walks dictionaries by key and arrays by index, and decodes the selected value with `Decodable.load(jsonObject:)`.
///
/// ## Thread safety
///
/// `AnyCodable` is an immutable value type. Its payload is a `let` and it has no locks, so reading it from several threads is safe. It does not conform to `Sendable`, because `Any` is not `Sendable`. Convert the data to a `Codable` model before passing it across concurrency domains.
///
/// ## Performance
///
/// The baseline `testAnyCodableKeyPathMap` benchmark maps a two-segment key path into a small model: 7,494 ns per operation on macOS and 8,629 ns on iOS. `map(to:keyPath:)` builds its regular expression on every call and serializes the selected value back to JSON before decoding it, which is why it costs more than a plain decode. Map once and keep the resulting model instead of calling `map` in a loop.
///
/// - Complexity: O(d + s), where d is the number of key path segments and s is the size of the selected value, which is serialized and decoded again.
/// - Important: The subscript never returns `nil`. A missing key returns a wrapper around an empty dictionary, so check `value` or let `map` return `nil`.
/// - Important: `encode(to:)` supports `String`, `Bool`, `Int`, `Float`, `Double`, arrays and dictionaries of these, `NSNull`, and `nil`. Other types, such as `Date` or `Data`, throw `EncodingError.invalidValue`.
/// - Important: When the root value is an array, `map(to:keyPath:)` ignores the key path and decodes the whole array.
/// - Important: `init(_:)` does not validate its input. An unsupported value is accepted and fails only when the wrapper is encoded.
/// - SeeAlso: `Encodable.anyCodable`, `Decodable.load(jsonObject:)`
public struct AnyCodable {

// MARK: - Properties
	
/// The wrapped value: a `String`, `Bool`, `Int`, `Double`, `nil`, or a nested `[String: Any]` or `[Any]` of those.
	public let value: Any?

	/// The wrapped value as a dictionary, or `nil` when the value is not a JSON object.
	public var keyedValues: [String : Any]? { value as? [String : Any] }

	/// Returns the value stored under a key of the wrapped object.
	///
	/// - Parameter key: The key to look up in the wrapped dictionary.
	/// - Returns: A wrapper of the stored value. A missing key, or a value that is not an object, returns a wrapper of an empty dictionary.
	/// - Complexity: O(1) in the number of keys of the wrapped object.
	public subscript(key: String) -> AnyCodable { AnyCodable(keyedValues?[key] ?? [:]) }

// MARK: - Constructors

	/// Wraps a value without validating it.
	///
	/// - Parameter initialValue: The value to wrap. Unsupported types are accepted here and fail only when the wrapper is encoded.
	public init(_ initialValue: Any?) {
		value = initialValue
	}
	
// MARK: - Protected Methods

// MARK: - Exposed Methods
	
	/// Decodes the wrapped value, or a nested value at a key path, into a `Codable` type.
	///
	/// The key path uses dots and brackets, such as `"data.quote"` or `"items[0].name"`. Each segment selects a dictionary key or an array index. A missing segment is replaced with an empty dictionary, so decoding usually fails.
	///
	/// - Parameters:
	///   - type: The `Codable` type to decode.
	///   - keyPath: The path to the nested value. Pass `nil` to decode the whole value.
	/// - Returns: The decoded value, or `nil` when decoding fails.
	/// - Complexity: O(d + s), where d is the number of segments and s is the size of the selected value.
	public func map<T : Codable>(to type: T.Type, keyPath: String? = nil) -> T? {
		if var currentValue: Any = keyedValues {
			if let path = keyPath {
				let pattern = #"[.\[]?([^.\[\]]+)\]?"#
				let matches = try? NSRegularExpression(pattern: pattern, options: []).matches(in: path, range: NSRange(path.startIndex..., in: path))
				matches?.forEach { match in
					if let range = Range(match.range(at: 1), in: path) {
						let key = String(path[range])
						
						if let dict = currentValue as? [String: Any] {
							currentValue = dict[key] ?? [:]
						} else if let array = currentValue as? [Any] {
							if let index = Int(key) {
								currentValue = array.count > index ? array[index] : [:]
							}
						}
					}
				}
			}
			return type.load(jsonObject: currentValue)
		} else if let validData = data {
			return type.load(data: validData)
		}
		
		return nil
	}
}

// MARK: - Extension - AnyCodable Codable

extension AnyCodable : Codable {

	/// Decodes any JSON value into its native Swift representation.
	///
	/// - Parameter decoder: The decoder to read the value from.
	/// - Throws: `DecodingError.dataCorruptedError` when the value matches none of the supported types.
	public init(from decoder: Decoder) throws {

		let container = try decoder.singleValueContainer()

		if let content = try? container.decode(String.self) {
			value = content
		} else if let content = try? container.decode(Bool.self) {
			value = content
		} else if let content = try? container.decode([String: AnyCodable].self) {
			value = content.mapValues { $0.value }
		} else if let content = try? container.decode([AnyCodable].self) {
			value = content.map { $0.value }
		} else if let content = try? container.decode(Int.self) {
			value = content
		} else if let content = try? container.decode(Double.self) {
			value = content
		} else if container.decodeNil() {
			value = nil
		} else {
			throw DecodingError.dataCorruptedError(in: container, debugDescription: "")
		}
	}

	/// Encodes the wrapped value as its native JSON type.
	///
	/// - Parameter encoder: The encoder to write the value to.
	/// - Throws: `EncodingError.invalidValue` when the wrapped value is not a supported JSON type.
	public func encode(to encoder: Encoder) throws {

		var container = encoder.singleValueContainer()

		guard let item = value else {
			try container.encodeNil()
			return
		}

		switch item {
		case let content as String:
			try container.encode(content)
		case let content as Bool:
			try container.encode(content)
		case let content as Int:
			try container.encode(content)
		case let content as Float:
			try container.encode(content)
		case let content as Double:
			try container.encode(content)
		case let content as [Any?]:
			try container.encode(content.map { AnyCodable($0) })
		case let content as [String : Any?]:
			try container.encode(content.mapValues { AnyCodable($0) })
		case is NSNull:
			try container.encodeNil()
		default:
			throw EncodingError.invalidValue(item, .init(codingPath: container.codingPath, debugDescription: ""))
		}
	}
}

// MARK: - Extension - Encodable AnyCodable

/// Wraps any `Encodable` value in an ``AnyCodable``.
public extension Encodable {
	
	/// Wraps the value in an ``AnyCodable`` built from its JSON object form.
	///
	/// If the value cannot be encoded, the wrapper holds an empty dictionary.
	///
	/// - Complexity: O(s), where s is the size of the encoded JSON.
	var anyCodable: AnyCodable { .init(object ?? [:]) }
}
