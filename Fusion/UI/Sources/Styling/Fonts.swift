//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

// MARK: - Extension - UIFont.TextStyle

/// Resolves a Dynamic Type style to a scaled UIKit font.
public extension UIFont.TextStyle {
	
	/// The UIKit font for this text style, scaled for Dynamic Type.
	///
	/// If `UIFont.customFont` has a loader for this style, its font is used. Otherwise the system's preferred font for the style is used.
	/// Either way, the font passes through `UIFontMetrics`, so it grows and shrinks with the user's content size setting.
	///
	/// ```swift
	/// let titleLabel = UILabel()
	/// titleLabel.font = UIFont.TextStyle.title2.font
	/// ```
	///
	/// - Complexity: O(1).
	/// - Important: Read this on the main thread, as the rest of the UIKit styling API expects.
	/// - SeeAlso: `UIFont.customFont`, ``FontLoader``.
	var font: UIFont {
		let loader = UIFont.customFont[self]?.font
		let finalFont = loader ?? UIFont.preferredFont(forTextStyle: self)
		let metrics = UIFontMetrics(forTextStyle: self)
		let scaledFont = metrics.scaledFont(for: finalFont)
		
		return scaledFont
	}
}

private extension UIFontDescriptor {

	var monospacedDigit: UIFontDescriptor {
		let settings = [[UIFontDescriptor.FeatureKey.type : kNumberSpacingType,
						 UIFontDescriptor.FeatureKey.selector : kMonospacedNumbersSelector]]
		let attributes = [UIFontDescriptor.AttributeName.featureSettings: settings]
		return addingAttributes(attributes)
	}
}

// MARK: - Extension - UIFont

/// Adds monospaced digits, bold and italic variants, text style lookups, and shared fonts for each Dynamic Type style.
public extension UIFont {
	
// MARK: - Properties
	
	private static let monospacedDigitLimit: Int = 256
	
	private static let monospacedDigitCache = ThreadSafe<[UIFontDescriptor : UIFont]>(wrappedValue: [:])
	
	/// A version of this font with monospaced digits, so counters do not shift width as their values change.
	///
	/// The result is cached per font descriptor. When the cache reaches 256 entries, it is cleared completely.
	///
	/// ```swift
	/// let counter = UIFont.systemFont(ofSize: 17).monospacedDigit
	/// ```
	///
	/// - Complexity: O(1) on a cache hit. On a miss, it builds one new descriptor and one font.
	/// - Important: The cache is guarded by `ThreadSafe`, so the lookup is safe from any thread. Create UIKit fonts on the main thread when you can.
	var monospacedDigit: UIFont {
		let key = fontDescriptor
		if let cached = Self.monospacedDigitCache.mutate({ $0[key] }) { return cached }
		let font = UIFont(descriptor: fontDescriptor.monospacedDigit, size: 0)
		Self.monospacedDigitCache.mutate {
			if $0.count >= Self.monospacedDigitLimit { $0.removeAll(keepingCapacity: true) }
			$0[key] = font
		}
		return font
	}
	
	/// A bold version of this font, when its family has one.
	///
	/// The bold trait is applied through `withSymbolicTraits`, which replaces the font's current traits. Applying it to an italic font therefore drops the italic trait.
	/// If no bold variant exists, the receiver is returned.
	///
	/// ```swift
	/// let heading = UIFont.preferredFont(forTextStyle: .body).bold
	/// ```
	///
	/// - Complexity: O(1).
	var bold: UIFont { withTrait(.traitBold) }
	
	/// An italic version of this font, when its family has one.
	///
	/// The italic trait is applied through `withSymbolicTraits`, which replaces the font's current traits. Applying it to a bold font therefore drops the bold trait.
	/// If no italic variant exists, the receiver is returned.
	///
	/// ```swift
	/// let quote = UIFont.preferredFont(forTextStyle: .body).italic
	/// ```
	///
	/// - Complexity: O(1).
	var italic: UIFont { withTrait(.traitItalic) }
	
	/// The text style stored on the font's descriptor, or its PostScript name when no style is set.
	///
	/// Preferred fonts store their text style on the descriptor, so this returns that style identifier for them.
	///
	/// ```swift
	/// let name = UIFont.preferredFont(forTextStyle: .body).style
	/// ```
	///
	/// - Complexity: O(1).
	var style: String { (fontDescriptor.object(forKey: .textStyle) as? String) ?? fontDescriptor.postscriptName }
	
#if os(iOS)
	/// The shared large title font. It is resolved from `UIFont.TextStyle.largeTitle` and refreshed when `UIFont.customFont` changes.
	///
	/// This property exists only on iOS.
	static var largeTitle: UIFont = .TextStyle.largeTitle.font
#endif
	
	/// The shared title 1 font, resolved from `UIFont.TextStyle.title1` and refreshed when `UIFont.customFont` changes.
	static var title1: UIFont = .TextStyle.title1.font
	
	/// The shared title 2 font, resolved from `UIFont.TextStyle.title2` and refreshed when `UIFont.customFont` changes.
	static var title2: UIFont = .TextStyle.title2.font
	
	/// The shared title 3 font, resolved from `UIFont.TextStyle.title3` and refreshed when `UIFont.customFont` changes.
	static var title3: UIFont = .TextStyle.title3.font
	
	/// The shared headline font, resolved from `UIFont.TextStyle.headline` and refreshed when `UIFont.customFont` changes.
	static var headline: UIFont = .TextStyle.headline.font
	
	/// The shared subheadline font, resolved from `UIFont.TextStyle.subheadline` and refreshed when `UIFont.customFont` changes.
	static var subheadline: UIFont = .TextStyle.subheadline.font
	
	/// The shared body font, resolved from `UIFont.TextStyle.body` and refreshed when `UIFont.customFont` changes.
	static var body: UIFont = .TextStyle.body.font
	
	/// The shared callout font, resolved from `UIFont.TextStyle.callout` and refreshed when `UIFont.customFont` changes.
	static var callout: UIFont = .TextStyle.callout.font
	
	/// The shared footnote font, resolved from `UIFont.TextStyle.footnote` and refreshed when `UIFont.customFont` changes.
	static var footnote: UIFont = .TextStyle.footnote.font
	
	/// The shared caption 1 font, resolved from `UIFont.TextStyle.caption1` and refreshed when `UIFont.customFont` changes.
	static var caption1: UIFont = .TextStyle.caption1.font
	
	/// The shared caption 2 font, resolved from `UIFont.TextStyle.caption2` and refreshed when `UIFont.customFont` changes.
	static var caption2: UIFont = .TextStyle.caption2.font
	
	/// Font loaders for each Dynamic Type style. Styles without an entry use the system's preferred font.
	///
	/// Assigning a new dictionary recomputes every shared font in this extension, from `title1` through `caption2`, plus `largeTitle` on iOS.
	/// Values that were read before the assignment keep their old fonts.
	///
	/// ```swift
	/// UIFont.customFont = [
	///     .body: FontLoader(file: "Inter-Regular.ttf", size: 17)
	/// ]
	/// ```
	///
	/// - Complexity: O(1). The assignment recomputes a fixed set of ten shared fonts.
	/// - Important: The storage is not synchronized. Assign it and read the shared fonts on the main thread.
	/// - SeeAlso: ``FontLoader``, `UIFont.TextStyle.font`.
	static var customFont: [UIFont.TextStyle : FontLoader] = [:] {
		didSet {
#if os(iOS)
			largeTitle = .TextStyle.largeTitle.font
#endif
			title1 = .TextStyle.title1.font
			title2 = .TextStyle.title2.font
			title3 = .TextStyle.title3.font
			headline = .TextStyle.headline.font
			subheadline = .TextStyle.subheadline.font
			body = .TextStyle.body.font
			callout = .TextStyle.callout.font
			footnote = .TextStyle.footnote.font
			caption1 = .TextStyle.caption1.font
			caption2 = .TextStyle.caption2.font
		}
	}
	
	/// Returns this font with the given symbolic trait applied, when the font family supports it.
	///
	/// The new font keeps the receiver's point size.
	///
	/// ```swift
	/// let emphasized = UIFont.systemFont(ofSize: 15).withTrait(.traitBold)
	/// ```
	///
	/// - Parameter trait: The symbolic trait to apply, such as `.traitBold` or `.traitItalic`.
	/// - Returns: A font with the trait applied, or the receiver when the trait is not supported.
	/// - Complexity: O(1).
	func withTrait(_ trait: UIFontDescriptor.SymbolicTraits) -> UIFont {
		guard let descriptor = fontDescriptor.withSymbolicTraits(trait) else { return self }
		return .init(descriptor: descriptor, size: pointSize)
	}
}

// MARK: - Type - FontLoader

/// Loads a font file bundled with the app and returns it as a UIKit font.
///
/// Use `FontLoader` when a custom font ships inside the app bundle and you only know its file name. The first time the file is read, the loader registers it with CoreText so that UIKit can resolve its name. Pick it over `UIFont(name:size:)` when you start from a file, not from a font name.
/// If the file cannot be read, ``font`` returns the system font at the same size.
///
/// ```text
/// "Inter-Regular.ttf" (app bundle)
///    | Bundle.url(named:bundle:) + Data(contentsOf:)
///    v
/// CGFont --CTFontManagerRegisterGraphicsFont--> registered with CoreText
///    | postScriptName, cached by file name
///    v
/// UIFont(name:size:)
/// ```
///
/// ## Usage
///
/// ```swift
/// let inter = FontLoader(file: "Inter-Regular.ttf", size: 17)
/// let label = UILabel()
/// label.font = inter.font
/// ```
///
/// ## Behind the scenes
///
/// 1. ``fontName`` looks up the file name in a static dictionary of PostScript names.
/// 2. On a miss, `generateName()` finds the file with `Bundle.url(named:bundle:)`, searching the hint bundles, which hold the main bundle by default, and then the others.
/// 3. It reads the data, creates a `CGFont`, and unregisters and re-registers the font with CoreText.
/// 4. It stores the PostScript name in the dictionary, so later reads are a dictionary lookup.
/// 5. ``font`` tries `UIFont(name:size:)`. If that fails, it runs step 2 again and falls back to `UIFont.systemFont(ofSize:)`.
///
/// ## Thread safety
///
/// The PostScript name dictionary is a static value with no lock. Use the loader on the main thread, as the rest of the styling API expects.
/// Two threads that first read the same file can both register it.
///
/// - Complexity: The first access to a file reads and parses it, which is O(s) in the file size. Later accesses are O(1).
/// - Important: `file` is a file name with its extension, such as `"Inter-Regular.ttf"`. When the file is missing, nothing is cached, so each access repeats the lookup.
/// - SeeAlso: `UIFont.customFont`.
public struct FontLoader {
	
// MARK: - Properties
	
	private static var inMemory: [String : (reference: String, name: String)] = [:]
	
	/// The file name of the font in the bundle, including its extension.
	public let file: String
	
	/// The point size to use when creating the font.
	public let size: CGFloat
	
	/// The font's PostScript name, or an empty string when the file cannot be loaded.
	///
	/// The name is read from memory after the first successful load, until `Bundle.hints` changes or `Bundle.flushCachedLanguages()` is called. When the file is missing, the lookup runs again on every access.
	///
	/// - Complexity: O(1) after the first successful load.
	public var fontName: String {
		guard let cached = Self.inMemory[file], cached.reference == Bundle.resourceReference else { return generateName() }
		return cached.name
	}
	
	/// The font at ``size``, or the system font of the same size when the file cannot be loaded.
	///
	/// - Complexity: O(1) after the font has been registered.
	public var font: UIFont {
		if let validFont = UIFont(name: fontName, size: size) {
			return validFont
		} else {
			_ = generateName()
			return UIFont(name: fontName, size: size) ?? UIFont.systemFont(ofSize: size)
		}
	}

// MARK: - Constructors

	/// Creates a loader for a bundled font file.
	///
	/// - Parameters:
	///   - file: The file name of the font, including its extension.
	///   - size: The point size of the font.
	public init(file: String, size: CGFloat) {
		self.file = file
		self.size = size
	}
	
// MARK: - Protected Methods
	
	private func generateName() -> String {
		
		let reference = Bundle.resourceReference
		
		guard
			let url = Bundle.url(named: file),
			let data = try? Data(contentsOf: url),
			let provider = CGDataProvider(data: data as CFData),
			let font = CGFont(provider)
		else { return "" }
		
		CTFontManagerUnregisterGraphicsFont(font, nil)
		CTFontManagerRegisterGraphicsFont(font, nil)
		let name = font.postScriptName as? String ?? ""
		Self.inMemory[file] = (reference, name)
		
		return name
	}
}
#endif
