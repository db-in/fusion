//
//  Created by Diney Bomfim.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

// MARK: - Type - OdometerGlyph

/// One character of an odometer number, identified by its position from the trailing end.
///
/// The identifier counts from the end of the string, so the trailing character has an `id` of `0`. The stagger delay of a glyph is its `id` times the stagger step. Characters that are not digits are drawn as plain text and do not roll.
///
/// ```text
///  character:  1   ,   2   5   0
///  id:         4   3   2   1   0
/// ```
///
/// - Complexity: O(*n*) to split a string, where *n* is the number of characters.
struct OdometerGlyph: Identifiable, Equatable {
	
	/// The position of the character, counted from the trailing end. It is the identity of the glyph and the stagger step.
	let id: Int
	
	/// The character that this glyph draws.
	let character: Character
	
	/// The digit value of the character, or `nil` when the character is not a digit.
	var digit: Int? { character.wholeNumberValue }
	
	/// Splits a string into one glyph per character.
	///
	/// - Parameter string: The number to split.
	/// - Returns: The glyphs, in the order of the characters, each with its position counted from the end.
	/// - Complexity: O(*n*), where *n* is the number of characters in `string`.
	static func glyphs(for string: String) -> [OdometerGlyph] {
		let count = string.count
		var result: [OdometerGlyph] = []
		result.reserveCapacity(count)
		var index = 0
		for character in string {
			result.append(.init(id: count - 1 - index, character: character))
			index += 1
		}
		return result
	}
}

// MARK: - Type - TextAnimationSegments

/// The parsed form of a text that holds a number: the text before the number, the number, and the text after it.
///
/// `TextAnimationSegments` finds the first match of `[0-9][0-9.,]*` and splits the attributed string around it. The number keeps the attributes of its first run, so a new number can be drawn with the same font and color. Parse the source once per change, then build each frame with ``composed(number:)``.
///
/// ```text
///  "Score 1,250.50 pts"
///   ├─ prefix   "Score "
///   ├─ number   "1,250.50"   regex [0-9][0-9.,]*
///   │           decimals 2, value 1250.5, digitCount 6, glyphs 8
///   └─ suffix   " pts"
/// ```
///
/// ## Usage
///
/// ```swift
/// import Foundation
///
/// let text = NSAttributedString(string: "Total 1,250.50 USD")
/// let segments = TextAnimationSegments(text, locale: Locale(identifier: "en_US"))
/// let frame = segments.composed(number: segments.formatted(value: 1_300))
/// ```
///
/// ## Behind the scenes
///
/// 1. ``firstNumberRange(in:)`` runs a static `NSRegularExpression` for `[0-9][0-9.,]*`. The expression is compiled once.
/// 2. The match range is converted to a range of the `AttributedString`, and the prefix and suffix are copied out of the text.
/// 3. The attributes of the first run of the number are kept as `numberAttributes`.
/// 4. `decimals` counts the characters after the locale's decimal separator. `value` parses the number with `decimalComponents(locale:)`.
/// 5. `glyphs` holds one ``OdometerGlyph`` per character, and `digitCount` counts the digits.
///
/// ## Thread safety
///
/// The struct is immutable after its initializer returns, and the parsing is pure. It is a value type, so you can copy it to any thread.
///
/// ## Performance
///
/// No baseline benchmark measures these segments, so this section quotes no measured numbers. The regular expression is compiled once, in a static constant. Initialization scans the string and converts it to an `AttributedString`, and each call to ``composed(number:)`` copies the prefix and suffix. The frame budget in PERFORMANCE.md is 5 µs per frame, and the per-change budget is 50 µs.
///
/// - Complexity: O(*n*) to initialize, where *n* is the length of the source string. ``composed(number:)`` is O(*p* + *s* + *m*), where *p* and *s* are the lengths of the prefix and suffix, and *m* is the length of the new number.
/// - Important: Only the first number in the text is parsed.
/// - Important: A minus sign before the number is not part of it, so `-5` gives the number `5`.
/// - Important: The pattern matches only the ASCII digits `0` to `9`.
/// - Important: Parsing and formatting follow `locale`, so the same text can give a different ``value`` and ``decimals`` in another locale.
/// - Important: When the text has no number, ``hasNumber`` is `false`, ``number`` is empty, and ``composed(number:)`` returns the full text.
/// - SeeAlso: ``TextUpdateModifier``, ``TextAnimationStyle``.
struct TextAnimationSegments {
	
	private static let numberRegex: NSRegularExpression? = try? NSRegularExpression(pattern: "[0-9][0-9.,]*", options: [])
	
	/// The full source string the segments were parsed from.
	let string: String
	
	/// The range of the number inside ``string``. Its location is `NSNotFound` when the text has no number.
	let numberRange: NSRange
	
	/// The matched number as written, separators included. It is empty when the text has no number.
	let number: String
	
	/// The count of characters after the locale's decimal separator. It is `0` when the number has no fraction.
	let decimals: Int
	
	/// The number parsed as a `Double`, using the locale. It is `0` when the text has no number.
	let value: Double
	/// The locale used for parsing and formatting.
	let locale: Locale
	
	/// The whole source text as an `AttributedString`.
	let full: AttributedString
	
	/// The text before the number.
	let prefix: AttributedString
	
	/// The text after the number.
	let suffix: AttributedString
	
	/// The attributes of the first run of the number. New digits are drawn with them.
	let numberAttributes: AttributeContainer
	
	/// One glyph per character of ``number``. The odometer style uses them to place each digit.
	let glyphs: [OdometerGlyph]
	
	/// The number of digits in ``number``. Separators are not counted.
	let digitCount: Int
	
	/// Whether the text contains a number.
	var hasNumber: Bool { numberRange.location != NSNotFound }
	
	/// Parses an attributed string and splits it around its first number.
	///
	/// - Parameters:
	///   - attributed: The text to parse. Its attributes are kept on every part.
	///   - locale: The locale used to read the decimal separator and parse the value.
	/// - Complexity: O(*n*), where *n* is the length of `attributed`.
	init(_ attributed: NSAttributedString = .init(), locale: Locale = .preferredLocale) {
		let string = attributed.string
		self.string = string
		self.locale = locale
		full = AttributedString(attributed)
		
		guard let range = Self.firstNumberRange(in: string), let bounds = Range<AttributedString.Index>(range, in: full) else {
			numberRange = .init(location: NSNotFound, length: 0)
			number = ""
			decimals = 0
			value = 0
			prefix = full
			suffix = .init()
			numberAttributes = .init()
			glyphs = []
			digitCount = 0
			return
		}
		
		let number = (string as NSString).substring(with: range)
		let attributes = full[bounds].runs.first?.attributes ?? .init()
		numberRange = range
		self.number = number
		decimals = Self.fractionDigits(in: number, locale: locale)
		value = Self.parse(number, locale: locale)
		prefix = AttributedString(full[..<bounds.lowerBound])
		suffix = AttributedString(full[bounds.upperBound...])
		numberAttributes = attributes
		glyphs = OdometerGlyph.glyphs(for: number)
		digitCount = number.reduce(0) { $1.isWholeNumber ? $0 + 1 : $0 }
	}
	
	/// Finds the range of the first number in a string.
	///
	/// - Parameter string: The text to search.
	/// - Returns: The `NSRange` of the first match, or `nil` when there is no match.
	/// - Complexity: O(*n*), where *n* is the length of `string`.
	static func firstNumberRange(in string: String) -> NSRange? {
		let range = NSRange(location: 0, length: (string as NSString).length)
		return numberRegex?.firstMatch(in: string, options: [], range: range)?.range
	}
	
	/// Reads a localized number string as a `Double`. Grouping separators are ignored.
	///
	/// - Parameters:
	///   - string: The number as written.
	///   - locale: The locale that defines the decimal separator.
	/// - Returns: The parsed value, or `0` when it cannot be read.
	private static func parse(_ string: String, locale: Locale) -> Double {
		let parts = string.decimalComponents(locale: locale)
		if parts.fraction.isEmpty { return Double(parts.integer) ?? 0 }
		return Double("\(parts.integer).\(parts.fraction)") ?? 0
	}
	
	/// Counts the characters after the decimal separator of a number.
	///
	/// - Parameters:
	///   - string: The number as written.
	///   - locale: The locale that defines the decimal separator.
	/// - Returns: The number of fraction characters, or `0` when there is no separator.
	private static func fractionDigits(in string: String, locale: Locale) -> Int {
		let decimal = locale.decimalSeparator ?? "."
		if let range = string.range(of: decimal) { return string[range.upperBound...].count }
		return 0
	}
	
	/// Builds the text with a new number in place of the old one.
	///
	/// The prefix and the suffix are kept, and the new number takes ``numberAttributes``. When the text has no number, the full text is returned.
	///
	/// - Parameter replacement: The number to draw, as already formatted text.
	/// - Returns: The prefix, the replacement, and the suffix, as one `AttributedString`.
	/// - Complexity: O(*p* + *s* + *m*), where *p* and *s* are the lengths of the prefix and suffix, and *m* is the length of `replacement`.
	func composed(number replacement: String) -> AttributedString {
		guard hasNumber else { return full }
		var result = prefix
		result.append(AttributedString(replacement, attributes: numberAttributes))
		result.append(suffix)
		return result
	}
	
	/// Formats a value with the same number of decimals and the same locale as the source number.
	///
	/// The fraction is truncated, not rounded, and it keeps the source's decimal count. In an English locale, a source of `1,250.50` formats `1_300` as `1,300.00`.
	///
	/// - Parameter value: The value to format.
	/// - Returns: The formatted number.
	/// - Complexity: One cache lookup for the `NumberFormatter`, plus the cost of formatting the value.
	func formatted(value: Double) -> String {
		value.toString(decimals: decimals, locale: locale)
	}
	
	/// Formats a value and builds the text with it in place of the number.
	///
	/// - Parameter value: The value to draw.
	/// - Returns: The prefix, the formatted value, and the suffix, as one `AttributedString`.
	/// - Complexity: The cost of ``formatted(value:)``, plus O(*p* + *s*) for the prefix and suffix.
	func composed(value: Double) -> AttributedString {
		composed(number: formatted(value: value))
	}
}
#endif
