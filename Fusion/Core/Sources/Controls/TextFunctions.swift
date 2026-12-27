//
//  Created by Diney Bomfim on 8/2/23.
//

import Foundation

// MARK: - Type - Searcheable

/// A type that exposes one string that search functions can match against.
///
/// Adopt it when a model should be found by typing part of its name, code, or other text. Pair the searchable text with `String.containsCharacters(_:isCaseSensitive:)` or `String.containsSequence(_:isCaseSensitive:)`. Both ignore diacritics, and they ignore case unless you ask for a case-sensitive match.
///
/// ```text
/// model ──► searchableText ──► containsSequence(query)
///                                     │
///                     true ───────────┴──────── false
///                  show in results          hide from results
/// ```
///
/// ## Usage
///
/// ```swift
/// struct Contact: Searcheable {
///     let name: String
///     let email: String
///
///     var searchableText: String { name + " " + email }
/// }
///
/// let contacts: [Contact] = [
///     Contact(name: "Ana Souza", email: "ana@example.com"),
///     Contact(name: "Bruno Lima", email: "bruno@example.com")
/// ]
/// let matches = contacts.filter { $0.searchableText.containsSequence("ana") }
/// ```
///
/// ## Behind the scenes
///
/// 1. The protocol has one requirement, ``searchableText``, which the conforming type builds as a plain string.
/// 2. ``CountryInfo`` conforms by joining its ISO codes, name, flag, and phone code with spaces.
/// 3. The search functions normalize both strings, lowercasing and removing diacritics, and then compare them.
///
/// ## Thread safety
///
/// The protocol holds no state. Thread safety depends on the conforming type. A value type with immutable stored properties is safe to read from any thread.
///
/// ## Performance
///
/// No baseline benchmark measures the protocol itself. `String.containsCharacters(_:isCaseSensitive:)` measures 461 ns per call on macOS in the 2.1.1 baseline. Build ``searchableText`` once, not on every keystroke, when the model is large.
///
/// - Complexity: O(*s*) to build ``searchableText``, where *s* is the number of characters in the text.
/// - SeeAlso: `String.containsCharacters(_:isCaseSensitive:)`, `String.containsSequence(_:isCaseSensitive:)`
public protocol Searcheable {
	
	/// The text that search functions match against.
	///
	/// Include every field a user might type, such as names, codes, and identifiers. Keep it short, because the search reads the whole string on every call.
	var searchableText: String { get }
}

/// A dictionary of text attributes, using the same keys and values as `NSAttributedString`.
///
/// Keys come from `NSAttributedString.Key`, such as `.font`, `.foregroundColor`, and `.kern`. Pass a value of this type to the `styled` methods of ``TextConvertible``.
public typealias TextAttributes = [NSAttributedString.Key : Any]

// MARK: - Type - TextConvertible

/// A value that can be styled, combined, and searched as text, whether it is a `String`, a `Substring`, or an `NSAttributedString`.
///
/// Use `TextConvertible` as the parameter type when a function should accept plain or styled text without caring which one it gets. Plain `String` values and attributed strings then use the same styling and placeholder API. Choose this protocol over working with `NSAttributedString` directly when you want the same call to work on both.
///
/// ```text
/// String ─┐
/// Substring ─┼──► TextConvertible ──► styled / replacing / appending
/// NSAttributedString ─┘                       │
///                                            ▼
///                                 NSAttributedString (new value)
/// ```
///
/// ## Usage
///
/// ```swift
/// let greeting = "Hello world".styled([.kern: 2.0], onText: "world", options: [])
///
/// let receipt = "{item} costs {price}".replacing(with: ["Coffee", "3.50"], placeholders: ["{item}", "{price}"])
///
/// let line = "Total: ".appending(greeting)
/// ```
///
/// ## Behind the scenes
///
/// 1. The requirements are implemented once in a `public extension TextConvertible`. `String`, `String.SubSequence`, and `NSAttributedString` conform to the protocol with no extra code.
/// 2. Styling creates an `NSMutableAttributedString` and adds attributes to a range found with `NSString.range(of:options:)`.
/// 3. Regex replacement finds the first match with `String.range(of:options:)` and the `.regularExpression` option. It then joins the text before the match, the new value, and the text after the match.
/// 4. Placeholders are turned into regular expressions by escaping their braces. Each value replaces the first match of its placeholder, in order.
/// 5. The `+` operators check `Locale.preferredLocale` for right-to-left text and swap the operands when needed.
///
/// ## Thread safety
///
/// Every conforming type is a value type or an immutable class, and each method builds a new value instead of changing the receiver. All methods are safe to call from any thread.
///
/// ## Performance
///
/// No baseline benchmark covers these methods. Each call copies the text, so the cost grows with the length of the text. Styling a long text on every frame is expensive, so cache the result and build it once per change.
///
/// - Complexity: O(*n*) for one styling or appending call, where *n* is the length of the text. ``replacing(with:placeholders:)`` is O(*n* · *k*), where *k* is the number of placeholders.
/// - Important: Regex and placeholder methods replace only the first match of each pattern.
/// - SeeAlso: ``TextAttributes``, ``Searcheable``
public protocol TextConvertible {
	
	/// The plain text, without any styling.
	var content: String { get }
	
	/// Draws the text on the given target. The target type is defined by the conforming type.
	///
	/// - Parameter target: The target to receive the text.
	func render(on target: Any?)
	
	/// Applies the attributes to the whole text and returns a new attributed string.
	///
	/// Calls can be chained. Each call adds its attributes on top of the previous ones, and it replaces existing values for the same keys.
	///
	/// - Parameter attributes: The ``TextAttributes`` to be applied.
	/// - Returns: The new attributed string.
	func styled(_ attributes: TextAttributes) -> NSAttributedString
	
	/// Applies the attributes to the whole text, with control over existing styles.
	///
	/// With `overriding` set to `true`, the new attributes replace existing values for the same keys. With `false`, the receiver is returned without any attributes added. For a plain `String` the flag has no effect, because it has no existing attributes.
	///
	/// - Parameters:
	///   - attributes: The ``TextAttributes`` to be applied.
	///   - overriding: Defines if old styles will be overriden.
	/// - Returns: The new attributed string.
	func styled(_ attributes: TextAttributes, overriding: Bool) -> NSAttributedString
	
	/// Applies the attributes to the first occurrence of a given text string.
	///
	/// Only the first match is styled. The rest of the text is unchanged. If the text is not found, the result has no new attributes.
	///
	/// - Parameters:
	///   - attributes: The ``TextAttributes`` to be applied.
	///   - onText: The text string to be applied the new attributes on.
	///   - options: The string comparison options. Default is case sensitive.
	/// - Returns: The new attributed string.
	func styled(_ attributes: TextAttributes, onText: String, options: NSString.CompareOptions) -> NSAttributedString
	
	/// Styles the text between HTML-like tag pairs and removes the tags.
	///
	/// The keys of `tags` are tag names, such as `"b"`, and each value is the attributes applied to the text between `<b>` and `</b>`. The tag names are used as regular expression text, so escape special characters in them. If no tag matches, the receiver is returned unchanged.
	///
	/// - Parameter tags: Dictionary mapping HTML tags to their corresponding TextAttributes.
	/// - Returns: The receiver, or a styled attributed string when a tag matched, with the HTML tags removed.
	func styledHTML(_ tags: [String: TextAttributes]) -> TextConvertible
	
	/// Appends multiple arguments to the current text, in the order given.
	///
	/// Only `String` and `NSAttributedString` arguments are appended. Other conforming types are skipped. This method does not reverse the order for right-to-left languages. Use the `+` operators for direction-aware concatenation.
	///
	/// - Parameter rhs: A variable number of arguments to be appended, each of which can be a `TextConvertible`.
	/// - Returns: A new `NSAttributedString` with the concatenated result.
	func appending(_ rhs: TextConvertible...) -> NSAttributedString
}

extension String : TextConvertible { }

extension String.SubSequence : TextConvertible { }

extension NSAttributedString : TextConvertible { }

// MARK: - Extension - TextConvertible

/// Default implementations for ``TextConvertible``, such as styling and placeholder replacement.
public extension TextConvertible {
	
	/// The attributes of the first character, or an empty dictionary for plain text.
	///
	/// Only the first character is inspected, so a text with mixed styles reports the style of its start.
	/// - Complexity: O(1).
	var attributes: TextAttributes {
		guard let attributed = (self as? NSAttributedString), attributed.length > 0 else { return [:] }
		return attributed.attributes(at: 0, effectiveRange: nil)
	}
	
	/// Replaces the first text matched by a regular expression with the provided text.
	///
	/// The search is case-insensitive. Only the first match is replaced, and the text before and after it keeps its attributes.
	///
	/// - Parameters:
	///   - regex: The regular expression pattern to search for.
	///   - withText: The text to replace the matched pattern.
	/// - Returns: A `TextConvertible` object with the replaced text. If there is no match, the receiver is returned.
	/// - Complexity: O(*n*), where *n* is the length of the text, because the text is copied around the match.
	func replacing(regex: String, withText: TextConvertible) -> TextConvertible {
		if let range = content.range(of: regex, options: [.regularExpression, .caseInsensitive]) {
			let mutableText: NSMutableAttributedString
			let nsRange = NSRange(range, in: content)
			
			if let attributed = self as? NSAttributedString {
				mutableText = NSMutableAttributedString(attributedString: attributed)
			} else {
				mutableText = NSMutableAttributedString(string: content)
			}
			
			let preText = mutableText.attributedSubstring(from: NSRange(location: 0, length: nsRange.lowerBound))
			let postText = mutableText.attributedSubstring(from: NSRange(location: nsRange.upperBound, length: mutableText.length - nsRange.upperBound))
			
			return preText.appending(withText).appending(postText)
		}
		
		return self
	}
	
	/// Replaces placeholders in the text with the given values, in order.
	///
	/// Each placeholder is a regular expression that matches its first occurrence. When `placeholders` is `nil`, every placeholder matches any `{...}` group, so the values are used in the order they appear. Named placeholders let the values be placed in any order.
	///
	/// With default placeholders, `"{KG}kg is equal {gr}g"` replaced with `["5", "5000"]` gives `"5kg is equal 5000g"`.
	///
	/// With named placeholders, `"{KG}kg is equal {gr}g"` replaced with `["5000", "5"]` and `["{KG}", "{gr}"]` gives `"5000kg is equal 5g"`.
	///
	/// - Parameters:
	///   - template: An array containing the actual values to be replaced
	///   - placeholders: An array containing the named placeholders. Ommiting this parameter takes advantage of default placeholders.
	/// - Returns: A `TextConvertible` with the placeholders replaced. Use ``content`` to read it as a plain string.
	/// - Complexity: O(*n* · *k*), where *n* is the length of the text and *k* is the number of values.
	func replacing(with template: [TextConvertible], placeholders: [String]? = nil) -> TextConvertible {
		let elements = placeholders ?? Array(repeating: "{.*?}", count: template.count)
		let pattern = elements.map { $0.replacingOccurrences(of: "{", with: "\\{").replacingOccurrences(of: "}", with: "\\}") }
		var result: TextConvertible = self
		zip(pattern, template).forEach { result = result.replacing(regex: $0, withText: $1) }
		return result
	}
	
	/// Replaces the default `{...}` placeholders in the text with the given values, in order.
	///
	/// This is the variadic form of ``replacing(with:placeholders:)`` with default placeholders.
	///
	/// - Parameter template: The new values.
	/// - Returns: A `TextConvertible` with the values in place of the placeholders.
	func replacing(_ template: TextConvertible...) -> TextConvertible {
		replacing(with: template)
	}
	
	/// The default implementation does nothing. Types that draw text override this method.
	///
	/// - Parameter on: The target that would receive the text.
	func render(on: Any?) { }
	
	/// Applies the attributes to the whole text, replacing existing values for the same keys.
	///
	/// This is the same as calling ``styled(_:overriding:)`` with `overriding` set to `true`.
	///
	/// - Parameter attributes: The ``TextAttributes`` to be applied.
	/// - Returns: The new attributed string.
	func styled(_ attributes: TextAttributes) -> NSAttributedString { styled(attributes, overriding: true) }
	
	/// Applies the attributes to the first occurrence of a given text string. The default options are case sensitive.
	///
	/// - Parameters:
	///   - attributes: The ``TextAttributes`` to be applied.
	///   - onText: The text string to be applied the new attributes on.
	///   - options: The string comparison options. Default is `[]`, which is case sensitive.
	/// - Returns: The new attributed string.
	/// - Complexity: O(*n*), where *n* is the length of the text.
	func styled(_ attributes: TextAttributes, onText: String, options: NSString.CompareOptions = []) -> NSAttributedString {
		let attributedString = NSMutableAttributedString(attributedString: styled(self.attributes))
		let range = (content as NSString).range(of: onText, options: options)
		
		if range.location != NSNotFound {
			attributedString.addAttributes(attributes, range: range)
		}
		
		return attributedString
	}
	
	/// Styles the text between each tag pair in `tags` and removes the tags.
	///
	/// Each tag is matched with a regular expression, and the matches are replaced one at a time until none remain. Tag names are used as regular expression text.
	///
	/// - Parameter tags: Dictionary mapping HTML tags to their corresponding TextAttributes.
	/// - Returns: The receiver, or a styled attributed string when a tag matched, with the HTML tags removed.
	/// - Complexity: O(*n* · *m*), where *n* is the length of the text and *m* is the number of tag matches.
	func styledHTML(_ tags: [String: TextAttributes]) -> TextConvertible {
		var result: TextConvertible = self
		
		tags.forEach { tag, style in
			let pattern = "<\(tag).*?>(.*?)</\(tag).*?>"
			while result.content.hasMatch(regex: pattern) {
				let styled = result.content.replacing(regex: ".*?\(pattern).*", with: "$1").styled(style)
				result = result.replacing(regex: pattern, withText: styled)
			}
		}
		
		return result
	}
}

// MARK: - Extension - TextStyle

/// Attribute helpers for ``TextAttributes``.
public extension TextAttributes {
	
	/// Returns a copy of the dictionary with the given attributes added.
	///
	/// When a key exists in both dictionaries, the value from `attributes` wins.
	///
	/// - Parameter attributes: The attributes to add.
	/// - Returns: The merged attributes.
	/// - Complexity: O(*a* + *b*), where *a* and *b* are the sizes of the two dictionaries.
	func attributed(_ attributes: TextAttributes) -> Self {
		merging(attributes) { $1 }
	}
}

// MARK: - Extension - String

/// Text helpers for digits, diacritics, numerals, styling, and searching.
public extension String {
	
// MARK: - Properties
	
	/// The string itself. It lets `String` satisfy ``TextConvertible/content``.
	var content: String { self }
	
	/// Returns only the ASCII digits `0`–`9` of the string, dropping every other character.
	///
	/// Non-Latin numerals are dropped too. Call ``usingWesternArabicNumerals`` first to convert them.
	/// - Complexity: O(*n*), where *n* is the length of the string.
	var digits: String { filter("0123456789".contains) }
	
	/// Returns the string with diacritic marks removed, such as `é` → `e`, `ë` → `e`, and `õ` → `o`.
	///
	/// The search functions `containsCharacters(_:isCaseSensitive:)` and `containsSequence(_:isCaseSensitive:)` use this value, so accents never affect a match.
	/// - Complexity: O(*n*), where *n* is the length of the string.
	var noDiacritic: String { folding(options: .diacriticInsensitive, locale: nil) }
	
	/// Returns the string with every numeral converted to Western Arabic digits, also called ASCII, Latin, or European digits.
	///
	/// For example, `"٣ × ٢"` becomes `"3 × 2"`. Other characters are kept as they are. It calls ``convertedDigitsToLocale(_:)`` with the locale `EN`. The `testConvertedDigitsToLocale` benchmark measures 32,157 ns per call on macOS in the 2.1.1 baseline.
	var usingWesternArabicNumerals: String { convertedDigitsToLocale(.init(identifier: "EN")) }
	
	/// The number of characters after the last dot, which is the decimal precision when the string uses a dot as the separator.
	///
	/// A string without a dot returns the length of the whole string, so `"1234"` returns `4`. Check for a dot first if you need to tell the two cases apart.
	/// - Complexity: O(*n*), where *n* is the length of the string.
	var inferredPrecision: Int? { components(separatedBy: ".").last?.count }
	
// MARK: - Protected Methods
	
	private static let nonDigitRegex: NSRegularExpression? = try? NSRegularExpression(pattern: "\\D")
	
	private var removingNonDigits: String {
		guard let regex = Self.nonDigitRegex else { return replacingOccurrences(of: "\\D", with: "", options: .regularExpression) }
		return regex.stringByReplacingMatches(in: self, range: NSRange(startIndex..., in: self), withTemplate: "")
	}
	
	internal func decimalComponents(locale: Locale = .preferredLocale) -> (integer: String, fraction: String) {
		let decimalSeparator = locale.decimalSeparator ?? "."
		let components = components(separatedBy: decimalSeparator)
		let integer = components.first?.removingNonDigits ?? ""
		let fraction = components.last?.removingNonDigits ?? ""
		let value = Double(self) ?? 0
		let signedInteger = value < 0 ? "-\(integer)" : integer
		
		return components.count > 1 ? (signedInteger, fraction) : (signedInteger, "")
	}
	
// MARK: - Exposed Methods
	
	func styled(_ attributes: TextAttributes, overriding: Bool) -> NSAttributedString { .init(string: self, attributes: attributes) }
	
	/// Converts a localized numeric string into `Double`, using the locale's decimal separator.
	///
	/// The integer and fraction parts are read from the digits of the string, so grouping separators are ignored. The sign is read from `Double(self)`, which uses a dot as the decimal separator. For a locale with a comma as the decimal separator, a negative value such as `"-1,5"` returns the positive `1.5`, because `Double("-1,5")` fails.
	///
	/// - Parameters:
	///   - decimals: Max decimal digits to keep. `nil` = keep all. The fraction is truncated, not rounded.
	///   - locale: Locale used for parsing. Defaults to `.preferredLocale`.
	/// - Returns: The parsed value, or `0` if the string has no digits.
	/// - Complexity: O(*n*), where *n* is the length of the string.
	func toDouble(decimals: Int? = nil, locale: Locale = .preferredLocale) -> Double {
		let components = decimalComponents(locale: locale)
		guard !components.fraction.isEmpty else { return Double(components.integer) ?? 0 }
		let fraction = decimals.map { String(components.fraction.prefix($0)) } ?? components.fraction
		return Double("\(components.integer).\(fraction)") ?? 0
	}
	
	func normalizingDecimals(locale: Locale = .preferredLocale) -> String? {
		guard utf8.contains(where: { $0 < 48 || $0 > 57 }) else { return self }
		var head = "", tail = ""
		var mark, lead: Unicode.Scalar?
		var count = 0, signs = 0, commas = 0, dots = 0, firstEnd = 0, lastEnd = 0, lastGroup = 0
		var isEvenlyGrouped = true
		
		for scalar in unicodeScalars where (33..<128).contains(scalar.value) || !CharacterSet.whitespacesAndNewlines.contains(scalar) {
			guard scalar == "," || scalar == "." else {
				if mark == nil, lead == nil {
					if scalar == "-" || scalar == "+" { signs += 1 } else { lead = scalar }
				}
				tail.unicodeScalars.append(scalar)
				count += 1
				continue
			}
			if mark == nil {
				firstEnd = count
			} else {
				lastGroup = count - lastEnd
				isEvenlyGrouped = isEvenlyGrouped && (2...3).contains(lastGroup)
			}
			if scalar == "," { commas += 1 } else { dots += 1 }
			mark = scalar
			lastEnd = count
			head.append(tail)
			tail = ""
		}
		
		guard let mark else { return tail }
		let separator = locale.decimalSeparator ?? "."
		let isSingle = (mark == "," ? commas : dots) == 1
		let isGrouped = isEvenlyGrouped && (1...3).contains(firstEnd - signs) && lead != "0"
		
		if commas > 0, dots > 0 {
			guard isSingle, isGrouped, lastGroup == 3 else { return nil }
		} else {
			let grouping = separator == "," || separator == "." ? locale.groupingSeparator : ","
			if !isSingle || String(mark) == grouping, isGrouped, count - lastEnd == 3 {
				head.append(tail)
				return head
			}
			guard isSingle else { return nil }
		}
		
		head.append(separator)
		head.append(tail)
		return head
	}
	
	/// Converts any numeral in the string to the numerals of a given locale, preserving all non-numeral characters as they are.
	///
	/// The method builds one map entry per digit, from a cached `NumberFormatter` for the locale, and then replaces each digit in the string. The `testConvertedDigitsToLocale` benchmark measures 32,157 ns per call on macOS in the 2.1.1 baseline, so keep it off the per-frame path.
	///
	/// - Parameter locale: The target locale of the new numerals.
	/// - Returns: The new string with the converted numerals.
	/// - Complexity: O(*d* · *n*), where *d* is the number of digits and *n* is the length of the string.
	func convertedDigitsToLocale(_ locale: Locale = .preferredLocale) -> String {
		let digitsOnly = components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
		let formatter = NumberFormatterCache.digitFormatter(for: locale)

		let maps: [(original: String, converted: String)] = digitsOnly.map {
			let original = String($0)
			guard
				let digit = formatter.number(from: original),
				let localized = formatter.string(from: digit)
			else { return ("", "") }
			
			return (original, localized)
		}

		return maps.reduce(self) { converted, map in
			converted.replacingOccurrences(of: map.original, with: map.converted)
		}
	}
	
	/// Searches for the characters of `text` in order inside the string, not necessarily next to each other.
	///
	/// This is a subsequence match, which suits fuzzy search. For example, `"ms"` matches `"Maths"`. Diacritics are always ignored, and case is ignored unless `isCaseSensitive` is `true`.
	///
	/// - Parameters:
	///   - text: The sequence of character to search for.
	///   - isCaseSensitive: Defines if the algorithm will consider the character case. Default is `false`.
	/// - Returns: A `Bool` indicating if the search was successful.
	/// - Complexity: O(*n* · *m*), where *n* is the length of the string and *m* is the length of `text`, because each step indexes into the search text.
	/// - Important: The `testContainsCharacters` benchmark measures 461 ns per call on macOS in the 2.1.1 baseline.
	func containsCharacters(_ text: String, isCaseSensitive: Bool = false) -> Bool {
		let criteria = (isCaseSensitive ? text : text.lowercased()).noDiacritic
		let query = (isCaseSensitive ? self : lowercased()).noDiacritic
		let searchCount = criteria.count
		var pointer = 0
		
		for character in query {
			guard pointer < searchCount else { break }
			let index = criteria.index(criteria.startIndex, offsetBy: pointer)
			
			if character == criteria[index] {
				pointer += 1
			}
		}
		
		return pointer >= searchCount
	}
	
	/// Searches for `text` as one exact, contiguous sequence inside the string.
	///
	/// Diacritics are always ignored, and case is ignored unless `isCaseSensitive` is `true`.
	///
	/// - Parameters:
	///   - text: The sequence of character to search for.
	///   - isCaseSensitive: Defines if the algorithm will consider the character case. Default is `false`.
	/// - Returns: A `Bool` indicating if the search was successful.
	/// - Complexity: Depends on the substring search of the standard library. No baseline benchmark covers this method.
	func containsSequence(_ text: String, isCaseSensitive: Bool = false) -> Bool {
		let criteria = (isCaseSensitive ? text : text.lowercased()).noDiacritic
		let query = (isCaseSensitive ? self : lowercased()).noDiacritic
		return query.contains(criteria)
	}
	
	/// Returns a new attributed string made of this text followed by the arguments, in the order given.
	///
	/// Only `String` and `NSAttributedString` arguments are appended. Other conforming types are skipped.
	///
	/// - Parameter rhs: The values to append, in order.
	/// - Returns: A new `NSAttributedString` with the concatenated result.
	/// - Complexity: O(*n* · *k*), where *n* is the total length and *k* is the number of arguments.
	@inlinable func appending(_ rhs: TextConvertible...) -> NSAttributedString { rhs.reduce(NSAttributedString(string: self)) { $0.appending($1) } }
	
	/// Concatenates a string and an attributed value, respecting right-to-left languages.
	///
	/// When `Locale.preferredLocale` is right to left, the attributed value is placed first.
	///
	/// - Parameters:
	///   - lhs: The string on the left.
	///   - rhs: The value on the right.
	/// - Returns: A new `NSAttributedString` with the concatenated result.
	@inlinable static func + (lhs: String, rhs: TextConvertible) -> NSAttributedString { NSAttributedString(string: lhs) + rhs }
	
	/// Concatenates an attributed value and a string, respecting right-to-left languages.
	///
	/// When `Locale.preferredLocale` is right to left, the string is placed first.
	///
	/// - Parameters:
	///   - lhs: The value on the left.
	///   - rhs: The string on the right.
	/// - Returns: A new `NSAttributedString` with the concatenated result.
	@inlinable static func + (lhs: TextConvertible, rhs: String) -> NSAttributedString { lhs + NSAttributedString(string: rhs) }
	
	/// Concatenates two strings, respecting right-to-left languages.
	///
	/// When `Locale.preferredLocale` is right to left, the right-hand string is placed first.
	///
	/// - Parameters:
	///   - lhs: The string on the left.
	///   - rhs: The string on the right.
	/// - Returns: The concatenated string.
	/// - Complexity: O(*n* + *m*), where *n* and *m* are the lengths of the two strings.
	@inlinable static func + (lhs: String, rhs: String) -> String {
		if Locale.preferredLocale.isRTL {
			return "\(rhs)\(lhs)"
		} else {
			return "\(lhs)\(rhs)"
		}
	}
}

// MARK: - Extension - String.SubSequence

/// Search helpers available on substrings.
public extension String.SubSequence {
	
	/// The substring copied into a new `String`.
	///
	/// - Complexity: O(*n*), where *n* is the length of the substring.
	var string: String { .init(self) }
	
	/// The substring as a plain `String`. It lets a substring satisfy ``TextConvertible/content``.
	var content: String { string }
	
	/// Returns a new attributed string made of this substring followed by the arguments, in the order given.
	///
	/// - Parameter rhs: The values to append, in order. Only `String` and `NSAttributedString` arguments are appended.
	/// - Returns: A new `NSAttributedString` with the concatenated result.
	func appending(_ rhs: TextConvertible...) -> NSAttributedString { rhs.reduce(NSAttributedString(string: string)) { $0.appending($1) } }
	
	/// Applies the attributes to the substring, returning a new attributed string.
	///
	/// The substring has no existing attributes, so `overriding` has no effect.
	///
	/// - Parameters:
	///   - attributes: The ``TextAttributes`` to be applied.
	///   - overriding: Ignored for a substring.
	/// - Returns: The new attributed string.
	func styled(_ attributes: TextAttributes, overriding: Bool) -> NSAttributedString { string.styled(attributes) }
}

// MARK: - Extension - NSAttributedString

/// Content, styling, and concatenation helpers for attributed strings.
public extension NSAttributedString {
	
// MARK: - Properties
		
	/// The text of the attributed string, without its attributes.
	///
	/// - Complexity: O(1).
	var content: String { string }
	
// MARK: - Exposed Methods

	/// Applies the attributes to the whole text, returning a new attributed string.
	///
	/// With `overriding` set to `true`, the attributes are added over the whole text, replacing existing values for the same keys. With `false`, the receiver is returned unchanged, so no attributes are added.
	///
	/// - Parameters:
	///   - attributes: The ``TextAttributes`` to be applied.
	///   - overriding: Defines whether the attributes are applied over the existing ones.
	/// - Returns: The new attributed string, or the receiver when `overriding` is `false`.
	/// - Complexity: O(*n*), where *n* is the length of the text.
	func styled(_ attributes: TextAttributes, overriding: Bool) -> NSAttributedString {
		guard overriding else { return self }
		let copy = NSMutableAttributedString(attributedString: self)
		copy.addAttributes(attributes, range: NSRange(location: 0, length: copy.length))
		return Self.init(attributedString: copy)
	}
	
	/// Returns a new attributed string made of this text followed by the arguments, in the order given.
	///
	/// Only `String` and `NSAttributedString` arguments are appended. Other conforming types are skipped.
	///
	/// - Parameter rhs: The values to append, in order.
	/// - Returns: A new `NSAttributedString` with the concatenated result.
	/// - Complexity: O(*n* · *k*), where *n* is the total length and *k* is the number of arguments.
	@inlinable func appending(_ rhs: TextConvertible...) -> NSAttributedString {
		let copy = NSMutableAttributedString(attributedString: self)
		
		rhs.forEach { arg in
			if let attr = arg as? NSAttributedString {
				copy.append(attr)
			} else if let string = arg as? String {
				copy.append(NSAttributedString(string: string))
			}
		}
		
		return NSAttributedString(attributedString: copy)
	}
	
	/// Concatenates two attributed strings, respecting right-to-left languages.
	///
	/// When `Locale.preferredLocale` is right to left, the right-hand value is placed first. Attributes of both values are kept.
	///
	/// - Parameters:
	///   - lhs: Left hand argument in standard LTR.
	///   - rhs: Right hand argument in standard LTR.
	/// - Returns: The final concatenated result.
	/// - Complexity: O(*n* + *m*), where *n* and *m* are the lengths of the two values.
	@inlinable static func + (lhs: NSAttributedString, rhs: NSAttributedString) -> NSAttributedString {
		let copy = NSMutableAttributedString(attributedString: lhs)
		
		if Locale.preferredLocale.isRTL {
			copy.insert(rhs, at: 0)
		} else {
			copy.append(rhs)
		}
		
		return NSAttributedString(attributedString: copy)
	}
	
	/// Concatenates an attributed string and a plain string, respecting right-to-left languages.
	///
	/// - Parameters:
	///   - lhs: Left hand argument in standard LTR.
	///   - rhs: Right hand argument in standard LTR. The string is added without attributes.
	/// - Returns: The final concatenated result.
	@inlinable static func + (lhs: NSAttributedString, rhs: String) -> NSAttributedString {
		lhs + NSAttributedString(string: rhs)
	}
	
	/// Concatenates a plain string and an attributed string, respecting right-to-left languages.
	///
	/// - Parameters:
	///   - lhs: Left hand argument in standard LTR. The string is added without attributes.
	///   - rhs: Right hand argument in standard LTR.
	/// - Returns: The final concatenated result.
	@inlinable static func + (lhs: String, rhs: NSAttributedString) -> NSAttributedString {
		NSAttributedString(string: lhs) + rhs
	}
	
	/// Concatenates an attributed string and any text value, respecting right-to-left languages.
	///
	/// Only `String` and `NSAttributedString` values are added. For any other conforming type, the receiver is returned unchanged.
	///
	/// - Parameters:
	///   - lhs: Left hand argument in standard LTR.
	///   - rhs: Right hand argument in standard LTR.
	/// - Returns: The final concatenated result.
	@inlinable static func + (lhs: NSAttributedString, rhs: TextConvertible) -> NSAttributedString {
		if let rhsAttr = rhs as? NSAttributedString {
			return lhs + rhsAttr
		} else if let rhsString = rhs as? String {
			return lhs + rhsString
		}
		
		return lhs
	}
	
	/// Concatenates any text value and an attributed string, respecting right-to-left languages.
	///
	/// Only `String` and `NSAttributedString` values are added. For any other conforming type, the right-hand value is returned unchanged.
	///
	/// - Parameters:
	///   - lhs: Left hand argument in standard LTR.
	///   - rhs: Right hand argument in standard LTR.
	/// - Returns: The final concatenated result.
	@inlinable static func + (lhs: TextConvertible, rhs: NSAttributedString) -> NSAttributedString {
		if let lhsAttr = lhs as? NSAttributedString {
			return lhsAttr + rhs
		} else if let lhsString = lhs as? String {
			return lhsString + rhs
		}
		
		return rhs
	}
}

// MARK: - Type - NumberFormatterCache

/// Caches `NumberFormatter` instances by their formatting options, so repeated `Numeric.toString` calls reuse them.
///
/// The formatter cache holds at most 512 entries, and the digit formatter cache holds one formatter per locale. When a cache is full it is emptied. Both caches are guarded by ``ThreadSafe``.
///
/// - Complexity: O(1) on average for a lookup.
enum NumberFormatterCache {
	
	/// The options that identify a cached `NumberFormatter`.
	struct Key : Hashable {
		let locale: Locale
		let style: NumberFormatter.Style
		let multiplier: NSNumber?
		let minimumFractionDigits: Int
		let maximumFractionDigits: Int
		let currencySymbol: String?
		let roundingMode: NumberFormatter.RoundingMode
		let groupingSize: Int?
	}
	
	private static let limit: Int = 512
	private static let formatters = ThreadSafe<[Key : NumberFormatter]>(wrappedValue: [:])
	private static let digitFormatters = ThreadSafe<[Locale : NumberFormatter]>(wrappedValue: [:])
	
	static func makeFormatter(_ key: Key) -> NumberFormatter {
		let formatter = NumberFormatter()
		formatter.locale = key.locale
		formatter.numberStyle = key.style
		formatter.multiplier = key.multiplier
		formatter.allowsFloats = true
		formatter.currencySymbol = key.currencySymbol
		formatter.roundingMode = key.roundingMode
		
		if let groupingSize = key.groupingSize {
			if #available(iOS 18.0, macOS 15.0, tvOS 18.0, watchOS 11.0, visionOS 2.0, *) {
				formatter.minimumGroupingDigits = 1
			} else {
				formatter.groupingSize = groupingSize
				formatter.secondaryGroupingSize = groupingSize
				formatter.usesGroupingSeparator = true
			}
		}
		
		formatter.minimumFractionDigits = key.minimumFractionDigits
		formatter.maximumFractionDigits = key.maximumFractionDigits
		return formatter
	}
	
	static func formatter(for key: Key) -> NumberFormatter {
		if let formatter = formatters.mutate({ $0[key] }) { return formatter }
		let formatter = makeFormatter(key)
		formatters.mutate {
			if $0.count >= limit { $0.removeAll(keepingCapacity: true) }
			$0[key] = formatter
		}
		return formatter
	}
	
	static func digitFormatter(for locale: Locale) -> NumberFormatter {
		if let formatter = digitFormatters.mutate({ $0[locale] }) { return formatter }
		let formatter = NumberFormatter()
		formatter.locale = locale
		digitFormatters.mutate {
			if $0.count >= limit { $0.removeAll(keepingCapacity: true) }
			$0[locale] = formatter
		}
		return formatter
	}
	
	static func removeAll() {
		formatters.mutate { $0.removeAll() }
		digitFormatters.mutate { $0.removeAll() }
	}
}

// MARK: - Extension - Numeric

/// Formatting helpers for any numeric type.
public extension Numeric {
	
	/// Converts a numeric value to a formatted string, respecting locale and other standards.
	///
	/// The formatter is cached for each combination of options, so repeated calls with the same arguments reuse it. When `trimTrailingZeros` is `true`, `minimumDecimal` is ignored and the minimum fraction digits are `0`.
	///
	/// ```swift
	/// let price = 12.5.toString(decimals: 2, locale: Locale(identifier: "en_US"))
	/// ```
	///
	/// - Parameters:
	///   - decimals: The number of decimal places (or fraction) in the result.
	///   - locale: The locale defines the group and decimal separator.
	///   - style: The style of the formatted string. Default is `.decimal`.
	///   - multiplier: A given multiplier to apply before the final string. Default is 1.
	///   - minimumDecimal: When defined, if sets the minimum fraction digits differently than the decimals.
	///   - currencySymbol: The currency symbol to use. Default is `nil`.
	///   - roundingMode: The rounding mode to use. Default is `.down` (truncating).
	///   - trimTrailingZeros: When `true`, the trailing zeros are removed. Default is `false`.
	///   - groupingSize: Digits per group. `nil` keeps the locale default.
	/// - Returns: The formatted value string.
	/// - Complexity: O(1) with a cached formatter. The `testNumberToString` benchmark measures 672 ns per call on macOS in the 2.1.1 baseline.
	func toString(decimals: Int,
				  locale: Locale,
				  style: NumberFormatter.Style = .decimal,
				  multiplier: NSNumber? = 1,
				  minimumDecimal: Int? = nil,
				  currencySymbol: String? = nil,
				  roundingMode: NumberFormatter.RoundingMode = .down,
				  trimTrailingZeros: Bool = false,
				  groupingSize: Int? = nil) -> String {
		let key = NumberFormatterCache.Key(locale: locale,
										   style: style,
										   multiplier: multiplier,
										   minimumFractionDigits: trimTrailingZeros ? 0 : (minimumDecimal ?? decimals),
										   maximumFractionDigits: decimals,
										   currencySymbol: currencySymbol,
										   roundingMode: roundingMode,
										   groupingSize: groupingSize)
		return NumberFormatterCache.formatter(for: key).string(for: self) ?? ""
	}
}
