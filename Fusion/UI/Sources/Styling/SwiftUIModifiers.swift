//
//  Created by Diney Bomfim on 6/30/23.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

// MARK: - SwiftUI Extensions

/// A shape that rounds only the selected corners of a rectangle.
///
/// `RoundedCorner` is a SwiftUI `Shape`, so it works with `clipShape(_:)`, `background(_:)`, `overlay(_:)`, and any other API that takes a shape.
/// Choose it over `RoundedRectangle` when only some corners should be rounded, such as the top of a bottom sheet or the leading edge of a chip.
/// The corners follow `UIRectCorner`, so the same presets used in UIKit, such as `.topCorners`, work here too.
///
/// ```text
/// RoundedCorner(radius, corners)
///      |
///      v
/// path(in: rect) --> UIBezierPath(roundedRect:byRoundingCorners:cornerRadii:) --> Path
/// ```
///
/// ## Usage
///
/// ```swift
/// struct SheetHeader: View {
///     var body: some View {
///         Rectangle()
///             .fill(Color.blue.opacity(0.2))
///             .frame(height: 120)
///             .clipShape(RoundedCorner(radius: 24, corners: .topCorners))
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `path(in:)` builds a `UIBezierPath` for the rectangle, with the same radius on both axes for each selected corner.
/// 2. The `UIBezierPath` is converted to a SwiftUI `Path` through its `cgPath`.
/// 3. Corners that are not in `corners` stay square.
///
/// ## Thread safety
///
/// `RoundedCorner` is an immutable value type. SwiftUI calls `path(in:)` while it renders, on the main thread.
///
/// - Complexity: O(1), since a rounded rectangle has a fixed number of segments.
/// - Important: The default radius of `.infinity` gives a fully rounded shape. Pass a finite radius for a fixed corner size.
/// - SeeAlso: `View.roundedCorner(radius:corners:)`.
public struct RoundedCorner: Shape {
	
	/// The radius of the rounded corners, in points.
	public let radius: CGFloat
	
	/// The corners that should be rounded.
	public let corners: UIRectCorner
	
	/// Creates a rounded corner shape with the specified radius and corners.
	///
	/// - Parameters:
	///   - radius: The radius of the rounded corners. Default is `.infinity` (fully rounded).
	///   - corners: The corners that should be rounded. Default is `.allCorners`.
	/// - Complexity: O(1).
	public init(radius: CGFloat = .infinity, corners: UIRectCorner = .allCorners) {
		self.radius = radius
		self.corners = corners
	}
	
	/// Returns the path of the rectangle with the selected corners rounded.
	///
	/// The rect passed in by SwiftUI sets the bounds of the path, and the radius applies to the selected corners only.
	///
	/// - Parameter rect: The rectangle to round.
	/// - Returns: A `Path` that outlines the rounded rectangle.
	/// - Complexity: O(1).
	public func path(in rect: CGRect) -> Path {
		let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
		return Path(path.cgPath)
	}
}

private struct PressEffectStyle: ButtonStyle {
	
	var scale: CGFloat
	var opacity: Double
	var duration: Double
	var onPress: (() -> Void)?
	
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.scaleEffect(configuration.isPressed ? scale : 1.0)
			.opacity(configuration.isPressed ? opacity : 1.0)
			.animation(.easeOut(duration: duration), value: configuration.isPressed)
			.onChange(of: configuration.isPressed) { _, pressed in
				if pressed { onPress?() }
			}
	}
}

/// A view modifier that gives a view a visual press feedback, by scaling and fading it while it is pressed.
///
/// `PressEffect` turns any view into a tappable control. While the user holds the press, the view scales down and fades, and the effect animates back when the press ends.
/// Choose it over a custom `ButtonStyle` when you want the effect on a view that is not a button, and when you need separate press and release callbacks.
/// Nested `pressEffect` controls use SwiftUI `Button` exclusivity so an inner control (for example an eye toggle) does not also trigger a parent card action.
///
/// ```text
/// content --> PressEffect.body
///                 |-- isEnabled == false --> content, hit testing off
///                 |-- iOS / macOS --> Button(action: onRelease) + PressEffectStyle
///                 |                       press begins -> onPress
///                 |                       scale and opacity animate
///                 |-- tvOS --> focusable; focus begins -> onPress, ends -> onRelease
/// ```
///
/// ## Usage
///
/// ```swift
/// struct ProductCard: View {
///     let title: String
///
///     var body: some View {
///         Text(title)
///             .padding()
///             .background(.background, in: RoundedRectangle(cornerRadius: 16))
///             .pressEffect(scale: 0.97, opacity: 0.9, onRelease: {
///                 print("Card tapped")
///             })
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. When `isEnabled` is `false`, the content is returned with hit testing turned off, so no effect or callback runs.
/// 2. On iOS and macOS, the content is wrapped in a `Button` whose action calls `onRelease`. A `PressEffectStyle` scales and fades the label with `.easeOut(duration:)` while `isPressed` changes, and calls `onPress` when the press begins.
/// 3. On tvOS, the content becomes focusable. Focus scales and fades the content, and `onPress` and `onRelease` run on focus gain and loss.
///
/// ## Thread safety
///
/// `PressEffect` is a SwiftUI modifier and runs on the main actor. Its callbacks are called on the main thread, so they can update SwiftUI state directly.
///
/// - Complexity: O(1) per press, since the effect changes only the modifier's own layers.
/// - Important: The `duration` value sets the length of the `easeOut` animation on iOS and macOS. On tvOS, it is used when the focus state is reset.
/// - SeeAlso: `View.pressEffect(isEnabled:scale:opacity:duration:onPress:onRelease:)`.
public struct PressEffect: ViewModifier {
	
	@State private var isFocused: Bool = false
	
	/// Whether the press effect is enabled. When `false`, the content does not receive taps and no callbacks run.
	var isEnabled: Bool
	
	/// The scale factor to apply when pressed. Default is 0.95.
	var scale: CGFloat
	
	/// The opacity to apply when pressed. Default is 0.85.
	var opacity: Double
	
	/// The duration of the press animation, in seconds. Default is 0.1.
	var duration: Double
	
	/// Optional callback executed when the press begins.
	var onPress: (() -> Void)?
	
	/// Optional callback executed when the press ends.
	var onRelease: (() -> Void)?
	
	/// Applies the press effect to the content.
	///
	/// - Parameter content: The content to apply the effect to.
	/// - Returns: The content with the press effect, or with hit testing turned off when the effect is disabled.
	/// - Complexity: O(1).
	@ViewBuilder
	public func body(content: Content) -> some View {
		if !isEnabled {
			content
				.allowsHitTesting(false)
		} else {
#if os(tvOS)
			content
				.contentShape(Rectangle())
				.scaleEffect(isFocused ? scale : 1.0)
				.opacity(isFocused ? opacity : 1.0)
				.focusable(true)
				.onChange(of: isFocused) { _, focused in
					if focused {
						onPress?()
					} else {
						onRelease?()
					}
				}
				.onAppear {
					withAnimation(.easeOut(duration: duration)) {
						isFocused = false
					}
				}
#else
			Button(action: { onRelease?() }) {
				content
					.contentShape(Rectangle())
			}
			.buttonStyle(PressEffectStyle(scale: scale, opacity: opacity, duration: duration, onPress: onPress))
#endif
		}
	}
}

// MARK: - Swipe to Dismiss

/// A view modifier that lets the user drag a view in one direction to dismiss it.
///
/// The view follows the drag in the chosen direction only, and it is dismissed when the drag passes ``threshold`` or when the release velocity is faster than 1000 points per second.
/// Otherwise the view springs back to its place. Choose it for sheets, cards, and banners that should close with a swipe, when a close button is not enough.
///
/// ```text
/// DragGesture.onChanged --> dragAmount, clamped to the direction
///                              |
/// DragGesture.onEnded --> translation > threshold or velocity > 1000 ?
///                              |-- yes --> onDismiss
///                              |-- no  --> dragAmount = .zero
/// ```
///
/// ## Usage
///
/// ```swift
/// struct NotificationBanner: View {
///     @State private var isVisible = true
///
///     var body: some View {
///         if isVisible {
///             Text("Saved")
///                 .padding()
///                 .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
///                 .swipeToDismiss(direction: .top, threshold: 60) {
///                     isVisible = false
///                 }
///         }
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. The modifier offsets the content by `dragAmount`, a `CGSize` stored in `@State`.
/// 2. `onChanged` clamps the translation to the chosen direction, so the view cannot move the other way. `.top` and `.left` take negative values, and `.bottom`, `.right`, and any other edge take positive values.
/// 3. `onEnded` decides whether to dismiss, by comparing the translation with ``threshold`` and the velocity with 1000 points per second.
/// 4. A dismissal calls ``onDismiss``. Otherwise `dragAmount` is reset to `.zero` in an animation.
///
/// ## Thread safety
///
/// The gesture and its state run on the main actor. ``onDismiss`` is called on the main thread.
///
/// - Complexity: O(1) per gesture event.
/// - Important: The drag gesture is not added on tvOS, so the modifier only offsets the content there.
/// - SeeAlso: `View.swipeToDismiss(direction:threshold:onDismiss:)`.
public struct SwipeToDismiss: ViewModifier {
	
	@State var dragAmount: CGSize = .zero
	
	/// The direction in which the swipe gesture should be detected.
	public var direction: UIRectEdge
	
	/// The threshold distance that must be exceeded to trigger dismissal.
	public var threshold: CGFloat
	
	/// Optional callback executed when the view should be dismissed.
	public var onDismiss: Callback?
	
	/// Applies the swipe-to-dismiss gesture to the content.
	///
	/// - Parameter content: The content to drag.
	/// - Returns: The content, offset by the current drag, with the drag gesture attached on iOS and macOS.
	/// - Complexity: O(1) per gesture event.
	public func body(content: Content) -> some View {
		content
			.offset(dragAmount)
#if !os(tvOS)
			.gesture(
				DragGesture()
					.onChanged { drag in
						withAnimation {
							let translation = drag.translation
							switch direction {
							case .top:
								dragAmount = CGSize(width: 0, height: min(0, translation.height))
							case .bottom:
								dragAmount = CGSize(width: 0, height: max(0, translation.height))
							case .left:
								dragAmount = CGSize(width: min(0, translation.width), height: 0)
							case .right:
								dragAmount = CGSize(width: max(0, translation.width), height: 0)
							default:
								dragAmount = CGSize(width: 0, height: max(0, translation.height))
							}
						}
					}
					.onEnded { drag in
						withAnimation {
							let translation = drag.translation
							let velocity = drag.velocity
							var shouldDismiss = false
							
							switch direction {
							case .top:
								shouldDismiss = translation.height < -threshold || velocity.height < -1000
							case .bottom:
								shouldDismiss = translation.height > threshold || velocity.height > 1000
							case .left:
								shouldDismiss = translation.width < -threshold || velocity.width < -1000
							case .right:
								shouldDismiss = translation.width > threshold || velocity.width > 1000
							default:
								shouldDismiss = translation.height > threshold || velocity.height > 1000
							}
							
							if shouldDismiss {
								onDismiss?()
							} else {
								dragAmount = .zero
							}
						}
					}
			)
#endif
	}
}

// MARK: - Swipe Back

#if os(iOS)
private final class SwipeBackView: UIView {
	
	private weak var pushedController: UIViewController?
	
	var isSwipeBackAllowed: Bool = true {
		didSet {
			guard oldValue != isSwipeBackAllowed else { return }
			pushedController?.isSwipeBackEnabled = isSwipeBackAllowed
		}
	}
	
	override func didMoveToWindow() {
		super.didMoveToWindow()
		
		guard window != nil else {
			pushedController?.isSwipeBackEnabled = true
			return
		}
		
		let host = sequence(first: self as UIResponder, next: \.next).first { $0 is UIViewController } as? UIViewController
		pushedController = host.flatMap { sequence(first: $0, next: \.parent).first { $0.parent is UINavigationController } }
		pushedController?.isSwipeBackEnabled = isSwipeBackAllowed
	}
}

private struct SwipeBackBridge: UIViewRepresentable {
	
	let isEnabled: Bool
	
	func makeUIView(context: Context) -> SwipeBackView {
		let view = SwipeBackView()
		view.isUserInteractionEnabled = false
		view.isHidden = true
		return view
	}
	
	func updateUIView(_ view: SwipeBackView, context: Context) {
		view.isSwipeBackAllowed = isEnabled
	}
}
#endif

/// A view modifier that resigns the first responder when the user taps the view.
///
/// It is used to dismiss the keyboard when the user taps outside of text fields.
struct TapToResignResponderModifier: ViewModifier {
	
	func body(content: Content) -> some View {
		content
#if !os(tvOS)
			.contentShape(Rectangle())
			.onTapGesture {
				UIApplication.main?.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
			}
#endif
	}
}

public extension View {
	
	/// Applies a press effect to the view with customizable scale, opacity, and callbacks.
	///
	/// ```swift
	/// struct FavoriteButton: View {
	///     var body: some View {
	///         Image(systemName: "heart.fill")
	///             .pressEffect(scale: 0.9, onPress: { print("Pressed") }, onRelease: { print("Released") })
	///     }
	/// }
	/// ```
	///
	/// - Parameters:
	///   - isEnabled: Whether the press effect is enabled. Default is true.
	///   - scale: The scale factor to apply when pressed. Default is 0.95.
	///   - opacity: The opacity to apply when pressed. Default is 0.85.
	///   - duration: The duration of the animation, in seconds. Default is 0.1.
	///   - onPress: Optional callback executed when the press begins.
	///   - onRelease: Optional callback executed when the press ends.
	/// - Returns: A modified view with press effect applied.
	/// - Complexity: O(1).
	func pressEffect(isEnabled: Bool = true,
					 scale: CGFloat = 0.95,
					 opacity: Double = 0.85,
					 duration: Double = 0.1,
					 onPress: Callback? = nil,
					 onRelease: Callback? = nil) -> some View {
		modifier(PressEffect(isEnabled: isEnabled, scale: scale, opacity: opacity, duration: duration, onPress: onPress, onRelease: onRelease))
	}
	
	/// Applies a press effect to the view with customizable scale, opacity, and a release callback.
	///
	/// This overload is the same as `View.pressEffect(isEnabled:scale:opacity:duration:onPress:onRelease:)`, without an `onPress` callback.
	///
	/// - Parameters:
	///   - isEnabled: Whether the press effect is enabled. Default is true.
	///   - scale: The scale factor to apply when pressed. Default is 0.95.
	///   - opacity: The opacity to apply when pressed. Default is 0.85.
	///   - duration: The duration of the animation, in seconds. Default is 0.1.
	///   - onRelease: Optional callback executed when the press ends.
	/// - Returns: A modified view with press effect applied.
	/// - Complexity: O(1).
	func pressEffect(isEnabled: Bool = true,
					 scale: CGFloat = 0.95,
					 opacity: Double = 0.85,
					 duration: Double = 0.1,
					 onRelease: Callback?) -> some View {
		modifier(PressEffect(isEnabled: isEnabled, scale: scale, opacity: opacity, duration: duration, onPress: nil, onRelease: onRelease))
	}
	
	/// Enables swipe-to-dismiss functionality for the view.
	///
	/// ```swift
	/// struct UndoBanner: View {
	///     @State private var isShowing = true
	///
	///     var body: some View {
	///         if isShowing {
	///             Text("Undo sent")
	///                 .padding()
	///                 .swipeToDismiss(direction: .bottom, threshold: 80) { isShowing = false }
	///         }
	///     }
	/// }
	/// ```
	///
	/// - Parameters:
	///   - direction: The direction in which the swipe gesture should be detected. Default is `.bottom`.
	///   - threshold: The threshold distance that must be exceeded to trigger dismissal. Default is 100.
	///   - onDismiss: Optional callback executed when the view should be dismissed.
	/// - Returns: A modified view with swipe-to-dismiss functionality.
	/// - Complexity: O(1) per gesture event.
	func swipeToDismiss(direction: UIRectEdge = .bottom, threshold: CGFloat = 100, onDismiss: Callback? = nil) -> some View {
		modifier(SwipeToDismiss(direction: direction, threshold: threshold, onDismiss: onDismiss))
	}
	
#if os(iOS)
	/// Blocks the interactive swipe-back gesture of the pushed screen that hosts this view.
	///
	/// The state follows `isDisabled` on every update, so it can block the gesture for a whole screen or just
	/// for a moment (while submitting, for example). Nothing has to be restored, the state is discarded with the screen.
	///
	/// The bridge is a zero-sized, hidden view. It finds the `UINavigationController` child that holds the screen and sets its `isSwipeBackEnabled`.
	/// When the bridge leaves the window, the gesture is enabled again.
	///
	/// - Parameter isDisabled: Defines if the swipe back is blocked. Default is `true`.
	/// - Returns: A modified view that controls the swipe back of its screen.
	/// - Complexity: O(d), where d is the depth of the view hierarchy, because the bridge searches its ancestors for the pushed controller.
	/// - Important: Works only for screens pushed onto a `UINavigationController`. The bridge updates the navigation controller on the main thread, as SwiftUI does for every view update.
	func disableSwipeBack(_ isDisabled: Bool = true) -> some View {
		background(SwipeBackBridge(isEnabled: !isDisabled).frame(width: 0, height: 0))
	}
#endif
	
	/// Enables tap-to-dismiss functionality for the first responder.
	///
	/// When the user taps anywhere on the view, it will automatically resign the current
	/// first responder, which is commonly used to dismiss the keyboard when tapping
	/// outside of text fields or other input elements.
	///
	/// ```swift
	/// struct ProfileForm: View {
	///     @State private var name = ""
	///
	///     var body: some View {
	///         Form {
	///             TextField("Name", text: $name)
	///         }
	///         .tapToResignResponder()
	///     }
	/// }
	/// ```
	///
	/// - Returns: A modified view with tap-to-dismiss functionality.
	/// - Complexity: O(1) per tap.
	/// - Important: The tap gesture is not added on tvOS.
	func tapToResignResponder() -> some View {
		modifier(TapToResignResponderModifier())
	}
	
	/// Applies smooth animated transitions to text content.
	///
	/// This modifier automatically detects numeric values within the text and animates them
	/// when the source text changes. It preserves text formatting and attributes while
	/// animating the value with the given ``TextAnimationStyle``.
	///
	/// ```swift
	/// struct BalanceView: View {
	///     let total: String
	///
	///     var body: some View {
	///         Text(verbatim: "")
	///             .textTransition(total, style: .counting)
	///     }
	/// }
	/// ```
	///
	/// - Parameters:
	///   - text: The text content to display and animate.
	///   - style: The animation style applied to the numeric portion. Default is `.counting`.
	///   - duration: The duration of the animation when transitioning between values. Default is `Constant.duration`.
	///   - animationCurve: The easing curve used for the animation. Default is `.smoothOut`.
	///   - fps: The frames per second rate for the frame based styles. Default is `60.0`.
	///   - throttle: The minimum time, in seconds, between the starts of two animations. Changes inside the window are merged and only the latest value animates. Default is `0.3`. Pass `0` or less to animate every change.
	/// - Returns: A modified view with animated text transitions.
	/// - Complexity: O(n) per text update, where n is the number of characters, because the attributed text is rebuilt for each frame.
	func textTransition(_ text: TextConvertible,
						style: TextAnimationStyle = .counting,
						duration: Double = Constant.duration,
						animationCurve: Ease = .smoothOut,
						fps: FPoint = 60.0,
						throttle: TimeInterval = 0.3) -> some View {
		modifier(TextUpdateModifier(sourceText: text, style: style, duration: duration, ease: animationCurve, fps: fps, throttle: throttle))
	}
	
	/// Applies rounded corners to specific corners of the view.
	///
	/// This modifier allows you to round only selected corners of a view rather than all corners,
	/// providing more flexible corner radius customization. The shape is clipped to the rounded
	/// rectangle, ensuring content respects the corner radius boundaries.
	///
	/// ```swift
	/// Image("cover")
	///     .roundedCorner(radius: 20, corners: .topCorners)
	/// ```
	///
	/// - Parameters:
	///   - radius: The radius of the rounded corners. Use `.infinity` for fully rounded corners.
	///   - corners: The corners that should be rounded. Default is `.allCorners`.
	/// - Returns: A modified view with rounded corners applied to the specified corners.
	/// - Complexity: O(1), since the clip shape has a fixed number of segments.
	func roundedCorner(radius: CGFloat, corners: UIRectCorner = .allCorners) -> some View {
		clipShape(RoundedCorner(radius: radius, corners: corners))
	}
}

public extension TextConvertible {
	
	/// Creates an animated text view with smooth transitions.
	///
	/// This convenience method applies animated text transitions to the current text content.
	/// It automatically detects numeric values within the text and animates them when
	/// the content changes, using the given ``TextAnimationStyle``.
	///
	/// ```swift
	/// let amount = "Total: 42.00 USD".textAnimated(style: .counting)
	/// ```
	///
	/// - Parameters:
	///   - style: The animation style applied to the numeric portion. Default is `.counting`.
	///   - duration: The duration of the animation when transitioning between values. Default is `Constant.duration`.
	///   - animationCurve: The easing curve used for the animation. Default is `.smoothOut`.
	///   - fps: The frames per second rate for the frame based styles. Default is `60.0`.
	///   - throttle: The minimum time, in seconds, between the starts of two animations. Changes inside the window are merged and only the latest value animates. Default is `0.3`. Pass `0` or less to animate every change.
	/// - Returns: A view with animated text transitions applied.
	/// - Complexity: O(n) per text update, where n is the number of characters.
	func textAnimated(style: TextAnimationStyle = .counting,
					  duration: Double = Constant.duration,
					  animationCurve: Ease = .smoothOut,
					  fps: FPoint = 60.0,
					  throttle: TimeInterval = 0.3) -> some View {
		Text(verbatim: "").textTransition(self, style: style, duration: duration, animationCurve: animationCurve, fps: fps, throttle: throttle)
	}
}
#endif
