//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation
import CommonCrypto

// MARK: - Extension - String.CompareOptions

/// Search options for the regex helpers on `String`.
///
/// The options are not used directly. `String.hasMatch(regex:)` and `String.replacing(regex:with:)` pass them to Foundation's string search.
public extension String.CompareOptions {
	
	/// The options for a case-insensitive regular expression search.
	///
	/// Pass this value as the search options when a pattern from `String.RegEx` must match regardless of letter case.
	static var regEx: Self = [.regularExpression, .caseInsensitive]
}

// MARK: - Extension - String Encryption

/// Base64, SHA-256, HMAC, and regular expression helpers for `String`.
///
/// Every helper is a pure function over the string's UTF-8 bytes. None of them keeps state, so they are safe to call from any thread.
public extension String {
	
	/// Regular expression patterns for common input checks.
	///
	/// The patterns are not anchored, so `String.hasMatch(regex:)` returns `true` when a match appears anywhere in the string.
	/// Add `^` and `$` to a pattern to match the whole string. Pass a pattern to `String.hasMatch(regex:)` or
	/// `String.replacing(regex:with:)`.
	///
	/// ## Usage
	///
	/// ```swift
	/// let isEmail = "dev@example.com".hasMatch(regex: String.RegEx.email)
	/// let parentDomain = "api.example.com".replacing(regex: String.RegEx.subdomain, with: "$1")
	/// ```
	///
	/// - SeeAlso: `String.hasMatch(regex:)`, `String.replacing(regex:with:)`.
	struct RegEx {
		/// Matches an email address such as `name@example.com`.
		public static let email = "\\b[\\w\\.-]+@[\\w\\.-]+\\.\\w{1,10}\\b"
		/// Matches a run of at least eight digits.
		public static let phone8 = "[0-9]{8,}"
		/// Matches any text of at least eight characters that doesn't contain a line break.
		public static let password8 = ".{8,}"
		/// Matches everything up to the first dot, and captures the rest in group `1`.
		///
		/// Replacing with `"$1"` keeps only the parent domain, so `"api.example.com"` becomes `"example.com"`.
		public static let subdomain = ".*?\\.(.*)"
	}
	
	/// The base64 encoding of the string's UTF-8 bytes.
	///
	/// The result uses the standard alphabet with `=` padding, not the URL-safe variant.
	///
	/// ```swift
	/// let encoded = "hello".encryptBase64
	/// ```
	///
	/// - Complexity: O(n), where n is the number of UTF-8 bytes in the string.
	var encryptBase64: String { Data(self.utf8).base64EncodedString() }
	
	/// The UTF-8 text that the base64 text decodes to.
	///
	/// Returns an empty string when the receiver isn't valid base64, or when the decoded bytes aren't valid UTF-8.
	///
	/// - Complexity: O(n), where n is the number of characters in the base64 text.
	var decryptBase64: String {
		guard let data = Data(base64Encoded: self) else { return "" }
		return String(data: data, encoding: .utf8) ?? ""
	}
	
	/// The lowercase hexadecimal SHA-256 digest of the string's UTF-8 bytes.
	///
	/// The result is always 64 characters long.
	///
	/// - Complexity: O(n), where n is the number of UTF-8 bytes, plus one formatting step per digest byte.
	var sha256: String {
		guard let bytes = data(using: .utf8)?.sha256(header: nil) else { return self }
		return Data(bytes).map { String(format: "%02hhx", $0) }.joined()
	}
	
	/// Encodes the string in base64 the given number of times.
	///
	/// Each pass encodes the previous result, so `by: 2` is `encryptBase64` applied twice.
	///
	/// ```swift
	/// let twice = "hello".encryptBase64(by: 2)
	/// let original = twice.decryptBase64(by: 2)
	/// ```
	///
	/// - Parameter by: The number of encoding passes. Must be `1` or greater.
	/// - Returns: The string after the last encoding pass.
	/// - Complexity: O(k · n), where k is `by` and n is the length of the string.
	/// - Important: A value below `1` traps at runtime, because the pass range `1...by` is invalid.
	func encryptBase64(by: Int) -> String { (1...by).reduce(self) { result, _ in result.encryptBase64 } }
	
	/// Decodes base64 the given number of times.
	///
	/// Each pass decodes the previous result, so `by: 2` is `decryptBase64` applied twice. Once a pass fails, the result is an empty string.
	///
	/// - Parameter by: The number of decoding passes. Must be `1` or greater.
	/// - Returns: The string after the last decoding pass, or an empty string when a pass fails.
	/// - Complexity: O(k · n), where k is `by` and n is the length of the string.
	/// - Important: A value below `1` traps at runtime, because the pass range `1...by` is invalid.
	func decryptBase64(by: Int) -> String { (1...by).reduce(self) { result, _ in result.decryptBase64 } }
	
	/// Returns a Boolean value that shows whether the regular expression matches anywhere in the string.
	///
	/// The search ignores letter case and doesn't need the pattern to cover the whole string.
	///
	/// ```swift
	/// let hasPhone = "call 20261202 today".hasMatch(regex: String.RegEx.phone8)
	/// ```
	///
	/// - Parameter regex: The regular expression pattern to search for.
	/// - Returns: `true` when at least one match exists, otherwise `false`.
	/// - Complexity: Depends on the pattern and the string length, because the regular expression engine can backtrack. Foundation compiles the pattern on every call.
	/// - SeeAlso: `String.RegEx`, `String.replacing(regex:with:)`.
	func hasMatch(regex: String) -> Bool { range(of: regex, options: .regEx) != nil }
	
	/// Returns a copy of the string with every match of the regular expression replaced.
	///
	/// The search ignores letter case. The `with` value is a regular expression template, so `$1` inserts the first capture group.
	///
	/// ```swift
	/// let masked = "price 42.56 USD".replacing(regex: "[0-9]", with: "#")
	/// ```
	///
	/// - Parameters:
	///   - regex: The regular expression pattern to find.
	///   - with: The template that replaces each match.
	/// - Returns: The new string. It's equal to the receiver when nothing matches.
	/// The 2.1.1 M4 Pro baseline measures this call at 1840 ns on macOS (`testRegexReplacing`, a short string with digits).
	/// Foundation compiles the pattern on every call.
	///
	/// - Complexity: Depends on the pattern and the string length.
	/// - SeeAlso: `String.RegEx`, `String.hasMatch(regex:)`.
	func replacing(regex: String, with: String) -> Self { replacingOccurrences(of: regex, with: with, options: .regEx) }
	
	/// The lowercase hexadecimal HMAC-SHA256 of the string's UTF-8 bytes, keyed with `key`.
	///
	/// The result is always 64 characters long. It's the hex form of `Data.hmacSHA256(key:)` applied to the string's UTF-8 bytes.
	///
	/// ```swift
	/// let signature = "payload".hmacSHA256(key: "secret")
	/// ```
	///
	/// The 2.1.1 M4 Pro baseline measures this call at 18855 ns on macOS (`testHMACSHA256`, a short message and a short key).
	///
	/// - Parameter key: The secret key. Use an ASCII key, see `Data.hmacSHA256(key:)`.
	/// - Returns: The hex digest of the HMAC.
	/// - Complexity: O(n + k), where n is the message length and k is the key length.
	/// - SeeAlso: `String.hmacSHA512(key:)`, `Data.hmacSHA256(key:)`.
	func hmacSHA256(key: String) -> String {
		guard let bytes = data(using: .utf8)?.hmacSHA256(key: key) else { return self }
		return Data(bytes).map { String(format: "%02hhx", $0) }.joined()
	}
	
	/// The lowercase hexadecimal HMAC-SHA512 of the string's UTF-8 bytes, keyed with `key`.
	///
	/// The result is always 128 characters long.
	///
	/// - Parameter key: The secret key. Use an ASCII key, see `Data.hmacSHA512(key:)`.
	/// - Returns: The hex digest of the HMAC.
	/// - Complexity: O(n + k), where n is the message length and k is the key length.
	/// - SeeAlso: `String.hmacSHA256(key:)`, `Data.hmacSHA512(key:)`.
	func hmacSHA512(key: String) -> String {
		guard let bytes = data(using: .utf8)?.hmacSHA512(key: key) else { return self }
		return Data(bytes).map { String(format: "%02hhx", $0) }.joined()
	}
}

// MARK: - Extension - Sequence Encryption

/// Hexadecimal text for a sequence of bytes.
///
/// Use it on the byte arrays that the `Data` digest helpers return, such as `Data.sha256(header:)`.
public extension Sequence where Self.Element == UInt8 {
	
	/// The lowercase hexadecimal text of the bytes, two characters per byte.
	///
	/// ```swift
	/// let bytes: [UInt8] = [0xDE, 0xAD]
	/// let text = bytes.hex
	/// ```
	///
	/// - Complexity: O(n²), where n is the number of bytes, because each step builds a new string from the accumulated text.
	var hex: String { reduce("") { "\($0)\(String(format: "%02x", $1))" } }
}

// MARK: - Extension - Data Encryption

/// SHA-256, SHA-512, and HMAC digests of the data's bytes.
///
/// The digests are returned as byte arrays. Convert them with `Sequence.hex` to get text. Every helper is a pure function and is safe to call from any thread.
public extension Data {
	
	/// Returns the 32-byte SHA-256 digest of the header followed by the data's bytes.
	///
	/// The header is prepended before hashing, so the digest covers `header + self`. The header is how
	/// ``RESTAuthenticator`` hashes a public key with its RSA 2048 ASN.1 prefix.
	///
	/// ```swift
	/// let digest = Data("abc".utf8).sha256()
	/// let hex = digest.hex
	/// ```
	///
	/// The 2.1.1 M4 Pro baseline measures this call on 1 KB at 594 ns on macOS (`testSHA256OfOneKilobyte`, with no header).
	///
	/// - Parameter header: Bytes hashed before the receiver's bytes. Pass `nil` to hash only the receiver.
	/// - Returns: The 32-byte digest.
	/// - Complexity: O(n + h), where n is the data length and h is the header length. The header and the data are copied into one buffer first.
	/// - Important: The length goes through `CC_LONG`, which is a 32-bit value, so inputs of 4 GB or more aren't supported.
	func sha256(header: [UInt8]? = nil) -> [UInt8] {
		var keyWithHeader = header != nil ? Data(header!) : Data()
		keyWithHeader.append(self)
		var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
		keyWithHeader.withUnsafeBytes {
			_ = CC_SHA256($0.baseAddress, CC_LONG(keyWithHeader.count), &digest)
		}
		
		return digest
	}
	
	/// Returns the 32-byte HMAC-SHA256 of the data's bytes, keyed with `key`.
	///
	/// ```swift
	/// let mac = Data("payload".utf8).hmacSHA256(key: "secret")
	/// ```
	///
	/// - Parameter key: The secret key. See the note below for how non-ASCII keys are handled.
	/// - Returns: The 32-byte HMAC.
	/// - Complexity: O(n + k), where n is the data length and k is the key length.
	/// - Important: The key length passed to `CCHmac` is `key.count`, which counts characters, not UTF-8 bytes. For ASCII keys the two match. For a key with multi-byte characters, such as `"é"`, the HMAC uses fewer bytes than the key contains, so the result differs from a standard HMAC. Use ASCII keys until this is fixed.
	func hmacSHA256(key: String) -> [UInt8] {
		var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
		withUnsafeBytes {
			CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA256), key, key.count, $0.baseAddress, count, &digest)
		}
		return digest
	}
	
	/// Returns the 64-byte HMAC-SHA512 of the data's bytes, keyed with `key`.
	///
	/// ```swift
	/// let mac = Data("payload".utf8).hmacSHA512(key: "secret")
	/// ```
	///
	/// - Parameter key: The secret key. See the note below for how non-ASCII keys are handled.
	/// - Returns: The 64-byte HMAC.
	/// - Complexity: O(n + k), where n is the data length and k is the key length.
	/// - Important: The key length passed to `CCHmac` is `key.count`, which counts characters, not UTF-8 bytes. For ASCII keys the two match. For a key with multi-byte characters, such as `"é"`, the HMAC uses fewer bytes than the key contains, so the result differs from a standard HMAC. Use ASCII keys until this is fixed.
	func hmacSHA512(key: String) -> [UInt8] {
		var digest = [UInt8](repeating: 0, count: Int(CC_SHA512_DIGEST_LENGTH))
		withUnsafeBytes {
			CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA512), key, key.count, $0.baseAddress, count, &digest)
		}
		return digest
	}
	
	/// Returns the 64-byte SHA-512 digest of the data's bytes.
	///
	/// ```swift
	/// let digest = Data("abc".utf8).sha512()
	/// ```
	///
	/// - Returns: The 64-byte digest.
	/// - Complexity: O(n), where n is the data length.
	/// - Important: The length goes through `CC_LONG`, which is a 32-bit value, so inputs of 4 GB or more aren't supported.
	func sha512() -> [UInt8] {
		var digest = [UInt8](repeating: 0, count: Int(CC_SHA512_DIGEST_LENGTH))

		_ = digest.withUnsafeMutableBytes { digestBytes -> UInt8 in
			withUnsafeBytes { messageBytes -> UInt8 in
				if let mb = messageBytes.baseAddress,
				   let db = digestBytes.bindMemory(to: UInt8.self).baseAddress {
					let length = CC_LONG(count)
					CC_SHA512(mb, length, db)
				}
				return 0
			}
		}

		return digest
	}
}
