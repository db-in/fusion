//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

/// Caches `DateComponentsFormatter` and `DateFormatter` instances so that repeated formatting calls reuse them.
///
/// Each cache holds at most 256 entries. When a cache is full it is emptied, so later calls create new formatters. The caches are guarded by ``ThreadSafe``.
///
/// - Complexity: O(1) on average for a lookup.
enum DateFormatterCache {
	
	private struct ComponentsKey : Hashable {
		let units: UInt
		let style: Int
		let zero: UInt
		let locale: String
	}
	
	private struct FormatKey : Hashable {
		let source: ObjectIdentifier
		let format: String
		let locale: Locale?
		let timeZone: TimeZone?
		let calendar: Calendar?
	}
	
	private final class FormatEntry {
		weak var source: DateFormatter?
		let formatter: DateFormatter
		
		init(source: DateFormatter, formatter: DateFormatter) {
			self.source = source
			self.formatter = formatter
		}
	}
	
	private static let limit: Int = 256
	private static let components = ThreadSafe<[ComponentsKey : DateComponentsFormatter]>(wrappedValue: [:])
	private static let formats = ThreadSafe<[FormatKey : FormatEntry]>(wrappedValue: [:])
	
	/// Returns a cached `DateComponentsFormatter` for the given units, style, and zero behavior, in the current locale.
	///
	/// The key includes `Locale.current.identifier`, so a locale change creates a new formatter.
	static func componentsFormatter(units: NSCalendar.Unit,
									style: DateComponentsFormatter.UnitsStyle,
									zero: DateComponentsFormatter.ZeroFormattingBehavior) -> DateComponentsFormatter {
		let key = ComponentsKey(units: units.rawValue, style: style.rawValue, zero: zero.rawValue, locale: Locale.current.identifier)
		if let formatter = components.mutate({ $0[key] }) { return formatter }
		let formatter = DateComponentsFormatter()
		formatter.allowedUnits = units
		formatter.unitsStyle = style
		formatter.zeroFormattingBehavior = zero
		components.mutate {
			if $0.count >= limit { $0.removeAll(keepingCapacity: true) }
			$0[key] = formatter
		}
		return formatter
	}
	
	/// Returns a cached copy of `source` with `dateFormat` set to `format`.
	///
	/// A cached entry is reused only while its weak reference still points to `source`, so a replaced formatter never returns a stale copy.
	static func formatter(_ source: DateFormatter, format: String) -> DateFormatter {
		let key = FormatKey(source: ObjectIdentifier(source), format: format, locale: source.locale, timeZone: source.timeZone, calendar: source.calendar)
		if let entry = formats.mutate({ $0[key] }), entry.source === source { return entry.formatter }
		let formatter = (source.copy() as? DateFormatter) ?? DateFormatter()
		formatter.dateFormat = format
		formats.mutate {
			if $0.count >= limit { $0.removeAll(keepingCapacity: true) }
			$0[key] = FormatEntry(source: source, formatter: formatter)
		}
		return formatter
	}
}

// MARK: - Extension - Int

/// Converts whole seconds into time units and dates.
public extension Int {
	
	/// Formats the integer as a duration in seconds, such as `"01:30"` for `90` with the default arguments.
	///
	/// The result follows the locale's conventions and uses zero padding. Pass `.hour` in `units` to show hours. The formatter is cached for each combination of arguments.
	///
	/// - Parameters:
	///   - units: The calendar units to consider. The default value is `[.minute, .second]`
	///   - style: The unit style. The default value `.positional`
	///   - zero: The zero formatting. The default value is `.pad`
	/// - Returns: The resulting string, or an empty string if the formatter cannot format the value.
	/// - Complexity: O(1) for a cached formatter. The `testTimeUnits` benchmark measures 23,165 ns per call on macOS in the 2.1.1 baseline, so avoid calling it for every frame.
	func toTimeUnits(_ units: NSCalendar.Unit = [.minute, .second],
					 style: DateComponentsFormatter.UnitsStyle = .positional,
					 zero: DateComponentsFormatter.ZeroFormattingBehavior = .pad) -> String {
		DateFormatterCache.componentsFormatter(units: units, style: style, zero: zero).string(from: TimeInterval(self)) ?? ""
	}
	
	/// Converts a Unix timestamp (seconds since 1970) to a Date object.
	///
	/// For example, `1_700_000_000.toDate()` returns 14 November 2023 at 22:13:20 UTC.
	///
	/// - Returns: A Date object representing the timestamp
	/// - Complexity: O(1).
	func toDate() -> Date { .init(timeIntervalSince1970: TimeInterval(self)) }
}

// MARK: - Extension - DateFormatter

/// Shared, cached formatters for standard date and time styles.
public extension DateFormatter {
	
	/// A shared formatter with the `medium` date style and the `short` time style.
	///
	/// In English the output looks like `"Nov 23, 1937 at 3:30 PM"`. This is the default formatter of `Date.toString(format:formatter:)` and `String.toDate(format:formatter:)`.
	///
	/// - Important: The instance is shared and created once, with the preferred locale at first access. Copy it before changing its properties.
	static let standard: DateFormatter = .init(dateStyle: .medium, timeStyle: .short)
	
	/// A shared formatter with the `medium` date style and no time.
	///
	/// In English the output looks like `"Nov 23, 1937"`. It is created once, with the preferred locale at first access.
	static let date: DateFormatter = .init(dateStyle: .medium, timeStyle: .none)
	
	/// A shared formatter with no date and the `short` time style.
	///
	/// In English the output looks like `"3:30 PM"`. It is created once, with the preferred locale at first access.
	static let time: DateFormatter = .init(dateStyle: .none, timeStyle: .short)
	
	/// Creates a formatter with localized date and time styles for a locale.
	///
	/// The formatter uses the autoupdating calendar. For a right-to-left locale, a time style other than `none` becomes `.long`, and the locale is replaced with `ar_AE`. After the styles are applied, `template` sets a localized format from a template.
	///
	/// - Parameters:
	///   - dateStyle: The output date style. Default is `none`.
	///   - timeStyle: The output time style. Default is `none`.
	///   - template: The output template, aka format. Templates are used as reference.
	///   the standard library merges the styles with the templates wisely regarding each locale.
	///   Default is `nil`.
	///   - timeZone: The timezone to convert the date to. The default value is `current`
	///   - locale: The locale to convert the date to. The default value is `preferredLocale`
	/// - Complexity: O(1) on average. Creating a formatter costs much more than reusing one, so store the result when you can.
	convenience init(dateStyle: DateFormatter.Style = .none,
					 timeStyle: DateFormatter.Style = .none,
					 template: CustomStringConvertible? = nil,
					 timeZone: TimeZone = .current,
					 locale: Locale = .preferredLocale) {
		self.init()
		self.calendar = .autoupdatingCurrent
		self.dateStyle = dateStyle
		self.timeStyle = locale.isRTL && timeStyle != .none ? .long : timeStyle
		self.timeZone = timeZone
		self.locale = locale.isRTL ? Locale(identifier: "ar_AE") : locale
		
		if let string = template {
			setLocalizedDateFormatFromTemplate("\(string)")
		}
	}
	
	/// Creates a formatter that uses a fixed `dateFormat` string in the given locale.
	///
	/// Unlike the style-based initializer, the format is not localized by the system. Use a `template` in the style-based initializer when the output should follow each locale's conventions.
	///
	/// - Parameters:
	///   - format: The given fixed format.
	///   - locale: The locale to convert the date to. The default value is `preferredLocale`
	convenience init(format: String, locale: Locale = .preferredLocale) {
		self.init()
		self.locale = locale
		self.dateFormat = format
	}
}

// MARK: - Extension - Date

/// Formats dates as strings using the cached formatters.
public extension Date {
	
	/// Formats the date as a string, using either a fixed format or the styles of a formatter.
	///
	/// When `format` is `nil`, `formatter` formats the date with its own styles. When `format` is given, a copy of `formatter` with that `dateFormat` is used, and it is cached for later calls.
	///
	/// - Parameters:
	///   - format: The given fixed format.
	///   - formatter: A given formatter object. Default is `standard`.
	/// - Returns: A new String object with the final format.
	/// - Complexity: O(1) with a cached formatter. The `testDateToStringWithFormat` benchmark measures 1,213 ns per call on macOS in the 2.1.1 baseline.
	func toString(format: CustomStringConvertible? = nil, formatter: DateFormatter = .standard) -> String {
		guard let newFormat = format else { return formatter.string(from: self) }
		return DateFormatterCache.formatter(formatter, format: "\(newFormat)").string(from: self)
	}
}

// MARK: - Extension - String

/// Parses strings into dates using a format.
public extension String {
	
	/// Parses the string into a date, using either a fixed format or the styles of a formatter.
	///
	/// The rules match `Date.toString(format:formatter:)`. With `format`, a cached copy of `formatter` is used.
	///
	/// - Parameters:
	///   - format: The fixed format, such as `"yyyy-MM-dd"`. If `nil`, the formatter's styles are used.
	///   - formatter: A given formatter object. Default is `standard`.
	/// - Returns: A date object if the string corresponds to valid date or nil otherwise.
	/// - Complexity: O(*m*), where *m* is the length of the string, plus a cached formatter lookup.
	func toDate(format: CustomStringConvertible? = nil, formatter: DateFormatter = .standard) -> Date? {
		guard let newFormat = format else { return formatter.date(from: self) }
		return DateFormatterCache.formatter(formatter, format: "\(newFormat)").date(from: self)
	}
}
