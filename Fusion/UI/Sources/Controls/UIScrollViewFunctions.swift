//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

/// Helpers that make `UIEdgeInsets` easier to build, combine, and read for layout and right-to-left layouts.
public extension UIEdgeInsets {
	
	/// The insets with left and right swapped when the preferred locale is right-to-left.
	///
	/// In a left-to-right locale, the value is returned unchanged. Use it when a left inset should follow the reading direction.
	/// - Complexity: O(1).
	var rtlSafe: Self { Locale.preferredLocale.isRTL ? .init(top: top, left: right, bottom: bottom, right: left) : self }
	
	/// The sum of the top and bottom insets.
	/// - Complexity: O(1).
	var vertical: CGFloat { top + bottom }
	
	/// The sum of the left and right insets.
	/// - Complexity: O(1).
	var horizontal: CGFloat { left + right }
	
	/// The insets with top and bottom swapped, and left and right swapped.
	///
	/// Use it to mirror a set of insets, for example when the content is shown upside down.
	/// - Complexity: O(1).
	var flipped: UIEdgeInsets { UIEdgeInsets(top: bottom, left: right, bottom: top, right: left) }
	
	/// The insets with every component replaced by its finite value.
	///
	/// Each component is passed through `finite`. Finite values stay the same. NaN and `-infinity` become the smallest normal
	/// positive number, and `+infinity` becomes the largest finite number.
	/// - Complexity: O(1).
	var finite: UIEdgeInsets { .init(top: top.finite, left: left.finite, bottom: bottom.finite, right: right.finite) }
	
	/// Creates insets with the same value on all four sides.
	///
	/// - Parameter all: The value for the top, left, bottom, and right insets.
	/// - Complexity: O(1).
	init(all: CGFloat) { self.init(top: all, left: all, bottom: all, right: all) }
	
	/// Creates insets with a horizontal value for left and right, and a vertical value for top and bottom.
	///
	/// - Parameters:
	///   - horizontal: The value for the left and right insets. The default is `0`.
	///   - vertical: The value for the top and bottom insets. The default is `0`.
	/// - Complexity: O(1).
	init(horizontal: CGFloat = 0, vertical: CGFloat = 0) { self.init(top:vertical, left: horizontal, bottom: vertical, right: horizontal) }
	
	/// Adds two sets of insets component by component.
	///
	/// - Parameters:
	///   - lhs: The first set of insets.
	///   - rhs: The second set of insets.
	/// - Returns: The sum of the top, left, bottom, and right values.
	/// - Complexity: O(1).
	static func + (lhs: Self, rhs: Self) -> Self {
		.init(top: lhs.top + rhs.top, left: lhs.left + rhs.left, bottom: lhs.bottom + rhs.bottom, right: lhs.right + rhs.right)
	}
}

// MARK: - Extension - UIScrollView Overflow

extension UIScrollView {
	
	/// An edge indicator that shows that a scroll view has more content beyond its top or bottom edge.
	///
	/// Choose `Overflow` over a custom view when you want a standard cue at the edges of a list. Use `.line` for a thin
	/// separator and `.fade` for a soft gradient over the content. Use `.none` to hide the indicator. Assign the values with
	/// `UIScrollView.setupOverflow(top:bottom:)`.
	///
	/// ```text
	/// UIScrollView
	/// ┌────────────────────────────────┐
	/// │ ──────────── .line (top) ───── │  shown while contentOffset.y > 0
	/// │                                │
	/// │            content             │
	/// │                                │
	/// │ ░░░░░░░░░ .fade (bottom) ░░░░░░ │  shown while more content lies below
	/// │ ──────────── .line (bottom) ── │
	/// └────────────────────────────────┘
	/// ```
	///
	/// ## Usage
	///
	/// ```swift
	/// import UIKit
	/// import Fusion
	///
	/// final class FeedViewController: UIViewController {
	///     private let scrollView = UIScrollView()
	///
	///     override func viewDidLoad() {
	///         super.viewDidLoad()
	///         view.addSubview(scrollView)
	///         scrollView.setupOverflow(top: .line(), bottom: .fade(inset: 24))
	///     }
	/// }
	/// ```
	///
	/// ## Behind the scenes
	///
	/// 1. The top and bottom values are stored on the scroll view with associated objects.
	/// 2. `UIScrollView.setupOverflow(top:bottom:)` registers one key-value observer for `contentOffset`.
	/// 3. Each offset change calls `UIScrollView.updateOnScroll()`, which updates both edges with constant-time arithmetic.
	/// 4. `.line` places a 0.5-point view at the edge. It adds the view while content lies beyond the edge, and removes it otherwise.
	/// 5. `.fade` builds a four-stop gradient mask with locations and colors from the offset. It also sets the content inset and
	/// the indicator inset on that edge to `inset`.
	/// 6. Replacing the values calls the old value's clear step, which removes its line or its mask.
	///
	/// ## Thread safety
	///
	/// The values are stored on the scroll view, so use them on the main thread. The observer runs on the thread that changes
	/// `contentOffset`, which is the main thread for UIKit.
	///
	/// - Complexity: O(1) per scroll update, because the work doesn't depend on the number of items.
	/// - Important: `.fade(inset:)` changes the scroll view's `contentInset` and `indicatorInsets` on that edge. Account for
	/// the extra inset in your layout.
	/// - SeeAlso: `UIScrollView.setupOverflow(top:bottom:)`, `UIScrollView.updateOnScroll()`.
	public enum Overflow {
		
		/// No indicator is shown on this edge.
		case none
		
		/// A soft gradient mask over the edge, which fades the content out as it scrolls under the edge.
		///
		/// - Parameter inset: The extra space reserved on this edge for the fade. The default is `0`.
		case fade(inset: CGFloat = 0)
		
		/// A thin hairline view shown at this edge while content lies beyond it.
		///
		/// - Parameter view: The hairline view to add to the scroll view. The default is a 1-by-1 light gray view, which is
		/// drawn as a 0.5-point line.
		case line(view: UIView = UIView(frame: .init(x: 0, y: 0, width: 1, height: 1), background: .lightGray))
		
		func update(_ scrollView: UIScrollView, at: UIRectEdge) {
			let offset = scrollView.contentOffset.y
			let width = scrollView.bounds.width
			let safeArea = scrollView.safeAreaInsets.bottom
			let bottomY = offset + scrollView.bounds.height - safeArea
			
			switch self {
			case let .line(line):
				switch at {
				case .bottom:
					line.frame = CGRect(x: 0, y: bottomY + safeArea - 0.5, width: width, height: 0.5)
					
					if bottomY < scrollView.contentSize.height {
						scrollView.addSubview(line)
					} else {
						line.removeFromSuperview()
					}
				default:
					line.frame = CGRect(x: 0, y: offset, width: width, height: 0.5)
					
					if offset > 0 {
						scrollView.addSubview(line)
					} else {
						line.removeFromSuperview()
					}
				}
			case let .fade(inset):
				let black = CGColor.black
				let gradient = (scrollView.layer.mask?.sublayers?.first as? CAGradientLayer) ?? CAGradientLayer(variations: 4)
				let contentHeight = scrollView.contentSize.height
				let gradientLocation = Float(64.0 / contentHeight)
				let offsetLocation = Float(inset / contentHeight)
				let viewSize = scrollView.bounds.size
				let offsetY = scrollView.contentOffset.y
				var contentInset = scrollView.contentInset
				var scrollInset = scrollView.indicatorInsets
				
				gradient.frame = CGRect(origin: .zero, size: viewSize)
				
				switch at {
				case .bottom:
					let alpha: CGFloat = (offsetY - contentInset.bottom + viewSize.height >= contentHeight) ? 1 : 0
					let color = UIColor(white: 0, alpha: alpha)
					gradient.locations = [gradient.locations?[0] ?? 0,
										  gradient.locations?[1] ?? 0,
										  NSNumber(value: 1 - gradientLocation - offsetLocation),
										  NSNumber(value: 1 - offsetLocation)]
					gradient.colors = [gradient.colors?.first ?? black, black, black, color.cgResolved()]
					contentInset.bottom = inset
					scrollInset.bottom = inset
				default:
					let alpha: CGFloat = (offsetY + contentInset.top <= 0) ? 1 : 0
					let color = UIColor(white: 0, alpha: alpha)
					gradient.locations = [NSNumber(value: offsetLocation),
										  NSNumber(value: offsetLocation + gradientLocation),
										  gradient.locations?[2] ?? 0,
										  gradient.locations?[3] ?? 0]
					gradient.colors = [color.cgResolved(), black, black, gradient.colors?.last ?? black]
					contentInset.top = inset
					scrollInset.top = inset
				}

				let maskLayer = CALayer()
				maskLayer.frame = scrollView.bounds
				maskLayer.addSublayer(gradient)
				scrollView.layer.mask = maskLayer
				scrollView.contentInset = contentInset.finite
				scrollView.indicatorInsets = scrollInset.finite
			case .none:
				break
			}
		}
		
		func clear(_ scrollView: UIScrollView) {
			switch self {
			case let .line(line):
				line.removeFromSuperview()
			case .fade:
				scrollView.layer.mask = nil
			case .none:
				break
			}
		}
	}
	
// MARK: - Properties
	
	private static var topKey: UInt8 = 1
	private static var bottomKey: UInt8 = 2
	
	private var top: Overflow? {
		get { objc_getAssociatedObject(self, &Self.topKey) as? Overflow }
		set { objc_setAssociatedObject(self, &Self.topKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
	}
	
	private var bottom: Overflow? {
		get { objc_getAssociatedObject(self, &Self.bottomKey) as? Overflow }
		set { objc_setAssociatedObject(self, &Self.bottomKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
	}
	
	/// The scroll indicator insets, as one value for both directions.
	///
	/// The getter returns the sum of `verticalScrollIndicatorInsets` and `horizontalScrollIndicatorInsets`. The setter writes the
	/// same value to both properties.
	///
	/// - Complexity: O(1).
	/// - Important: Because the getter adds the two properties, reading it after setting different vertical and horizontal
	/// values doesn't return the value you set.
	public var indicatorInsets: UIEdgeInsets {
		get { verticalScrollIndicatorInsets + horizontalScrollIndicatorInsets }
		set {
			verticalScrollIndicatorInsets = newValue
			horizontalScrollIndicatorInsets = newValue
		}
	}
	
	/// The zero-based index of the page that contains the center of the visible area, for pages as wide as the bounds.
	///
	/// The value is the horizontal center of the visible area divided by the page width, truncated toward zero.
	///
	/// - Complexity: O(1).
	/// - Important: Traps when `bounds.width` is zero, because the division then gives a value that `Int` can't hold.
	public var pageAtCenter: Int { Int((contentOffset.x + (bounds.size.width * 0.5)) / bounds.size.width) }
	
// MARK: - Constructors

// MARK: - Protected Methods
	
	/// Updates the top and bottom edge indicators from the current scroll position.
	///
	/// This runs automatically on every `contentOffset` change after `UIScrollView.setupOverflow(top:bottom:)`. Call it yourself after
	/// changing the content size or insets without scrolling.
	///
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	@objc open func updateOnScroll() {
		top?.update(self, at: .top)
		bottom?.update(self, at: .bottom)
	}
	
// MARK: - Exposed Methods

	/// Sets the edge indicators for the top and bottom of the scroll view.
	///
	/// Any indicator set earlier is cleared first. The scroll view then observes its `contentOffset` so the indicators stay
	/// current. The indicators are drawn on the next scroll, or when you call `UIScrollView.updateOnScroll()`. The scroll indicators flash
	/// on the next run of the main queue.
	///
	/// - Parameters:
	///   - top: The indicator for the top edge. The default is `.line()`.
	///   - bottom: The indicator for the bottom edge. The default is `.fade()`.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread. Calling it again replaces the indicators, but it doesn't add a second observer.
	/// - SeeAlso: `UIScrollView.Overflow`, `UIScrollView.updateOnScroll()`.
	public func setupOverflow(top: Overflow = .line(), bottom: Overflow = .fade()) {
		self.top?.clear(self)
		self.bottom?.clear(self)
		self.top = top
		self.bottom = bottom
		addObserverOnce(forKeyPath: KeyPathName.scrollOffset)
		asyncMain { self.flashScrollIndicators() }
	}
	
	/// Scrolls to the top edge of the content, including the adjusted top content inset.
	///
	/// - Parameter animated: `true` to animate the scroll, `false` to jump.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	public func scrollToTop(animated: Bool) {
		let top = adjustedContentInset.top
		setContentOffset(.init(x: 0, y: -top), animated: animated)
	}
	
	/// Scrolls to the bottom edge of the content, including the content and adjusted bottom insets.
	///
	/// The method is named `scrollToBotom`, with that spelling. Keep it when you call the method.
	///
	/// - Parameter animated: `true` to animate the scroll, `false` to jump.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	public func scrollToBotom(animated: Bool) {
		let bottom = contentInset.bottom + adjustedContentInset.bottom
		setContentOffset(.init(x: 0, y: contentSize.height - bounds.height + bottom), animated: animated)
	}
	
// MARK: - Overridden Methods
	
	/// Refreshes the edge indicators whenever an observed key path changes.
	///
	/// The method ignores the key path, object, change, and context values. It calls `UIScrollView.updateOnScroll()` for every change.
	///
	/// - Parameters:
	///   - keyPath: The observed key path, which is ignored.
	///   - object: The observed object, which is ignored.
	///   - change: The change dictionary, which is ignored.
	///   - context: The observation context, which is ignored.
	/// - Complexity: O(1).
	/// - Important: Called by KVO on the thread that changed the observed value, which is the main thread for UIKit. Don't call
	/// it directly.
	open override func observeValue(forKeyPath keyPath: String?,
									of object: Any?,
									change: [NSKeyValueChangeKey : Any]?,
									context: UnsafeMutableRawPointer?) {
		updateOnScroll()
	}
}
#endif
