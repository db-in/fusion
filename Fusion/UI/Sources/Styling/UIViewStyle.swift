//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation
#if canImport(UIKit) && (os(iOS) || os(visionOS) || os(tvOS))
import UIKit
#elseif canImport(AppKit) && os(macOS)
import AppKit
#endif

// MARK: - Definitions -

/// Adds language-level helpers to `String`.
public extension String {
	
	/// Makes this language code the app's preferred language and updates the layout direction to match.
	///
	/// The string is treated as a language code, such as `"ar"` or `"en"`. The method stores it as the first entry of `AppleLanguages` in `UserDefaults`.
	/// On UIKit platforms, it also sets the semantic content attribute and layout direction of every window, and of `UIView.appearance()`, to right-to-left or left-to-right.
	///
	/// ```swift
	/// "ar".setAsPreferredLanguage()
	/// ```
	///
	/// - Complexity: O(w), where w is the number of windows, plus a constant-time `UserDefaults` write.
	/// - Important: UIKit requires this call on the main thread.
	func setAsPreferredLanguage() {
		let locale = countryInfoAsLanguage.locale
		let isRTL = locale.isRTL
		
#if canImport(UIKit) && (os(iOS) || os(visionOS) || os(tvOS))
		let semantic: UISemanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
		UIView.appearance().semanticContentAttribute = semantic
		UIWindow.all.forEach { $0.semanticContentAttribute = semantic }
		
		let direction: UITraitEnvironmentLayoutDirection = isRTL ? .rightToLeft : .leftToRight
		UIWindow.all.forEach { $0.traitOverrides.layoutDirection = direction }
#endif
		
		UserDefaults.standard.set([self], forKey: "AppleLanguages")
		UserDefaults.standard.synchronize()
	}
}

#if canImport(UIKit) && !os(watchOS)

/// Adds mask and sublayer helpers to `CALayer`.
public extension CALayer {
	
	/// The path of the shape layer used as this layer's mask, or `nil` when the mask is not a `CAShapeLayer`.
	///
	/// The path is copied, so changing the returned value does not change the layer.
	///
	/// - Complexity: O(1) to find the mask, plus the cost of copying the path.
	var maskPath: CGPath? { (mask as? CAShapeLayer)?.path?.copy() }
	
	/// Returns the sublayers whose `name` equals the given value.
	///
	/// - Parameter named: The layer name to match.
	/// - Returns: The matching sublayers in their order, or an empty array when there are none.
	/// - Complexity: O(s), where s is the number of sublayers.
	func sublayers(named: String) -> [CALayer] { sublayers?.filter(\.name == named) ?? [] }
}

/// Adds bulk operations to arrays of `CALayer`.
public extension Array where Element == CALayer {
	
	/// Removes every layer in the array from its superlayer.
	///
	/// ```swift
	/// layer.sublayers(named: "badge").removeAllFromSuperLayer()
	/// ```
	///
	/// - Complexity: O(n), where n is the number of layers in the array.
	func removeAllFromSuperLayer() { forEach { $0.removeFromSuperlayer() } }
}

// MARK: - Extension - CAGradientLayer

/// Adds style presets and convenience initializers to `CAGradientLayer`.
public extension CAGradientLayer {
	
	/// A preset that sets the gradient type, start point, and end point of a gradient layer.
	enum Style {
		
		/// A radial gradient that starts at the center and ends at the bottom-right corner.
		case radial
		
		/// A vertical linear gradient that runs from the top edge to the bottom edge.
		case vertical
		
		/// A horizontal linear gradient that runs from the left edge to the right edge.
		case horizontal
		
		/// A gradient with custom start and end points and a custom gradient type.
		///
		/// - Parameters:
		///   - start: The start point, in the unit coordinate space of the layer.
		///   - end: The end point, in the unit coordinate space of the layer.
		///   - type: The gradient type, such as `.axial` or `.radial`.
		case custom(start: CGPoint, end: CGPoint, type: CAGradientLayerType)
		
		/// Applies this style's type, start point, and end point to the given layer.
		///
		/// - Parameter layer: The gradient layer to be configured.
		/// - Complexity: O(1).
		func configure(_ layer: CAGradientLayer) {
			switch self {
			case .radial:
				layer.type = .radial
				layer.startPoint = CGPoint(x: 0.5, y: 0.5)
				layer.endPoint = CGPoint(x: 1.0, y: 1.0)
			case .vertical:
				layer.type = .axial
				layer.startPoint = CGPoint(x: 0, y: 0)
				layer.endPoint = CGPoint(x: 0, y: 1.0)
			case .horizontal:
				layer.type = .axial
				layer.startPoint = CGPoint(x: 0, y: 0)
				layer.endPoint = CGPoint(x: 1.0, y: 0)
			case let .custom(start, end, type):
				layer.type = type
				layer.startPoint = start
				layer.endPoint = end
			}
		}
	}
	
	/// Creates a gradient layer with the given colors, frame, and style.
	///
	/// The colors are resolved with `UIColor.cgResolved(with:)` against the current interface style, so the layer does not follow later style changes.
	///
	/// ```swift
	/// let layer = CAGradientLayer(colors: [.systemBlue, .systemTeal], frame: view.bounds, style: .vertical)
	/// view.layer.addSublayer(layer)
	/// ```
	///
	/// - Parameters:
	///   - colors: The colors of the gradient, in order.
	///   - frame: The frame of the gradient layer.
	///   - style: The style of the gradient layer. The default is `.radial`.
	/// - Complexity: O(c), where c is the number of colors, because each color is resolved once.
	/// - Important: Resolving colors reads the current interface style, so create the layer on the main thread.
	convenience init(colors: [UIColor], frame: CGRect, style: Style = .radial) {
		self.init()
		self.colors = colors.map { $0.cgResolved() }
		self.frame = frame
		style.configure(self)
	}
	
	/// Creates a gradient layer with a number of black color stops, spaced evenly.
	///
	/// The layer's colors are `variations` black colors, and its locations are evenly spaced from `0` to `1`.
	/// A value of `1` or less creates a layer with no colors, so the result has nothing to draw.
	///
	/// ```swift
	/// let steps = CAGradientLayer(variations: 4)
	/// ```
	///
	/// - Parameter variations: The number of color stops.
	/// - Complexity: O(v), where v is the number of color stops.
	convenience init(variations: Int) {
		self.init()
		guard variations > 1 else { return }
		colors = [CGColor](repeating: .black, count: variations)
		locations = [NSNumber](repeating: 0, count: variations - 1) + [1]
	}
}

// MARK: - Extension - UIUserInterfaceStyle

/// Adds an opposite-style helper to `UIUserInterfaceStyle`.
public extension UIUserInterfaceStyle {
	
	/// The opposite interface style: `.dark` for `.light`, `.light` for `.dark`, and the same value for anything else.
	///
	/// ```swift
	/// let inverted = UIUserInterfaceStyle.light.opposite
	/// ```
	///
	/// - Complexity: O(1).
	var opposite: Self {
		switch self {
		case .light:
			return .dark
		case .dark:
			return .light
		default:
			return self
		}
	}
}

// MARK: - Extension - UIRectCorner

/// Adds corner queries, presets, and conversions to `UIRectCorner`.
public extension UIRectCorner {
	
	/// The corners as a `CACornerMask`, for use with `CALayer.maskedCorners`.
	///
	/// - Complexity: O(1).
	var maskedCorners: CACornerMask { .init(rawValue: rawValue) }
	
	/// A Boolean value indicating whether either top corner is included.
	///
	/// - Complexity: O(1).
	var hasTopCorners: Bool { contains(.topLeft) || contains(.topRight) }
	
	/// A Boolean value indicating whether either bottom corner is included.
	///
	/// - Complexity: O(1).
	var hasBottomCorners: Bool { contains(.bottomLeft) || contains(.bottomRight) }
	
	/// A Boolean value indicating whether both top corners are included.
	///
	/// - Complexity: O(1).
	var hasRoundedTop: Bool { contains(.topLeft) && contains(.topRight) }
	
	/// A Boolean value indicating whether both bottom corners are included.
	///
	/// - Complexity: O(1).
	var hasRoundedBottom: Bool { contains(.bottomLeft) && contains(.bottomRight) }
	
	/// The two top corners.
	///
	/// - Complexity: O(1).
	static var topCorners: Self { [.topLeft, .topRight] }
	
	/// The two bottom corners.
	///
	/// - Complexity: O(1).
	static var bottomCorners: Self { [.bottomLeft, .bottomRight] }
	
	/// The two leading corners, which are the left corners in left-to-right layouts and the right corners in right-to-left layouts.
	///
	/// The direction is read from `UIWindow.key`. When no key window exists, the left corners are returned.
	///
	/// - Complexity: O(1).
	/// - Important: Reads the key window, so call it on the main thread.
	static var leadingCorners: Self { UIWindow.key?.isRTL == true ? [.topRight, .bottomRight] : [.topLeft, .bottomLeft] }
	
	/// The two trailing corners, which are the right corners in left-to-right layouts and the left corners in right-to-left layouts.
	///
	/// The direction is read from `UIWindow.key`. When no key window exists, the right corners are returned.
	///
	/// - Complexity: O(1).
	/// - Important: Reads the key window, so call it on the main thread.
	static var trailingCorners: Self { UIWindow.key?.isRTL == true ? [.topLeft, .bottomLeft] : [.topRight, .bottomRight] }
}

/// Converts `CACornerMask` values to `UIRectCorner`.
public extension CACornerMask {
	
	/// The corners as a `UIRectCorner`.
	///
	/// - Complexity: O(1).
	var rectCorners: UIRectCorner { .init(rawValue: rawValue) }
}

// MARK: - Extension - UIView Corner

/// Adds visibility, corner radius, and mask helpers to `UIView`.
public extension UIView {

// MARK: - Properties
	
	/// The view's alpha, which also hides the view when it is zero or less.
	///
	/// Setting a value of `0` or less sets `UIView.isHidden` to `true`. Any other value leaves the view visible.
	///
	/// - Complexity: O(1).
	@IBInspectable var alphaVisible: CGFloat {
		get { alpha }
		set {
			alpha = newValue
			isHidden = newValue <= 0
		}
	}
	
	/// The corner radius of the view's layer.
	///
	/// Setting a positive value also clips the layer to its bounds. The clipping is skipped while a shadow made by `UIView.make(shadowRadius:shadowColor:opacity:offset:cornerRadius:)` is present, because the shadow would be clipped.
	///
	/// - Complexity: O(1).
	@IBInspectable var cornerRadius: CGFloat {
		get { layer.cornerRadius }
		set {
			layer.cornerRadius = newValue
			layer.masksToBounds = hasShadow ? false : newValue > 0.0
		}
	}
	
	/// The frame of the view, set as a circle.
	///
	/// Reading returns `UIView.bounds`. Setting the value changes the `UIView.frame` and sets the corner radius to half of the smaller side, which turns the view into a circle when the sides are equal.
	///
	/// - Complexity: O(1).
	@IBInspectable var circularFrame: CGRect {
		get { bounds }
		set {
			frame = newValue
			cornerRadius = newValue.size.squared.half.width
		}
	}
	
	/// The corner curve of the view's layer, such as `.circular` or `.continuous`.
	///
	/// - Complexity: O(1).
	var cornerCurve: CALayerCornerCurve {
		get { layer.cornerCurve }
		set { layer.cornerCurve = newValue }
	}
	
// MARK: - Constructor
	
	/// Creates a circular view from a rect.
	///
	/// The view is created with the given frame and background, then its corner radius is set to half of the smaller side.
	///
	/// ```swift
	/// let avatar = UIView(circular: CGRect(x: 0, y: 0, width: 48, height: 48), background: .systemGray5)
	/// ```
	///
	/// - Parameters:
	///   - circular: The frame of the view. Its smaller side sets the corner radius.
	///   - background: The background color of the view. The default is `nil`.
	///   - useConstraints: A Boolean value indicating whether the view uses Auto Layout constraints instead of autoresizing masks. The default is `false`.
	///   - mode: The content mode of the view. The default is `nil`.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this initializer on the main thread.
	convenience init(circular: CGRect, background: UIColor? = nil, useConstraints: Bool = false, mode: ContentMode? = nil) {
		self.init(frame: circular, background: background, useConstraints: useConstraints, mode: mode)
		make(radius: circular.size.squared.half.width)
	}
	
// MARK: - Exposed Methods
	
	/// Applies a corner radius to the selected corners of the view's layer.
	///
	/// Only the corners in `corners` are rounded. The other corners keep a radius of zero.
	///
	/// ```swift
	/// card.make(radius: 16, corners: .topCorners)
	/// ```
	///
	/// - Parameters:
	///   - radius: The radius value for the corners.
	///   - corners: The corners to round. The default is `.allCorners`.
	///   - curve: The corner curve style to use. The default is `.continuous`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	/// - Important: Changes the layer directly, so call it on the main thread.
	@discardableResult func make(radius: CGFloat, corners: UIRectCorner = .allCorners, curve: CALayerCornerCurve = .continuous) -> Self {
		cornerRadius = radius
		layer.maskedCorners = corners.maskedCorners
		layer.cornerCurve = curve
		return self
	}
	
	/// Sets the corner radius to half of the view's height, which makes a pill shape.
	///
	/// ```swift
	/// button.makeCapsule()
	/// ```
	///
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	/// - Important: Uses the height of the current frame, so call it after the view has its final size.
	@discardableResult func makeCapsule() -> Self {
		make(radius: frame.height * 0.5)
	}
	
	/// Rounds the view with per-corner radii and a soft curve, by masking the layer with a bezier path.
	///
	/// The mask is the bezier shape built from `UIView.bounds`, using the given radii for each corner and offsets for each edge.
	/// The mask replaces any existing `layer.mask`, including one made by `UIView.removeBezierCorners()`.
	///
	/// ```swift
	/// header.make(bezierCorners: RectCorners(topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0))
	/// ```
	///
	/// - Parameters:
	///   - bezierCorners: The radii for each corner of the view.
	///   - edges: The offsets for each edge of the view. The default is `.zero`.
	///   - aspectToFit: A Boolean value indicating whether the shape is scaled to fit inside the view's bounds. The default is `true`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(k), where k is the number of path segments in the bezier shape.
	/// - Important: Changes the layer directly, so call it on the main thread.
	@discardableResult func make(bezierCorners: RectCorners, edges: RectEdges = .zero, aspectToFit: Bool = true) -> Self {
		let path = UIBezierPath(smooth: bounds, corners: bezierCorners, edges: edges, aspectToFit: aspectToFit)
		let maskLayer = CAShapeLayer()
		maskLayer.path = path.cgPath
		layer.mask = maskLayer
		return self
	}
	
	/// Removes the bezier mask applied by `UIView.make(bezierCorners:edges:aspectToFit:)`.
	///
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	/// - Important: Changes the layer directly, so call it on the main thread.
	@discardableResult func removeBezierCorners() -> Self {
		layer.mask = nil
		return self
	}
}

// MARK: - Extension - UIView Border

/// Adds border layers to `UIView`, including dashed and concentric borders.
public extension UIView {
	
	/// The style of one border: its color, its width, and its dash pattern.
	struct Border : Equatable {
		
		/// The color of the border, or `nil` for no color.
		public let color: UIColor?
		
		/// The thickness of the border, in points.
		public let width: CGFloat
		
		/// The dash pattern, as alternating dash and gap lengths in points. An empty array draws a solid line.
		public let dashed: [Int]
		
		/// A `CAShapeLayer` that strokes a line with this border's color, width, and dash pattern.
		///
		/// The layer has no path or frame. The view sets them when it builds the border.
		///
		/// - Complexity: O(1).
		public var shapeLayer: CAShapeLayer {
			let shape = CAShapeLayer()
			shape.fillColor = .clear
			shape.strokeColor = color?.cgResolved()
			shape.lineWidth = width
			if !dashed.isEmpty {
				shape.lineDashPattern = dashed as [NSNumber]
			}
			return shape
		}
		
		/// A border with no color and no width, which draws nothing visible.
		public static var none: Self = .init()
		
		/// Creates a border style.
		///
		/// - Parameters:
		///   - color: The border's color. The default value is `nil`.
		///   - width: The border's thickness. The default value is `0`.
		///   - dashed: The border's dashed pattern. If empty, it means solid line. The default value is `[]`.
		public init(color: UIColor? = nil, width: CGFloat = 0, dashed: [Int] = []) {
			self.color = color
			self.width = width
			self.dashed = dashed
		}
	}
	
	private var borderKey: String { "viewBorderKey" }
	
	private var borderLayer: CAShapeLayer? { layer.sublayers(named: borderKey).firstMap { $0 as? CAShapeLayer } }
	
	/// The line width of the current border, or `0` when no border is drawn.
	///
	/// Setting the value updates the existing border layer only. It does not create a border.
	///
	/// - Complexity: O(s), where s is the number of sublayers, because the border layer is found by name.
	@IBInspectable var borderWidth: CGFloat {
		get { borderLayer?.lineWidth ?? 0 }
		set { borderLayer?.lineWidth = newValue }
	}
	
	/// The stroke color of the current border, or `nil` when no border is drawn.
	///
	/// Setting the value updates the existing border layer only, resolving the color against the view's `UIView.interfaceStyle`. It does not create a border.
	///
	/// - Complexity: O(s), where s is the number of sublayers, because the border layer is found by name.
	@IBInspectable var borderColor: UIColor? {
		get { borderLayer?.strokeColor?.uiColor }
		set { borderLayer?.strokeColor = newValue?.cgResolved(with: interfaceStyle) }
	}
	
	private func buildBorders(_ borders: [Border]) {
		let radius = cornerRadius
		var totalWidth: CGFloat = 0
		var previous: CGFloat = 0
		
		layer.sublayers(named: borderKey).removeAllFromSuperLayer()
		layer.sublayers?.filter(\.name == borderKey).forEach { $0.removeFromSuperlayer() }
		borders.forEach { border in
			totalWidth += border.width * 0.5
			let shape = border.shapeLayer
			let shapeFrame = bounds.insetBy(dx: totalWidth, dy: totalWidth).finite
			shape.frame = bounds
			shape.name = borderKey
			
			if let mask = layer.maskPath {
				shape.path = UIBezierPath(cgPath: mask).fit(into: mask.boundingBox.insetBy(dx: totalWidth, dy: totalWidth)).cgPath
			} else if radius > 0 {
				let corners = layer.maskedCorners.rectCorners
				let size = CGSize(squared: radius - previous - (border.width * 0.5))
				shape.path = UIBezierPath(roundedRect: shapeFrame, byRoundingCorners: corners, cornerRadii: size).cgPath
			} else {
				shape.path = UIBezierPath(rect: shapeFrame).cgPath
			}
			
			layer.addSublayer(shape)
			totalWidth += border.width * 0.5
			previous = border.width
		}
	}
	
	/// Draws one border that follows the view's current corners.
	///
	/// Any border made earlier is replaced. The border is drawn with the view's corner radius, or with the bezier mask when one is set.
	///
	/// ```swift
	/// card.make(radius: 12).make(border: UIView.Border(color: .separator, width: 1))
	/// ```
	///
	/// - Parameters:
	///   - border: The border settings.
	///   - immediately: A Boolean value indicating whether the border is drawn now. When `false`, the drawing is queued on the main queue. The default is `false`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1), since the border has one shape layer.
	/// - Important: When `immediately` is `true`, call this on the main thread. Otherwise the work is queued to the main queue, so the call can come from any thread.
	@discardableResult func make(border: Border, immediately: Bool = false) -> Self {
		guard !immediately else {
			buildBorders([border])
			return self
		}
		asyncMain { self.buildBorders([border]) }
		return self
	}
	
	/// Draws several concentric borders that follow the view's current corners.
	///
	/// The borders are stacked from the outside in. Each border's width is added to the inset of the next one, so they do not overlap.
	/// Any border made earlier is replaced. This method does not redraw the view automatically.
	///
	/// ```swift
	/// badge.make(borders: [UIView.Border(color: .systemBlue, width: 2),
	///                      UIView.Border(color: .white, width: 1)])
	/// ```
	///
	/// - Parameters:
	///   - borders: The array of concentric borders, from the outermost to the innermost.
	///   - immediately: A Boolean value indicating whether the borders are drawn now. When `false`, the drawing is queued on the main queue. The default is `false`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(b), where b is the number of borders.
	/// - Important: When `immediately` is `true`, call this on the main thread. Otherwise the work is queued to the main queue, so the call can come from any thread.
	@discardableResult func make(borders: [Border], immediately: Bool = false) -> Self {
		guard !immediately else {
			buildBorders(borders)
			return self
		}
		asyncMain { self.buildBorders(borders) }
		return self
	}
}

// MARK: - Extension - UIView Shadow

/// Adds a background shadow layer to `UIView`.
public extension UIView {
	
	private var shadowKey: String { "viewShadowKey" }

	/// A Boolean value indicating whether a shadow made by `UIView.make(shadowRadius:shadowColor:opacity:offset:cornerRadius:)` is present.
	///
	/// - Complexity: O(s), where s is the number of sublayers, because the shadow layer is found by name.
	var hasShadow: Bool { (layer.sublayers(named: shadowKey).first?.shadowOpacity ?? 0) > 0 }
	
	/// Draws a shadow behind the view, using its background color as the shadow's fill.
	///
	/// The view's background color moves to a filled shape layer, and the view's own background becomes clear.
	/// Call this method again on each redraw to resize or recolor the effect. Any earlier shadow is replaced.
	///
	/// ```swift
	/// card.make(shadowRadius: 8, shadowColor: .black, opacity: 0.15, offset: CGSize(width: 0, height: 4), cornerRadius: 16)
	/// ```
	///
	/// - Parameters:
	///   - shadowRadius: The blur radius of the shadow.
	///   - shadowColor: The shadow color. The default is `.black`.
	///   - opacity: The shadow opacity, from `0` to `1`. The default is `0.3`.
	///   - offset: The shadow offset. The default is `.zero`.
	///   - cornerRadius: The corner radius of the shadow. The default is `0`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(s), where s is the number of sublayers, because earlier shadow layers are removed.
	/// - Important: The work is queued to the main queue, so the call returns before the shadow is drawn. The effect uses extra layers, so changing the layers of the view after this call can produce unexpected results.
	@discardableResult func make(shadowRadius: CGFloat,
								 shadowColor: UIColor = .black,
								 opacity: Float = 0.3,
								 offset: CGSize = .zero,
								 cornerRadius: CGFloat = 0.0) -> Self {
		asyncMain {
			self.cornerRadius = 0
			self.layer.sublayers(named: self.shadowKey).removeAllFromSuperLayer()
			let shadow = CALayer()
			let interface = self.interfaceStyle
			
			shadow.name = self.shadowKey
			shadow.frame = self.bounds
			shadow.cornerRadius = cornerRadius
			shadow.shadowPath = self.layer.maskPath ?? UIBezierPath(roundedRect: self.bounds, cornerRadius: cornerRadius).cgPath
			shadow.shadowColor = shadowColor.cgResolved(with: interface)
			shadow.shadowOpacity = opacity
			shadow.shadowOffset = offset
			shadow.shadowRadius = shadowRadius
			
			let shape = CAShapeLayer()
			shape.name = self.shadowKey
			shape.path = shadow.shadowPath
			shape.fillColor = self.backgroundColor?.cgResolved(with: interface) ?? .clear
			
			self.backgroundColor = .clear
			self.layer.mask = nil
			self.layer.insertSublayer(shape, at: 0)
			self.layer.insertSublayer(shadow, at: 0)
			self.layer.cornerRadius = cornerRadius
		}
		return self
	}
}

// MARK: - Extension - UIView Gradient

/// Adds a background gradient layer to `UIView`.
public extension UIView {
	
	private var gradientKey: String { "viewGradientKey" }
	
	/// A Boolean value indicating whether a gradient made by `UIView.make(gradient:start:end:type:)` is present.
	///
	/// - Complexity: O(s), where s is the number of sublayers, because the gradient layer is found by name.
	var hasGradient: Bool { !layer.sublayers(named: gradientKey).isEmpty }
	
	/// Draws a gradient behind the view. Call this method again on each redraw to resize or recolor the gradient.
	///
	/// The gradient fills the view's mask path bounds, or its bounds when no mask is set. Passing an empty array removes the gradient.
	///
	/// ```swift
	/// header.make(gradient: [.systemBlue, .systemIndigo], start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1, y: 1))
	/// ```
	///
	/// - Parameters:
	///   - gradient: An array of colors. If empty, any existing gradient is removed.
	///   - start: The starting point, from `0` to `1` in each axis. The default is `(x: 0, y: 0)`.
	///   - end: The ending point, from `0` to `1` in each axis. The default is `(x: 0, y: 1)`.
	///   - type: The type of gradient. The default is `.axial`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(s + c), where s is the number of sublayers and c is the number of colors.
	/// - Important: The layers are changed immediately, so call this on the main thread. The frame update is queued to the main queue. Changing the layers of the view after this call can produce unexpected results.
	@discardableResult func make(gradient: [UIColor],
								 start: CGPoint = .init(x: 0, y: 0),
								 end: CGPoint = .init(x: 0, y: 1),
								 type: CAGradientLayerType = .axial) -> Self {
		
		layer.sublayers(named: gradientKey).removeAllFromSuperLayer()
		guard !gradient.isEmpty else { return self }
		let rect = layer.maskPath?.boundingBox ?? bounds
		let gradient = CAGradientLayer(colors: gradient, frame: rect, style: .custom(start: start, end: end, type: type))
		gradient.zPosition = -1000
		gradient.name = gradientKey
		layer.insertSublayer(gradient, at: 0)
		asyncMain { gradient.frame = self.layer.maskPath?.boundingBox ?? self.bounds }
		return self
	}
}

// MARK: - Extension - UIView Grabber

/// Adds a sheet-style grabber handle to `UIView`.
public extension UIView {
	
	private struct Keys {
		static var grabberKey: UInt8 = 1
	}
	
	private var grabber: UIView? {
		get { objc_getAssociatedObject(self, &Keys.grabberKey) as? UIView }
		set { objc_setAssociatedObject(self, &Keys.grabberKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
	}
	
	/// Adds a rounded grabber handle centered horizontally near the top of the view.
	///
	/// The first call creates the grabber. Later calls reuse it and only update its position, so a new color or size has no effect on an existing grabber.
	/// The grabber stays centered when the view resizes, because its autoresizing mask keeps the horizontal margins flexible.
	///
	/// ```swift
	/// sheet.makeGrabber(color: .systemGray3, size: CGSize(width: 40, height: 6), padding: 10)
	/// ```
	///
	/// - Parameters:
	///   - color: The color of the grabber. The default is black at 20% alpha.
	///   - size: The size of the grabber. The default is `36 × 5`.
	///   - padding: The distance from the top edge to the top of the grabber. The default is `8`.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this call on the main thread.
	@discardableResult func makeGrabber(color: UIColor = .black.withAlphaComponent(0.2),
										size: CGSize = .init(width: 36, height: 5),
										padding: CGFloat = 8) -> Self {
		let view = grabber ?? .init(frame: .init(origin: .zero, size: size), background: color)
		addSubview(view)
		view.cornerRadius = size.height * 0.5
		view.center = .init(x: bounds.midX, y: padding + size.height * 0.5)
		view.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleBottomMargin]
		grabber = view
		return self
	}
	
	/// Removes the grabber added by `UIView.makeGrabber(color:size:padding:)` from the view.
	///
	/// The grabber object is kept, so the next call to `UIView.makeGrabber(color:size:padding:)` reuses it.
	///
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this call on the main thread.
	@discardableResult func removeGrabber() -> Self {
		grabber?.removeFromSuperview()
		return self
	}
}

// MARK: - Extension - UIView Visual

/// Adds layout direction, visibility, snapshot, interface style, sizing, and embedding helpers to `UIView`.
public extension UIView {
	
	/// A Boolean value indicating whether the view's effective layout direction is right to left.
	///
	/// - Complexity: O(1).
	var isRTL: Bool { effectiveUserInterfaceLayoutDirection == .rightToLeft }
	
	/// A Boolean value indicating whether the view is inside a view hierarchy.
	///
	/// - Complexity: O(1).
	var hasSuperview: Bool { superview != nil }
	
	/// The alpha of the view, used to fade and slide its subviews in and out.
	///
	/// Setting a value changes the alpha of every subview and moves each subview vertically. The offset is a quarter of the view's height at a value of `0`, and shrinks to zero at a value of `1`.
	/// The getter returns the view's own `alpha`, not the subviews' values.
	///
	/// - Complexity: O(v), where v is the number of subviews.
	/// - Important: Changes subview transforms directly, so set it on the main thread.
	var visibility: CGFloat {
		get { alpha }
		set {
			let delta = frame.height * 0.25
			let change = delta - (newValue * delta)
			subviews.forEach {
				$0.transform = CGAffineTransform(translationX: 0, y: change)
				$0.alpha = newValue
			}
		}
	}
	
	/// A bitmap image of the view's current appearance, at the view's bounds.
	///
	/// The image is rendered with `UIGraphicsImageRenderer`, using the default format of the renderer.
	///
	/// ```swift
	/// let preview = contentView.snapshot
	/// ```
	///
	/// - Complexity: O(w × h), where w and h are the view's width and height in pixels, because every pixel is drawn.
	/// - Important: Rendering reads the view's layer, so call it on the main thread.
	var snapshot: UIImage {
		let renderer = UIGraphicsImageRenderer(bounds: bounds)
		return renderer.image { rendererContext in
			layer.render(in: rendererContext.cgContext)
		}
	}
	
	/// The interface style of the view.
	///
	/// The getter returns the style from the view's trait collection. The setter overrides the style for this view, on iOS 13 and later. On earlier systems the setter does nothing.
	///
	/// ```swift
	/// sheet.interfaceStyle = .dark
	/// ```
	///
	/// - Complexity: O(1).
	/// - Important: UIKit requires these accessors on the main thread.
	var interfaceStyle: UIUserInterfaceStyle {
		get { traitCollection.userInterfaceStyle }
		set {
			if #available(iOS 13.0, *) {
				overrideUserInterfaceStyle = newValue
			}
		}
	}
	
	/// The interface style of the key window, or `.light` when no key window exists.
	///
	/// Use this value when you need the app-wide style, not the style of a single view.
	///
	/// - Complexity: O(w), where w is the number of windows, because the key window is searched for.
	/// - Important: Reads the key window, so call it on the main thread.
	static var interfaceStyle: UIUserInterfaceStyle { UIWindow.key?.interfaceStyle ?? .light }
	
	/// Sets the view's size, keeping its origin.
	///
	/// - Parameter size: The new size.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	@discardableResult func resize(_ size: CGSize) -> Self {
		frame = .init(origin: frame.origin, size: size)
		return self
	}
	
	/// Sets the view's frame to the given rect.
	///
	/// - Parameter rect: The new rect, which sets both the origin and the size.
	/// - Returns: The same view, for chaining.
	/// - Complexity: O(1).
	@discardableResult func resize(_ rect: CGRect) -> Self {
		frame = rect
		return self
	}
	
	/// Wraps the view in a new container view and pins the view to the container's edges, or centers it.
	///
	/// When `centerX` or `centerY` is set, the view is centered on that axis with the given offset. Its edges are kept within the container's edges
	/// using the insets. Without a center value, the view is pinned to the container's edges on that axis.
	///
	/// ```swift
	/// let wrapper = label.embededInView(edges: UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16))
	/// ```
	///
	/// - Parameters:
	///   - edges: The insets between the view and its container. The default is `.zero`.
	///   - centerX: The horizontal offset from the container's center. `nil` pins the view to the leading and trailing edges.
	///   - centerY: The vertical offset from the container's center. `nil` pins the view to the top and bottom edges.
	/// - Returns: The new container view.
	/// - Complexity: O(1), since a fixed number of constraints is created.
	/// - Important: UIKit requires this call on the main thread. The view's constraints are replaced, so do not add other constraints to it at the same time.
	func embededInView(edges: UIEdgeInsets = .zero, centerX: CGFloat? = nil, centerY: CGFloat? = nil) -> UIView {
		let view = UIView(frame: .init(origin: .zero, size: frame.size))
		view.addSubview(self)
		
		if centerX != nil || centerY != nil {
			var constraints: [NSLayoutConstraint] = []
			
			if let centerX = centerX {
				constraints.append(centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: centerX))
				constraints.append(leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: edges.left))
				constraints.append(trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -edges.right))
			} else {
				constraints.append(leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: edges.left))
				constraints.append(trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -edges.right))
			}
			
			if let centerY = centerY {
				constraints.append(centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: centerY))
				constraints.append(topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: edges.top))
				constraints.append(bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -edges.bottom))
			} else {
				constraints.append(topAnchor.constraint(equalTo: view.topAnchor, constant: edges.top))
				constraints.append(bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -edges.bottom))
			}
			
			translatesAutoresizingMaskIntoConstraints = false
			view.setConstraints(constraints)
		} else {
			view.setConstraintsFitting(child: self, edges: edges)
		}
		
		return view
	}

	/// Embeds the view in a new scroll view and pins the view to the scroll view's content edges.
	///
	/// The scroll indicators are hidden. The view is pinned with `setConstraintsFitting(child:edges:)`, so the scroll view scrolls when the content is larger than its bounds.
	///
	/// ```swift
	/// let scroll = longForm.embededInScrollView(edges: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
	/// ```
	///
	/// - Parameter edges: The insets between the view and the scroll view. The default is `.zero`.
	/// - Returns: The new scroll view that contains the view.
	/// - Complexity: O(1), since a fixed number of constraints is created.
	/// - Important: UIKit requires this call on the main thread.
	func embededInScrollView(edges: UIEdgeInsets = .zero) -> UIScrollView {
		let view = UIScrollView(frame: .init(origin: .zero, size: frame.size))
		view.showsHorizontalScrollIndicator = false
		view.showsVerticalScrollIndicator = false
		view.addSubview(self)
		view.setConstraintsFitting(child: self, edges: edges)
		return view
	}

	/// Creates an empty view with an optional fixed size and background color, for use as a spacer in stacks.
	///
	/// ```swift
	/// let gap = UIView.spacer(height: 12)
	/// ```
	///
	/// - Parameters:
	///   - width: The width of the spacer. The default is no fixed width.
	///   - height: The height of the spacer. The default is no fixed height.
	///   - backgroundColor: The background color of the spacer. The default is `nil`.
	/// - Returns: A new spacer view.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this call on the main thread.
	static func spacer(width: CGFloat? = nil, height: CGFloat? = nil, backgroundColor: UIColor? = nil) -> UIView {
		let view = UIView(frame: .init(x: 0, y: 0, width: width ?? 0, height: height ?? 0))
		view.backgroundColor = backgroundColor
		view.setConstraints(width: width, height: height)
		return view
	}
}

// MARK: - Extension - UIVisualEffectView

/// Adds a blur initializer to `UIVisualEffectView`.
public extension UIVisualEffectView {
	
	/// Creates a blur view with the given frame and blur style, which resizes with its superview.
	///
	/// ```swift
	/// let blur = UIVisualEffectView(frame: view.bounds, blur: .systemMaterial)
	/// view.addSubview(blur)
	/// ```
	///
	/// - Parameters:
	///   - frame: The frame of the blur view.
	///   - blur: The blur style to use.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this initializer on the main thread.
	convenience init(frame: CGRect, blur: UIBlurEffect.Style) {
		self.init(effect: UIBlurEffect(style: blur))
		self.frame = frame
		self.autoresizingMask = [.flexibleWidth, .flexibleHeight]
	}
}
#endif
