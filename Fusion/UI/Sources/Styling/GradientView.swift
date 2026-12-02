//
//  Created by Diney Bomfim on 7/26/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Type -

/// A view that draws a gradient behind its content and redraws it when its size or interface style changes.
///
/// `GradientView` wraps `UIView.make(gradient:start:end:type:)` in a view you can add to any hierarchy. Choose it over creating a `CAGradientLayer` yourself
/// when the gradient must follow the view's bounds, rotate with the interface style, or be changed later through properties. Setting ``colors``, ``start``, ``end``, or ``type`` redraws the gradient at once.
/// On layout, the view redraws only when its gradient rect or its interface style has changed since the last build.
///
/// ```text
/// colors / start / end / type  --didSet-->  buildUI()
///                                              |
///                                              v
///                                  make(gradient:start:end:type:)
///                                              |
/// layoutSubviews()  --rect or style changed--> buildUI()
/// ```
///
/// ## Usage
///
/// ```swift
/// let background = GradientView(colors: [.systemBlue, .systemIndigo])
/// background.start = CGPoint(x: 0, y: 0)
/// background.end = CGPoint(x: 1, y: 1)
/// background.frame = card.bounds
/// background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
/// card.insertSubview(background, at: 0)
/// ```
///
/// ## Behind the scenes
///
/// 1. Each of the four observed properties calls `buildUI()` in its `didSet`, so every change redraws the gradient immediately.
/// 2. `buildUI()` records the gradient rect and the interface style it used, then calls `UIView.make(gradient:start:end:type:)`.
/// 3. `make(gradient:start:end:type:)` removes the previous gradient layer and inserts a new `CAGradientLayer` at index `0`, with z-position `-1000`.
/// 4. `layoutSubviews()` compares the current gradient rect and interface style with the recorded values and rebuilds only when either has changed.
///
/// ## Thread safety
///
/// `GradientView` is a `UIView`, so its properties and drawing must be used on the main thread. The class holds no locks.
/// The layer work is done synchronously on the calling thread, and only the final frame update is queued to the main queue.
///
/// - Complexity: O(c) per redraw, where c is the number of colors, because the colors are resolved into the new layer. Each property change triggers one redraw.
/// - Important: `colors`, `start`, `end`, and `type` redraw even when the new value equals the old one. Set several properties in a row only when you need to, because each assignment rebuilds the gradient.
/// - SeeAlso: `UIView.make(gradient:start:end:type:)`, `UIView.hasGradient`.
open class GradientView : UIView {

// MARK: - Properties
	
	/// The colors of the gradient, in order. Setting the value redraws the gradient, and an empty array removes it.
	open var colors: [UIColor] = [] { didSet { buildUI() } }
	
	/// The starting point of the gradient, in the unit coordinate space of the gradient rect, from `0` to `1` in each axis. The default is `(x: 0, y: 0)`.
	open var start: CGPoint = .init(x: 0, y: 0) { didSet { buildUI() } }
	
	/// The ending point of the gradient, in the unit coordinate space of the gradient rect, from `0` to `1` in each axis. The default is `(x: 0, y: 1)`.
	open var end: CGPoint = .init(x: 0, y: 1) { didSet { buildUI() } }
	
	/// The type of the gradient, such as `.axial` or `.radial`. The default is `.axial`.
	open var type: CAGradientLayerType = .axial { didSet { buildUI() } }
	
	private var builtRect: CGRect?
	private var builtStyle: UIUserInterfaceStyle?
	
	private var gradientRect: CGRect { layer.maskPath?.boundingBox ?? bounds }

// MARK: - Constructors

	/// Creates a gradient view with the given colors and the default start, end, and type.
	///
	/// ```swift
	/// let overlay = GradientView(colors: [.clear, .black.withAlphaComponent(0.6)])
	/// ```
	///
	/// - Parameter colors: The colors of the gradient, in order. The default is an empty array, which draws nothing.
	/// - Complexity: O(c), where c is the number of colors, because the gradient is drawn once during initialization.
	/// - Important: UIKit requires this initializer on the main thread.
	public convenience init(colors: [UIColor] = []) {
		self.init(frame: .zero)
		self.colors = colors
	}
	
// MARK: - Protected Methods

	private func buildUI() {
		builtRect = gradientRect
		builtStyle = traitCollection.userInterfaceStyle
		make(gradient: colors, start: start, end: end, type: type)
	}
	
// MARK: - Exposed Methods

// MARK: - Overridden Methods
	
	/// Redraws the gradient when the gradient rect or the interface style has changed since the last build.
	///
	/// Calls `super` first, so the subviews are laid out before the gradient is checked.
	///
	/// - Complexity: O(1) when nothing changed. Otherwise O(c), where c is the number of colors.
	/// - Important: UIKit calls this on the main thread.
	open override func layoutSubviews() {
		super.layoutSubviews()
		guard builtRect != gradientRect || builtStyle != traitCollection.userInterfaceStyle else { return }
		buildUI()
	}
}
#endif
