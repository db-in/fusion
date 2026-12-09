//
//  Created by Diney Bomfim.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

// MARK: - Type - TextAnimationStyle

/// The animation used to change the numeric part of a text.
///
/// Each style decides how the old number turns into the new one. Use `counting` when the user should see every value on the way, such as a balance or a score. Use `numericText` for a quick morph with the least work, `odometer` for a mechanical roll, `scramble` for a reveal that settles digit by digit, and `wave` for a ripple on iOS 18 and later. Pass a style to `View.textTransition(_:style:duration:animationCurve:fps:throttle:)` or `TextConvertible.textAnimated(style:duration:animationCurve:fps:throttle:)`.
///
/// ```text
///  "Score 1,250 pts" changes to "Score 1,300 pts"
///          │
///          ▼
///  segments: prefix "Score " │ number "1,250" │ suffix " pts"
///          │
///          ▼
///  style ─┬─ counting ───── Tween steps the value, and the number is rebuilt on change
///         ├─ numericText ── contentTransition(.numericText) morphs the digits
///         ├─ odometer ──── each digit rolls in its own column
///         ├─ scramble ──── random digits settle from left to right
///         └─ wave ──────── glyphs ripple with a sine offset (iOS 18+, else numericText)
/// ```
///
/// ## Usage
///
/// ```swift
/// import SwiftUI
/// import Fusion
///
/// struct ScoreView: View {
///     let text: String
///
///     var body: some View {
///         text.textAnimated(style: .odometer(stagger: 0.05), duration: 0.6, animationCurve: .backOut)
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `counting` drives a ``Tween`` that writes a `value` key on each frame. The modifier formats that value with the same number of decimals as the source.
/// 2. `numericText` passes the new value to `contentTransition(.numericText(value:))`, and SwiftUI does the morph.
/// 3. `odometer` builds one column per digit from ten precomputed digit strings. Each column is offset by its digit, and its animation is delayed by the position of its character.
/// 4. `scramble` drives a ``Tween`` on the `progress` key. Each frame seeds a random generator with the progress, so the scrambled digits are repeatable.
/// 5. `wave` animates a cycle value that the renderer reads. The renderer offsets each glyph with a sine curve.
/// 6. Every style except `counting` and `scramble` animates with `Ease.animation(duration:)`.
///
/// ## Thread safety
///
/// The enum is an immutable value type. The views and the tweens that it drives run on the main thread, and tween frames reach the modifier on the main thread through `DispatchQueue.asyncMainIfNeeded(_:)`.
///
/// ## Performance
///
/// No baseline benchmark in `Benchmarks/Baselines/2.1.1-M4Pro.md` measures a text animation style, so this section quotes no measured numbers. The frame budget from PERFORMANCE.md is 5 µs per frame.
///
/// - `counting` skips the rebuild on frames whose digits do not change.
/// - `scramble` rebuilds the text on every frame, so it is the most expensive style per frame.
/// - `numericText` does no per-frame work in the modifier.
/// - `odometer` creates one view per digit, and each view holds ten strings.
/// - `wave` calls `sin` once per glyph on each frame.
///
/// - Complexity: O(1) to choose a style. Per frame, `odometer` and `wave` cost O(*d*), where *d* is the length of the number. `counting` and `scramble` rebuild the text, which is O(*L*), where *L* is the length of the source text.
/// - Important: `wave` requires iOS 18, tvOS 18, or visionOS 2. Other platforms draw it as `numericText`.
/// - Important: Only the first number in the text is animated.
/// - Important: The default style of `View.textTransition(_:style:duration:animationCurve:fps:throttle:)` and `TextConvertible.textAnimated(style:duration:animationCurve:fps:throttle:)` is `counting`.
/// - SeeAlso: ``TextUpdateModifier``, ``Ease``, ``Tween``.
public enum TextAnimationStyle {
	
	/// Counts from the old value to the new value, frame by frame, using a ``Tween``.
	///
	/// The number steps through every value between the old one and the new one. The text is rebuilt only on frames whose digits change. Use it for balances, counters, and scores.
	case counting
	
	/// Uses SwiftUI's `contentTransition(.numericText)` so that digits morph toward the new value.
	///
	/// The modifier does no per-frame work. The morph is drawn by SwiftUI, so this is the cheapest style.
	case numericText
	
	/// Rolls every digit vertically like a mechanical counter.
	///
	/// Each digit is a vertical strip of the ten digits, and the strip scrolls to the new digit. The strips animate one after another from the trailing end.
	///
	/// - Parameter stagger: The delay, in seconds, added for each character position, starting from the trailing character. Separators such as `,` and `.` take a position too, so they add a step as well.
	case odometer(stagger: Double = 0.04)
	
	/// Shuffles the digits randomly and settles them from leading to trailing on the new value.
	///
	/// Digits on the left settle first. Digits on the right are random until the progress reaches them.
	case scramble
	
	/// Ripples the characters of the new value in a wave. Requires iOS 18, falling back to ``numericText`` otherwise.
	///
	/// - Parameter amplitude: The maximum vertical offset of each glyph, in points.
	case wave(amplitude: CGFloat = 6)
}

// MARK: - Extension - Ease

/// Maps each easing curve to the SwiftUI animation that approximates it, for the styles that use SwiftUI animations.
public extension Ease {
	
	/// Creates the SwiftUI `Animation` that best approximates this easing curve.
	///
	/// `linear` maps to `.linear`. The quadratic, quartic, and back curves map to cubic Bézier timing curves that approximate their shape. The elastic curves map to a spring with a bounce of `0.6`, and the bounce curves map to a spring with a bounce of `0.35`. `Ease.custom(_:)` falls back to `.easeOut`.
	///
	/// The result is an approximation. SwiftUI runs the animation itself, so its values differ from those of `Ease.calculate(_:_:_:_:)`.
	///
	/// - Parameter duration: The duration of the animation, in seconds.
	/// - Returns: A SwiftUI `Animation`.
	/// - Complexity: O(1).
	func animation(duration: Double) -> Animation {
		switch self {
		case .linear:
			return .linear(duration: duration)
		case .smoothIn:
			return .timingCurve(0.55, 0.085, 0.68, 0.53, duration: duration)
		case .smoothOut:
			return .timingCurve(0.25, 0.46, 0.45, 0.94, duration: duration)
		case .smoothInOut:
			return .timingCurve(0.455, 0.03, 0.515, 0.955, duration: duration)
		case .strongIn:
			return .timingCurve(0.755, 0.05, 0.855, 0.06, duration: duration)
		case .strongOut:
			return .timingCurve(0.23, 1, 0.32, 1, duration: duration)
		case .strongInOut:
			return .timingCurve(0.86, 0, 0.07, 1, duration: duration)
		case .backIn:
			return .timingCurve(0.6, -0.28, 0.735, 0.045, duration: duration)
		case .backOut:
			return .timingCurve(0.175, 0.885, 0.32, 1.275, duration: duration)
		case .backInOut:
			return .timingCurve(0.68, -0.55, 0.265, 1.55, duration: duration)
		case .elasticIn, .elasticOut, .elasticInOut:
			return .spring(duration: duration, bounce: 0.6)
		case .bounceIn, .bounceOut, .bounceInOut:
			return .spring(duration: duration, bounce: 0.35)
		case .custom:
			return .easeOut(duration: duration)
		}
	}
}
#endif
