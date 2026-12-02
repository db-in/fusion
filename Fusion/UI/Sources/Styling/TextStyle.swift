//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(AppKit)
import AppKit

// MARK: - Extension - String

/// Renders plain strings into AppKit text controls.
public extension String {

	// MARK: - Exposed Methods
	
	/// Sets this string as the text of an AppKit text control and stores the localization key as its accessibility identifier.
	///
	/// `NSTextField` receives the string as its `stringValue`, `NSButton` as its `title`, and `NSTextView` as its `string`.
	/// Any other view is left unchanged, though its accessibility identifier is still set.
	///
	/// ```swift
	/// "Save".render(on: saveButton)
	/// ```
	///
	/// - Parameter target: The `NSView` to receive the text. Values that are not an `NSView` are ignored.
	/// - Complexity: O(1).
	/// - Important: AppKit requires this call on the main thread.
	func render(on target: Any?) {
		guard let view = target as? NSView else {
			return
		}
		
		switch view {
		case let label as NSTextField:
			label.stringValue = self
		case let button as NSButton:
			button.title = self
		case let textView as NSTextView:
			textView.string = self
		case let textField as NSTextField:
			textField.stringValue = self
		default:
			break
		}
		
		view.setAccessibilityIdentifier(originalKey)
	}
}

// MARK: - Extension - String.SubSequence

/// Renders substrings into AppKit text controls by converting them to a `String` first.
public extension String.SubSequence {

	// MARK: - Exposed Methods
	
	/// Renders the substring on an AppKit text control. See `String.render(on:)`.
	///
	/// - Parameter target: The `NSView` to receive the text.
	/// - Complexity: O(n), where n is the number of characters in the substring, because it is copied into a `String`.
	/// - Important: AppKit requires this call on the main thread.
	func render(on target: Any?) { string.render(on: target) }
}

// MARK: - Extension - NSAttributedString

/// Renders attributed strings into AppKit text controls.
public extension NSAttributedString {
	
	// MARK: - Exposed Methods

	/// Sets this attributed string as the content of an AppKit text control and stores the localization key as its accessibility identifier.
	///
	/// `NSTextField` receives it as `attributedStringValue`, `NSButton` as `attributedTitle`, and `NSTextView` through its text storage.
	/// Any other view is left unchanged, though its accessibility identifier is still set.
	///
	/// ```swift
	/// let title = "Welcome".styled([.font: NSFont.boldSystemFont(ofSize: 20)])
	/// title.render(on: headerLabel)
	/// ```
	///
	/// - Parameter target: The `NSView` to receive the text. Values that are not an `NSView` are ignored.
	/// - Complexity: O(n), where n is the length of the attributed string, when it is set on an `NSTextView`. Otherwise O(1).
	/// - Important: AppKit requires this call on the main thread.
	func render(on target: Any?) {
		guard let view = target as? NSView else {
			return
		}
		
		switch view {
		case let label as NSTextField:
			label.attributedStringValue = self
		case let button as NSButton:
			button.attributedTitle = self
		case let textView as NSTextView:
			textView.textStorage?.setAttributedString(self)
		case let textField as NSTextField:
			textField.attributedStringValue = self
		default:
			break
		}
		
		view.setAccessibilityIdentifier(content.originalKey)
	}
}

// MARK: - Extension - TextConvertible

/// Measures text that conforms to ``TextConvertible`` on macOS.
public extension TextConvertible {
	
	/// Returns the size the text needs when laid out within the given constraints.
	///
	/// The text is measured with its own attributes, so attributes already on the text are kept.
	/// Passing `nil` for a dimension leaves it unconstrained.
	///
	/// ```swift
	/// let size = "Apple Inc. closed at 190.25 USD".boundingSize(width: 200)
	/// ```
	///
	/// - Parameters:
	///   - width: The maximum width. `nil` means the width is unconstrained.
	///   - height: The maximum height. `nil` means the height is unconstrained.
	/// - Returns: The measured size of the text.
	/// - Complexity: O(n), where n is the number of characters, because the text is laid out to measure it.
	func boundingSize(width: CGFloat? = nil, height: CGFloat? = nil) -> CGSize {
		let constraintRect = CGSize(width: width ?? .greatestFiniteMagnitude, height: height ?? .greatestFiniteMagnitude)
		let box = styled(attributes, overriding: false).boundingRect(with: constraintRect, options: .usesLineFragmentOrigin, context: nil)
		return box.size
	}
}
#elseif canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

/// Adds right-to-left aware alignment to `NSTextAlignment`.
public extension NSTextAlignment {
	
	/// The alignment mirrored for the preferred locale's reading direction.
	///
	/// In a right-to-left locale, `.left` and `.natural` become `.right`, and `.right` becomes `.left`. In a left-to-right locale, `.natural` becomes `.left`.
	/// `.center`, `.justified`, and any other value are returned unchanged.
	///
	/// ```swift
	/// label.textAlignment = NSTextAlignment.left.rtlSafe
	/// ```
	///
	/// - Complexity: O(1).
	var rtlSafe: NSTextAlignment {
		let isRTL = Locale.preferredLocale.isRTL
		
		switch self {
		case .left, .natural:
			return isRTL ? .right : .left
		case .right:
			return isRTL ? .left : .right
		default:
			return self
		}
	}
}

/// Builds text attributes from common typographic values.
public extension TextAttributes {
	
	/// Creates a set of text attributes from optional typographic values.
	///
	/// A `nil` argument is left out. A paragraph style is added only when at least one of `lineSpacing`, `lineHeight`, `linebreak`, or `alignment` is set.
	/// In that case, the missing values default to zero spacing, no height multiple, `.byTruncatingTail`, and `.natural` alignment, and the alignment is passed through `NSTextAlignment.rtlSafe`.
	///
	/// ```swift
	/// let attributes = TextAttributes.attributed(font: .body, color: .secondaryLabel, lineSpacing: 4, alignment: .center)
	/// let text = "Terms apply".styled(attributes)
	/// ```
	///
	/// - Parameters:
	///   - font: The font to apply, or `nil` to leave the font unset.
	///   - color: The foreground color to apply, or `nil` to leave the color unset.
	///   - lineSpacing: The extra space between lines, in points.
	///   - lineHeight: The line height as a multiple of the font's line height.
	///   - linebreak: The line break mode.
	///   - alignment: The text alignment, mirrored for right-to-left locales.
	/// - Returns: The attributes to pass to ``TextConvertible/styled(_:overriding:)``.
	/// - Complexity: O(1). The function creates at most one dictionary entry per argument and one paragraph style.
	static func attributed(font: UIFont? = nil,
						   color: UIColor? = nil,
						   lineSpacing: CGFloat? = nil,
						   lineHeight: CGFloat? = nil,
						   linebreak: NSLineBreakMode? = nil,
						   alignment: NSTextAlignment? = nil) -> Self {
		var attributes = Self()
		
		if let newFont = font {
			attributes[.font] = newFont
		}
		
		if let newColor = color {
			attributes[.foregroundColor] = newColor
		}
		
		if lineSpacing != nil || lineHeight != nil || linebreak != nil || alignment != nil {
			let paragraph = NSMutableParagraphStyle()
			paragraph.alignment = (alignment ?? .natural).rtlSafe
			paragraph.lineSpacing = lineSpacing ?? 0
			paragraph.lineHeightMultiple = lineHeight ?? 0
			paragraph.lineBreakMode = linebreak ?? .byTruncatingTail
			attributes[.paragraphStyle] = paragraph
		}
		
		return attributes
	}
}

/// Measures and applies styles to text that conforms to ``TextConvertible`` on UIKit platforms.
public extension TextConvertible {
	
	/// Returns the size the text needs when laid out within the given constraints.
	///
	/// The text is measured with its own attributes, so attributes already on the text are kept.
	/// Passing `nil` for a dimension leaves it unconstrained.
	///
	/// Performance: `testTextBoundingSize` measured about 14.9 µs per call on iPhone 17 (iOS baseline). That benchmark includes the `styled(font:)` call that builds the input.
	///
	/// ```swift
	/// let size = "Apple Inc. closed at 190.25 USD".styled(font: .body).boundingSize(width: 200)
	/// ```
	///
	/// - Parameters:
	///   - width: The maximum width. `nil` means the width is unconstrained.
	///   - height: The maximum height. `nil` means the height is unconstrained.
	/// - Returns: The measured size of the text.
	/// - Complexity: O(n), where n is the number of characters, because the text is laid out to measure it.
	func boundingSize(width: CGFloat? = nil, height: CGFloat? = nil) -> CGSize {
		let constraintRect = CGSize(width: width ?? .greatestFiniteMagnitude, height: height ?? .greatestFiniteMagnitude)
		let box = styled(attributes, overriding: false).boundingRect(with: constraintRect, options: .usesLineFragmentOrigin, context: nil)
		return box.size
	}
	
	/// Returns an attributed string with the given typographic values applied to the whole text.
	///
	/// This builds the attributes with `TextAttributes.attributed(font:color:lineSpacing:lineHeight:linebreak:alignment:)` and applies them through ``styled(_:overriding:)``.
	///
	/// ```swift
	/// let caption = "Last updated today".styled(font: .caption1, color: .tertiaryLabel, alignment: .right)
	/// ```
	///
	/// - Parameters:
	///   - font: The font to apply, or `nil` to leave the font unset.
	///   - color: The foreground color to apply, or `nil` to leave the color unset.
	///   - lineSpacing: The extra space between lines, in points.
	///   - lineHeight: The line height as a multiple of the font's line height.
	///   - linebreak: The line break mode.
	///   - alignment: The text alignment, mirrored for right-to-left locales.
	///   - overriding: A Boolean value indicating whether the new attributes replace attributes already on the text. Defaults to `true`.
	/// - Returns: A new attributed string.
	/// - Complexity: O(n), where n is the length of the text, because the attributes are added to every character.
	func styled(font: UIFont? = nil,
				color: UIColor? = nil,
				lineSpacing: CGFloat? = nil,
				lineHeight: CGFloat? = nil,
				linebreak: NSLineBreakMode? = nil,
				alignment: NSTextAlignment? = nil,
				overriding: Bool = true) -> NSAttributedString {
		styled(.attributed(font: font, color: color, lineSpacing: lineSpacing, lineHeight: lineHeight, linebreak: linebreak, alignment: alignment),
			   overriding: overriding)
	}
}

// MARK: - Extension - String

/// Renders strings into UIKit views and measures their size.
public extension String {

// MARK: - Exposed Methods
	
	/// Sets this string as the text of a UIKit view and stores the localization key as its accessibility identifier.
	///
	/// `UILabel` receives the string as `text`, `UIButton` as its `.normal` title, `UITextView` as `text`, and `UITextField` as `text`.
	/// Any other target is ignored, except that a `UIView` target still receives the accessibility identifier.
	///
	/// ```swift
	/// "Continue".render(on: continueButton)
	/// ```
	///
	/// - Parameter target: The view to receive the text. Values that are not a supported view are ignored.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this call on the main thread.
	func render(on target: Any?) {
		switch target {
		case let label as UILabel:
			label.text = self
		case let button as UIButton:
			button.setTitle(self, for: .normal)
		case let textView as UITextView:
			textView.text = self
		case let textField as UITextField:
			textField.text = self
		default:
			break
		}
		
		(target as? UIView)?.accessibilityIdentifier = originalKey
	}
	
	/// Returns the size of the string when it is drawn with the given font within the given constraints.
	///
	/// Pass the width and height the text may use. Omitted dimensions default to `.greatestFiniteMagnitude`, which means no limit.
	///
	/// Performance: `testSizeThatFits` measured about 17.8 µs per call on iPhone 17 (iOS baseline), for a benchmark that measures a 500-iteration loop with a width of 200. Cache the result when the same text is measured repeatedly.
	///
	/// ```swift
	/// let size = "Terms and conditions apply".sizeThatFits(font: .body, width: 240)
	/// ```
	///
	/// - Parameters:
	///   - font: The font used to measure the text.
	///   - width: The maximum width the text may take. Defaults to no limit.
	///   - height: The maximum height the text may take. Defaults to no limit.
	/// - Returns: The size needed to draw the string.
	/// - Complexity: O(n), where n is the number of characters, because the text is laid out to measure it.
	func sizeThatFits(font: UIFont, width: CGFloat = .greatestFiniteMagnitude, height: CGFloat = .greatestFiniteMagnitude) -> CGSize {
		let string = NSString(string: self)
		let rect = string.boundingRect(with: CGSize(width: width, height: height),
									   options: .usesLineFragmentOrigin,
									   attributes: [.font: font],
									   context: nil)
		return rect.size
	}
	
	/// Returns an attributed string made of this text, a space, and the given image.
	///
	/// The image is inserted as a text attachment after the space, so it flows with the text.
	///
	/// ```swift
	/// label.attributedText = "Verified".appending(UIImage(systemName: "checkmark.seal.fill")!)
	/// ```
	///
	/// - Parameter image: The image to append.
	/// - Returns: A new attributed string with the image attached at the end.
	/// - Complexity: O(n), where n is the length of the string, because it is copied into an attributed string.
	@inlinable func appending(_ image: UIImage) -> NSAttributedString { appending(" ").appending(image.toText()) }
}

// MARK: - Extension - String.SubSequence

/// Renders, measures, and appends to substrings by converting them to a `String` first.
public extension String.SubSequence {

// MARK: - Exposed Methods
	
	/// Renders the substring on a UIKit view. See `String.render(on:)`.
	///
	/// - Parameter target: The view to receive the text.
	/// - Complexity: O(n), where n is the number of characters in the substring, because it is copied into a `String`.
	/// - Important: UIKit requires this call on the main thread.
	func render(on target: Any?) { string.render(on: target) }
	
	/// Returns the size of the substring drawn with the given font. See `String.sizeThatFits(font:width:height:)`.
	///
	/// - Parameters:
	///   - font: The font used to measure the text.
	///   - width: The maximum width the text may take. Defaults to no limit.
	///   - height: The maximum height the text may take. Defaults to no limit.
	/// - Returns: The size needed to draw the substring.
	/// - Complexity: O(n), where n is the number of characters in the substring.
	func sizeThatFits(font: UIFont, width: CGFloat = .greatestFiniteMagnitude, height: CGFloat = .greatestFiniteMagnitude) -> CGSize {
		string.sizeThatFits(font: font, width: width, height: height)
	}
	
	/// Returns an attributed string made of this substring, a space, and the given image. See the `String` version of this method.
	///
	/// - Parameter image: The image to append.
	/// - Returns: A new attributed string with the image attached at the end.
	/// - Complexity: O(n), where n is the number of characters in the substring.
	@inlinable func appending(_ image: UIImage) -> NSAttributedString { string.appending(image) }
}

// MARK: - Extension - NSAttributedString

/// Renders attributed strings into UIKit views and appends images to them.
public extension NSAttributedString {
	
// MARK: - Exposed Methods

	/// Sets this attributed string as the content of a UIKit view and stores the localization key as its accessibility identifier.
	///
	/// `UILabel` and `UITextView` receive the string as `attributedText`, `UIButton` receives it as its `.normal` attributed title, and `UITextField` receives it as `attributedText`.
	/// Any other target is ignored, except that a `UIView` target still receives the accessibility identifier.
	///
	/// ```swift
	/// let price = "$4.99".styled(font: .headline)
	/// price.render(on: priceLabel)
	/// ```
	///
	/// - Parameter target: The view to receive the text. Values that are not a supported view are ignored.
	/// - Complexity: O(1), since UIKit stores the attributed string without copying it.
	/// - Important: UIKit requires this call on the main thread.
	func render(on target: Any?) {
		switch target {
		case let label as UILabel:
			label.attributedText = self
		case let button as UIButton:
			button.setAttributedTitle(self, for: .normal)
		case let textView as UITextView:
			textView.attributedText = self
		case let textField as UITextField:
			textField.attributedText = self
		default:
			break
		}
		
		(target as? UIView)?.accessibilityIdentifier = content.originalKey
	}
	
	/// Appends an image to the string.
	///
	/// - Parameter image: The image to be appended.
	/// - Returns: The final concatenated result.
	/// - Complexity: O(n), where n is the length of the attributed string, because it is copied before the image is appended.
	@inlinable func appending(_ image: UIImage) -> NSAttributedString { appending(" ").appending(image.toText()) }
}

// MARK: - Extension - Optional TextConvertible

/// Renders optional text, clearing the target when the value is `nil`.
public extension Optional where Wrapped == TextConvertible {
	
	/// Renders the wrapped text on a UIKit view, or clears the view when the value is `nil`.
	///
	/// A present value is rendered with ``TextConvertible/render(on:)``. A `nil` value clears `UILabel.text`, `UITextView.text`, and `UITextField.text`,
	/// and sets `UIButton` to an empty `.normal` title with no attributed title.
	///
	/// ```swift
	/// let subtitle: TextConvertible? = viewModel.subtitle
	/// subtitle.render(on: subtitleLabel)
	/// ```
	///
	/// - Parameter target: The view to receive the text.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this call on the main thread.
	func render(on target: Any?) {
		
		switch self {
		case let .some(value):
			value.render(on: target)
			return
		default:
			switch target {
			case let label as UILabel:
				label.text = nil
			case let button as UIButton:
				button.setTitle("", for: .normal)
				button.setAttributedTitle(nil, for: .normal)
			case let textView as UITextView:
				textView.text = nil
			case let textField as UITextField:
				textField.text = nil
			default:
				break
			}
		}
	}
}

// MARK: - Extension - UILabel

/// Creates and configures labels from text values.
public extension UILabel {
	
	/// Creates a label that sizes itself to the text, uses Dynamic Type, and scales the font down to fit when space is tight.
	///
	/// The frame is initialized to the size of the text measured with `fitting`. The label scales its font down to `minimumScale` when the text is too wide,
	/// and follows the user's content size category.
	///
	/// ```swift
	/// let title = UILabel(text: "Account settings",
	///                     fitting: CGSize(width: 280, height: .greatestFiniteMagnitude),
	///                     font: .headline,
	///                     color: .label,
	///                     aligment: .left,
	///                     lines: 2)
	/// ```
	///
	/// - Parameters:
	///   - text: The text to display. `nil` creates an empty label.
	///   - fitting: The size the text is measured within. The default is `.zero`, which measures with a zero-sized constraint, so pass the width the label should use.
	///   - aFont: The font of the label. The default is `UIFont.body`.
	///   - color: The text color. The default is `UIColor.label`.
	///   - aligment: The text alignment, mirrored for right-to-left locales. The default is `.natural`.
	///   - minimumScale: The smallest scale factor the label may shrink the font to. The default is `0.7`.
	///   - lines: The maximum number of lines, where `0` means no limit.
	/// - Complexity: O(n), where n is the number of characters, because the text is measured once during initialization.
	/// - Important: UIKit requires this initializer on the main thread.
	convenience init(text: TextConvertible?,
					 fitting: CGSize = .zero,
					 font aFont: UIFont = .body,
					 color: UIColor = .label,
					 aligment: NSTextAlignment = .natural,
					 minimumScale: CGFloat = 0.7,
					 lines: Int = 0) {
		let size = text?.content.sizeThatFits(font: aFont, width: fitting.width, height: fitting.height) ?? .zero
		self.init(frame: CGRect(origin: .zero, size: size))
		font = aFont
		textColor = color
		adjustsFontForContentSizeCategory = true
		adjustsFontSizeToFitWidth = true
		minimumScaleFactor = minimumScale
		numberOfLines = lines
		textAlignment = aligment.rtlSafe
		text.render(on: self)
	}
	
	/// Resizes the label's frame to fit its text within a maximum width, with 20 extra points of height.
	///
	/// The method does nothing when the label has no text or no font. Otherwise it sets the frame's size to the measured text size plus 20 points of height.
	///
	/// ```swift
	/// messageLabel.sizeToFitContent(maxWidth: 300)
	/// ```
	///
	/// - Parameter maxWidth: The widest the text may be laid out. The default is no limit.
	/// - Complexity: O(n), where n is the number of characters in the label's text.
	/// - Important: UIKit requires this call on the main thread. Setting the frame directly bypasses Auto Layout, so use it only for frame-based layout.
	func sizeToFitContent(maxWidth: CGFloat = .greatestFiniteMagnitude) {
		guard
			let validText = text,
			let validFont = font
		else { return }
		
		let size = validText.sizeThatFits(font: validFont, width: maxWidth)
		var newFrame = frame
		newFrame.size = size + CGSize(width: 0, height: 20)
		
		frame = newFrame
	}
}

// MARK: - Extension - UIImage

/// Converts images into text attachments that can be placed inside attributed strings.
public extension UIImage {
	
	/// Wraps the image in a text attachment, so it can be placed inside an attributed string.
	///
	/// The attachment's bounds use the image's size, placed at `offset` from the text baseline.
	///
	/// ```swift
	/// let icon = UIImage(systemName: "star.fill")!.toText(offset: CGPoint(x: 0, y: -2))
	/// ```
	///
	/// - Parameter offset: The origin of the attachment's bounds, relative to the text baseline. The default is `.zero`.
	/// - Returns: An attributed string that contains the image as an attachment.
	/// - Complexity: O(1).
	func toText(offset: CGPoint = .zero) -> NSAttributedString {
		
		let attachment = NSTextAttachment()
		attachment.image = self
		
		if let image = attachment.image {
			attachment.bounds = CGRect(origin: offset, size: image.size)
		}
		
		return NSAttributedString(attachment: attachment)
	}
}
#endif
