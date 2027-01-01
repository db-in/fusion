//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

fileprivate extension CGFloat {
	
	var normalized: Int { lroundf(Float(self * 255)) }
}

/// An 8-bit color snapshot with each channel stored as an integer from `0` to `255`.
///
/// `RGB` is the integer view of a `UIColor` after it has been resolved against a user interface style.
/// Choose it when you need exact channel values, such as a hex string or a renderer that only accepts integers.
/// Keep working with `UIColor` when the color must stay dynamic, keep its alpha, or follow light and dark mode.
///
/// ```text
/// UIColor --resolved(with:)--> CIColor --(x 255, rounded)--> RGB
/// ```
///
/// ## Usage
///
/// ```swift
/// let accent = UIColor(hex: "#1E88E5")
/// let channels = accent.rgb
/// let red = channels.r
/// let green = channels.g
/// let blue = channels.b
/// ```
///
/// ## Behind the scenes
///
/// 1. `UIColor.rgb` resolves the color against the current style and reads its `CIColor` components.
/// 2. Each component is multiplied by 255 and rounded to the nearest integer with `lroundf`.
/// 3. The three values are stored as plain `Int` fields.
///
/// ## Thread safety
///
/// `RGB` is an immutable value type and can be shared across threads. Creating one through `UIColor.rgb`
/// reads the current interface style, so create it on the main thread.
///
/// - Complexity: O(1).
/// - Important: The initializer is internal. Obtain an `RGB` through `UIColor.rgb`.
/// - SeeAlso: `UIColor.rgb`, `UIColor.hexString`.
public struct RGB {
	
	/// The red channel, from `0` to `255`.
	public let r: Int
	
	/// The green channel, from `0` to `255`.
	public let g: Int
	
	/// The blue channel, from `0` to `255`.
	public let b: Int
	
	fileprivate init(ciColor: CIColor) {
		r = ciColor.red.normalized
		g = ciColor.green.normalized
		b = ciColor.blue.normalized
	}
}

// MARK: - Extension -

public extension UIColor {
	
// MARK: - Properties
	
	/// The color as integer RGB channels, resolved against the current interface style.
	///
	/// - Complexity: O(1).
	/// - Important: The default style is read from `UIView.interfaceStyle`, so call this on the main thread.
	var rgb: RGB { RGB(ciColor: CIColor(color: resolved())) }
	
	/// The color as an uppercase `#RRGGBB` string. The alpha is ignored.
	///
	/// The channels come from `UIColor.rgb`, so the output follows the current interface style.
	///
	/// ```swift
	/// let hex = UIColor.systemBlue.hexString
	/// ```
	///
	/// - Complexity: O(1).
	var hexString: String {
		let values = RGB(ciColor: CIColor(color: resolved()))
		return String(format: "#%02lX%02lX%02lX", values.r, values.g, values.b)
	}
	
	/// The alpha component of the color, resolved against the current interface style.
	///
	/// - Complexity: O(1).
	var alpha: CGFloat {
		return CIColor(color: resolved()).alpha
	}
	
	/// The color resolved to the opposite interface style of the current one.
	///
	/// The current style is read from `UIView.interfaceStyle`, which follows the key window. When it is `dark`, the light variant is returned.
	/// In every other case, including an unspecified style, the dark variant is returned.
	///
	/// ```swift
	/// let preview = UIColor.label.oppositeStyleMode
	/// ```
	///
	/// - Complexity: O(1).
	/// - Important: Reads the key window, so call it on the main thread.
	var oppositeStyleMode: UIColor {
		resolved(with: UIView.interfaceStyle == .dark ? .light : .dark)
	}
	
// MARK: - Initializers
	
	/// Creates an opaque color from a hexadecimal string.
	///
	/// Both the six-digit `RRGGBB` form and the three-digit shorthand are accepted, with an optional `#` or `0x` prefix.
	/// Shorthand digits are doubled, so `"f80"` becomes `"ff8800"`. Whitespace is not trimmed. Input that does not parse as hexadecimal yields black.
	///
	/// ```swift
	/// let coral = UIColor(hex: "#FF7F50")
	/// let short = UIColor(hex: "f80")
	/// ```
	///
	/// - Parameter hex: The hexadecimal string.
	/// - Complexity: O(n), where n is the number of characters in `hex`.
	/// - Important: The alpha is always `1.0`. Only the last six digits are read, so longer values do not carry an alpha channel.
	convenience init(hex: String) {
		var normalized = hex.replacingOccurrences(of: "0x", with: "").replacingOccurrences(of: "#", with: "")
		
		if normalized.count < 6 {
			normalized = normalized.reduce("", { "\($0)\($1)\($1)" })
		}
		
		let hexValue = UInt32(normalized, radix: 16) ?? 0
		let red = CGFloat((hexValue & 0xFF0000) >> 16) / 255.0
		let green = CGFloat((hexValue & 0x00FF00) >> 8) / 255.0
		let blue = CGFloat(hexValue & 0x0000FF) / 255.0
		
		self.init(red: red, green: green, blue: blue, alpha: 1.0)
	}
	
// MARK: - Protected Methods
	
	private static func inAnyBundle(_ named: String, trait: UITraitCollection?) -> UIColor? {
		Bundle.allAvailable.firstMap { .init(named: named, in: $0, compatibleWith: trait) } ?? .init(named: named)
	}
	
	private static func color(named: String, bundle: Bundle?, trait: UITraitCollection?) -> UIColor? {
		bundle.flatMap { UIColor(named: named, in: $0, compatibleWith: trait) } ?? inAnyBundle(named, trait: trait)
	}

// MARK: - Exposed Methods
	
	/// Resolves the color against a user interface style.
	///
	/// On iOS 13 and later, this asks UIKit for the variant of a dynamic color that matches the style.
	/// On earlier systems, the receiver is returned unchanged.
	///
	/// ```swift
	/// let darkVariant = UIColor.systemBackground.resolved(with: .dark)
	/// ```
	///
	/// - Parameter style: The `UIUserInterfaceStyle` to resolve against. Pass `nil` to return the receiver unchanged.
	///   The default is `UIView.interfaceStyle`.
	/// - Returns: A new `UIColor`.
	/// - Important: The default value reads the key window, so call it on the main thread.
	func resolved(with style: UIUserInterfaceStyle? = UIView.interfaceStyle) -> UIColor {
		if #available(iOS 13.0, *) {
			guard let validStyle = style else { return self }
			return resolvedColor(with: UITraitCollection(userInterfaceStyle: validStyle))
		} else {
			return self
		}
	}
	
	/// Returns the `CGColor` of the color resolved against a style.
	///
	/// - Parameter style: The style to resolve against. Pass `nil` to use the receiver's `cgColor` unchanged.
	///   The default is `UIView.interfaceStyle`.
	/// - Returns: The resulting `CGColor`.
	/// - Complexity: O(1).
	/// - Important: The default value reads the key window, so call it on the main thread.
	func cgResolved(with style: UIUserInterfaceStyle? = UIView.interfaceStyle) -> CGColor {
		guard let validStyle = style else { return cgColor }
		return resolved(with: validStyle).cgColor
	}
	
	/// Blends this color toward another color in RGB space.
	///
	/// Each channel is interpolated as `from + (to - from) * percentage`, and the alpha is interpolated the same way.
	/// Values of `percentage` outside `0...1` extrapolate instead of clamping.
	///
	/// ```swift
	/// let midpoint = UIColor.red.interpolated(toColor: .blue, percentage: 0.5)
	/// ```
	///
	/// - Parameters:
	///   - toColor: The color to transition to.
	///   - percentage: The percentage in the range of `0...1`.
	/// - Returns: The resulting interpolation.
	/// Performance: `testColorInterpolation` measured about 5.6 µs per call on iPhone 17 (iOS baseline). Each `rgb` and `alpha` read resolves the color again, and this method performs five of those reads.
	/// For per-frame animation, resolve both colors once and blend the cached values yourself.
	///
	/// - Complexity: O(1).
	/// - Important: Channels are read as 8-bit integers (see ``RGB``), so the result is quantized to steps of `1/255`.
	func interpolated(toColor: UIColor, percentage: CGFloat) -> UIColor {
		let fromRGB = rgb
		let toRGB = toColor.rgb
		
		return .init(
			red: (CGFloat(fromRGB.r) + CGFloat(toRGB.r - fromRGB.r) * percentage) / 255,
			green: (CGFloat(fromRGB.g) + CGFloat(toRGB.g - fromRGB.g) * percentage) / 255,
			blue: (CGFloat(fromRGB.b) + CGFloat(toRGB.b - fromRGB.b) * percentage) / 255,
			alpha: alpha + (toColor.alpha - alpha) * percentage
		)
	}
	
	/// Returns a darker version of the color by subtracting a fixed amount from each RGB channel.
	///
	/// A factor of `0` leaves the color unchanged. Channels stop at zero, so a factor of `1` or more produces black with the original alpha.
	/// If the color cannot be read as RGB, the receiver is returned.
	///
	/// ```swift
	/// let shadow = UIColor.systemTeal.darker(by: 0.2)
	/// ```
	///
	/// - Parameter factor: The amount, on the `0...1` channel scale, to subtract from each channel.
	/// - Returns: A darker version of the original color.
	/// Performance: `testColorDarker` measured about 273 ns per call on iPhone 17 (iOS baseline). The method reads the stored channels without resolving the color, so it does not touch the key window.
	///
	/// - Complexity: O(1).
	func darker(by factor: CGFloat) -> UIColor {
		var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
		guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return self }
		
		let newRed = max(red - factor, 0)
		let newGreen = max(green - factor, 0)
		let newBlue = max(blue - factor, 0)
		
		return UIColor(red: newRed, green: newGreen, blue: newBlue, alpha: alpha)
	}
	
	/// Adjusts the color by shifting its hue, saturation, and brightness.
	///
	/// Positive values increase a component and negative values decrease it. A value of `0.0` keeps that component unchanged.
	/// Saturation and brightness are clamped to `0...1`. The hue is wrapped with `truncatingRemainder(dividingBy: 1)`, so a sum that falls below zero stays negative.
	/// The alpha is preserved. If the color cannot be read in HSB, the receiver is returned.
	///
	/// ```swift
	/// let muted = UIColor.systemOrange.adjust(saturation: -0.2, brightness: 0.1)
	/// ```
	///
	/// - Parameters:
	///   - hue: The change in hue. Default is `0.0`, which means no change.
	///   - saturation: The change in saturation. Default is `0.0`.
	///   - brightness: The change in brightness. Default is `0.0`.
	/// - Returns: An adjusted version of the original color.
	/// - Complexity: O(1).
	func adjust(hue: CGFloat = 0.0, saturation: CGFloat = 0.0, brightness: CGFloat = 0.0) -> UIColor {
		var currentHue: CGFloat = 0, currentSaturation: CGFloat = 0, currentBrightness: CGFloat = 0, alpha: CGFloat = 0
		guard getHue(&currentHue, saturation: &currentSaturation, brightness: &currentBrightness, alpha: &alpha) else { return self }

		let newHue = (currentHue + hue).truncatingRemainder(dividingBy: 1)
		let newSaturation = min(max(currentSaturation + saturation, 0), 1)
		let newBrightness = min(max(currentBrightness + brightness, 0), 1)

		return UIColor(hue: newHue, saturation: newSaturation, brightness: newBrightness, alpha: alpha)
	}
	
	/// Retrieves a `UIColor` by name from the asset catalogs, with an optional in-memory cache.
	///
	/// The lookup tries `bundleHint` when given, then `Bundle.hints`, which holds the main bundle by default, and every other bundle in `Bundle.allAvailable`.
	/// If no color matches, the result is `.black`.
	///
	/// When `allowCache` is `true`, the first color found is stored under the key `UIColor-<name>` and returned on later calls, until `Bundle.hints` changes or `Bundle.flushCachedLanguages()` is called.
	/// The key does not include `bundleHint` or `trait`, so a later call with a different trait returns the color that the first call cached.
	///
	/// ```swift
	/// let surface = UIColor.anyColor(named: "Surface")
	/// ```
	///
	/// - Parameters:
	///   - named: The name of the color resource to load.
	///   - allowCache: A Boolean value indicating whether to cache the color once found. Defaults to `true`.
	///   - bundleHint: A bundle to search before `Bundle.hints`. Defaults to `nil`.
	///   - trait: The `UITraitCollection` used to pick the color variant. Defaults to `.current`.
	/// - Returns: The `UIColor` for the name, or `.black` when it is not found.
	/// - Complexity: O(1) on a cache hit. On a miss, the cost grows with the number of bundles searched.
	/// - Important: The cache is guarded by `InMemoryCache`, but the read and the write are separate locked calls. Two threads that miss at the same time can both load the color, and the last write wins.
	///   The default `trait` reads `UITraitCollection.current`, so pass an explicit trait when calling from a background thread.
	static func anyColor(named: String, allowCache: Bool = true, bundleHint: Bundle? = nil, trait: UITraitCollection? = .current) -> UIColor {
		guard allowCache else { return color(named: named, bundle: bundleHint, trait: trait) ?? .black }
		return InMemoryCache.getOrSet(key: "\(Self.self)-\(named)", reference: Bundle.resourceReference, newValue: color(named: named, bundle: bundleHint, trait: trait)) ?? .black
	}
	
	/// Creates a color with random red, green, and blue components.
	///
	/// ```swift
	/// let tint = UIColor.random(alpha: 0.5)
	/// ```
	///
	/// - Parameter alpha: The alpha, between `0.0` and `1.0`. Default is `1.0`.
	/// - Returns: A randomly generated `UIColor`.
	/// - Complexity: O(1).
	static func random(alpha: CGFloat = 1.0) -> UIColor {
		.init(red: .random(in: 0...1), green: .random(in: 0...1), blue: .random(in: 0...1), alpha: alpha)
	}
	
	/// Creates a pattern color that paints a gradient into an image of the given size.
	///
	/// The gradient is rendered once into a snapshot, which becomes the pattern. Patterns repeat, so the gradient repeats every `size`.
	/// Use a size that matches the area the gradient covers, or the gradient will tile.
	///
	/// ```swift
	/// view.backgroundColor = .gradient([.systemBlue, .systemIndigo], size: .init(width: 1, height: 200))
	/// ```
	///
	/// - Parameters:
	///   - colors: The gradient of colors to be used.
	///   - size: The pattern size. The default is `(width: 10, height: 10)`.
	///   - start: The percentual starting point, from `0` to `1`. The default is `(x: 0, y: 0)`.
	///   - end: The percentual ending point, from `0` to `1`. The default is `(x: 0, y: 1)`.
	///   - type: The type of gradient. The default is `axial`.
	/// - Returns: The resulting gradient color.
	/// - Complexity: O(w × h) for the rendered snapshot, where `w` and `h` are the pattern size.
	/// - Important: The snapshot is rendered with UIKit, so call this on the main thread.
	static func gradient(_ colors: [UIColor],
						 size: CGSize = .init(width: 10, height: 10),
						 start: CGPoint = .init(x: 0, y: 0),
						 end: CGPoint = .init(x: 0, y: 1),
						 type: CAGradientLayerType = .axial) -> UIColor {
		.init(patternImage: UIView(frame: .init(size: size)).make(gradient: colors, start: start, end: end, type: type).snapshot)
	}
}

/// Helpers that convert between `CGColor` and `UIColor`, and expose common color constants.
public extension CGColor {
	
	/// The `UIColor` that wraps this `CGColor`.
	///
	/// - Complexity: O(1).
	var uiColor: UIColor { .init(cgColor: self) }
	
	/// The `CGColor` of `UIColor.clear`.
	static var clear: CGColor { UIColor.clear.cgColor }
	
	/// The `CGColor` of `UIColor.white`.
	static var white: CGColor { UIColor.white.cgColor }
	
	/// The `CGColor` of `UIColor.black`.
	static var black: CGColor { UIColor.black.cgColor }
}
#endif

#if canImport(SwiftUI)
import SwiftUI

/// Helpers that build SwiftUI colors from hexadecimal strings and named color resources.
public extension Color {
	
// MARK: - Protected Methods
	
	private var nilIfClear: Self? {
		let color: CGColor
		
		if #available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *) {
			color = resolve(in: .init()).cgColor
		} else {
			color = cgColor ?? {
				#if canImport(AppKit)
				return NSColor(self).cgColor
				#else
				return .init(gray: 0, alpha: 0)
				#endif
			}()
		}
		
		return color.alpha == 0 ? nil : self
	}
	
	private static let hexLimit: Int = 512
	
	private static let hexCache = ThreadSafe<[String : Color]>(wrappedValue: [:])
	
	/// Creates a SwiftUI color from a hexadecimal string.
	///
	/// Accepts `RRGGBB` or `RRGGBBAA`, with an optional `#` or `0x` prefix. Surrounding whitespace is trimmed.
	/// Any other length produces opaque black, and so does input that does not start with hexadecimal digits.
	/// Parsed colors are kept in a cache, so a repeated string skips parsing while it stays cached.
	///
	/// ```swift
	/// let brand = Color(hex: "#1E88E5")
	/// let translucent = Color(hex: "1E88E580")
	/// ```
	///
	/// - Parameter hex: The hexadecimal string. `nil` is treated as an empty string, which produces black.
	/// Performance: `testColorHex` measured about 640 ns per call on iPhone 17 (iOS baseline). That benchmark formats its input on every call and cycles through 16 distinct strings, so it mostly measures cache hits. The cache is guarded by `ThreadSafe`, which the README table lists at 6–7 ns per read or mutate.
	///
	/// - Complexity: O(1) on a cache hit, plus the cost of hashing the string. On a miss the string is parsed once, in O(n) time, where n is its length.
	/// - Important: The cache holds up to 512 entries. When it is full, it is cleared completely.
	init(hex: String?) {
		let cacheKey = hex ?? ""
		if let cached = Self.hexCache.mutate({ $0[cacheKey] }) {
			self = cached
			return
		}
		self = Self.parsed(hex: hex)
		let color = self
		Self.hexCache.mutate {
			if $0.count >= Self.hexLimit { $0.removeAll(keepingCapacity: true) }
			$0[cacheKey] = color
		}
	}
	
	private static func parsed(hex: String?) -> Color {
		let hexSanitized = hex?
			.trimmingCharacters(in: .whitespacesAndNewlines)
			.replacingOccurrences(of: "0x", with: "")
			.replacingOccurrences(of: "#", with: "") ?? ""
		
		var rgb: UInt64 = 0
		guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else { return .black }
		
		let length = hexSanitized.count
		let r, g, b, a: Double
		
		switch length {
		case 6:
			r = Double((rgb & 0xFF0000) >> 16) / 255.0
			g = Double((rgb & 0x00FF00) >> 8) / 255.0
			b = Double(rgb & 0x0000FF) / 255.0
			a = 1.0
		case 8:
			r = Double((rgb & 0xFF000000) >> 24) / 255.0
			g = Double((rgb & 0x00FF0000) >> 16) / 255.0
			b = Double((rgb & 0x0000FF00) >> 8) / 255.0
			a = Double(rgb & 0x000000FF) / 255.0
		default:
			r = 0
			g = 0
			b = 0
			a = 1
		}
		
		return Color(red: r, green: g, blue: b, opacity: a)
	}
	
	private static func inAnyBundle(_ named: String) -> Color? {
		Bundle.allAvailable.firstMap { .init(named, bundle: $0).nilIfClear } ?? .init(named)
	}
	
	private static func color(named: String, bundle: Bundle?) -> Color? {
		bundle.flatMap { Color(named, bundle: $0).nilIfClear } ?? inAnyBundle(named)
	}

// MARK: - Exposed Methods
	
	/// Retrieves a SwiftUI `Color` by name from the asset catalogs, with an optional in-memory cache.
	///
	/// On UIKit platforms, this forwards to `UIColor.anyColor(named:allowCache:bundleHint:trait:)` and wraps the result.
	/// Elsewhere, it searches `bundleHint` when given and then every bundle in `Bundle.allAvailable`, treating a color with zero alpha as missing.
	/// A name that cannot be found returns `.black`.
	///
	/// ```swift
	/// let surface = Color.anyColor(named: "Surface")
	/// ```
	///
	/// - Parameters:
	///   - named: The name of the color resource to load.
	///   - allowCache: A Boolean value indicating whether to cache the color once found. Defaults to `true`.
	///   - bundleHint: A bundle to search before `Bundle.hints`. Defaults to `nil`.
	/// - Returns: The `Color` for the name, or `.black` when it is not found.
	/// - Complexity: O(1) on a cache hit. On a miss, the cost grows with the number of bundles searched.
	/// - Important: The cache is guarded by `InMemoryCache`, and a miss can be loaded twice when two threads race. The cache key is `UIColor-<name>` on UIKit platforms and `Color-<name>` elsewhere.
	static func anyColor(named: String, allowCache: Bool = true, bundleHint: Bundle? = nil) -> Color {
#if canImport(UIKit) && !os(watchOS)
		return Color(uiColor: .anyColor(named: named, allowCache: allowCache, bundleHint: bundleHint))
#else
		guard allowCache else { return color(named: named, bundle: bundleHint) ?? .black }
		return InMemoryCache.getOrSet(key: "\(Self.self)-\(named)", reference: Bundle.resourceReference, newValue: color(named: named, bundle: bundleHint)) ?? .black
#endif
	}
}
#endif
