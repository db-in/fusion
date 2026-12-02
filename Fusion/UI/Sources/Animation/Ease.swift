//  
//  Created by Diney Bomfim on 5/1/23.
//

import Foundation

// MARK: - Definitions -

private extension Constant {
	
	static let tween_0_36: FPoint = 0.363636
	static let tween_0_54: FPoint = 0.545454
	static let tween_0_72: FPoint = 0.727272
	static let tween_0_81: FPoint = 0.818181
	static let tween_0_90: FPoint = 0.909090
	static let tween_0_95: FPoint = 0.954545
	static let tween_1_65: FPoint = 1.656565
	static let tween_3_23: FPoint = 3.232323
	static let tween_7_56: FPoint = 7.562525
}

/// Pure implementations of the built-in curves. Each takes progress in `0...1` and returns eased progress.
private struct EaseFunction {
	
	static func linear(_ value: FPoint) -> FPoint { value }
	
	static func smoothIn(_ value: FPoint) -> FPoint { value * value * value * value }
	
	static func smoothOut(_ value: FPoint) -> FPoint {
		let delta = value - 1.0
		return delta * delta * delta * (1 - value) + 1.0
	}
	
	static func smoothInOut(_ value: FPoint) -> FPoint {
		if value < 0.5 {
			return 8.0 * value * value * value * value
		} else {
			let delta = (value - 1.0)
			return -8.0 * delta * delta * delta * delta + 1.0
		}
	}
	
	static func strongIn(_ value: FPoint) -> FPoint { value * value }
	
	static func strongOut(_ value: FPoint) -> FPoint { 1.0 - strongIn(1.0 - value) }
	
	static func strongInOut(_ value: FPoint) -> FPoint {
		if value < 0.5 {
			return 0.5 * strongIn(value * 2.0)
		} else {
			return 0.5 * strongOut(value * 2.0 - 1.0) + 0.5
		}
	}
	
	static func elasticIn(_ value: FPoint) -> FPoint {
		guard value != 0.0 && value != 1.0 else { return value }
		return sin(13 * Constant.pi / 2 * value) * pow(2, 10 * (value - 1))
	}
	
	static func elasticOut(_ value: FPoint) -> FPoint {
		guard value != 0.0 && value != 1.0 else { return value }
		return sin(-13 * Constant.pi / 2 * (value + 1)) * pow(2, -10 * value) + 1
	}
	
	static func elasticInOut(_ value: FPoint) -> FPoint {
		guard value != 0.0 && value != 1.0 else { return value }
		if value < 0.5 {
			return 0.5 * elasticIn(value * 2.0)
		} else {
			return 0.5 * elasticOut(value * 2.0 - 1.0) + 0.5
		}
	}
	
	static func bounceIn(_ value: FPoint) -> FPoint { 1.0 - bounceOut(1.0 - value) }
	
	static func bounceOut(_ value: FPoint) -> FPoint {
		guard value != 0.0 && value != 1.0 else { return value }
		var t = value
		
		if t < Constant.tween_0_36 {
			return Constant.tween_7_56 * t * t
		} else if t < Constant.tween_0_72 {
			t -= Constant.tween_0_54
			return Constant.tween_7_56 * t * t + Constant.tween_0_72
		} else if t < Constant.tween_0_90 {
			t -= Constant.tween_0_81
			return Constant.tween_7_56 * t * t + Constant.tween_0_95
		}
		
		t -= Constant.tween_0_95
		return Constant.tween_7_56 * t * t + Constant.tween_0_95
	}
	
	static func bounceInOut(_ value: FPoint) -> FPoint {
		if value < 0.5 {
			return 0.5 * bounceIn(value * 2.0)
		} else {
			return 0.5 * bounceOut(value * 2.0 - 1.0) + 0.5
		}
	}
	
	static func backIn(_ value: FPoint) -> FPoint {
		let t = value
		return t * t * ((Constant.tween_1_65 + 1.0) * t - Constant.tween_1_65)
	}
	
	static func backOut(_ value: FPoint) -> FPoint {
		let t = value - 1.0
		return (t * t * ((Constant.tween_1_65 + 1.0) * t + Constant.tween_1_65) + 1.0)
	}
	
	static func backInOut(_ value: FPoint) -> FPoint {
		var t = value / 0.5
		if t < 1.0 {
			return 0.5 * (t * t * ((Constant.tween_3_23 + 1.0) * t - Constant.tween_3_23))
		}
		t -= 2.0
		return 0.5 * (t * t * ((Constant.tween_3_23 + 1.0) * t + Constant.tween_3_23) + 2.0)
	}
}

/// The signature of an easing function. It maps progress from `0` to `1` to eased progress.
///
/// The built-in curves return `0` at `0` and `1` at `1`. The back and elastic curves overshoot in between.
public typealias Easing = (_ value: FPoint) -> FPoint

// MARK: - Type -

/// A set of easing curves that map linear progress to eased progress.
///
/// An easing curve decides how a value moves over time: a linear curve moves at a constant speed, while `strongOut` moves quickly and then settles. Set it as the ``Tween/Option/ease`` of a ``Tween``, or call ``calculate(_:_:_:_:)`` to compute a value yourself. Choose a built-in curve for common motion. Use ``custom(_:)`` only for a curve that the built-in set cannot express.
///
/// Curve plot over progress `t` from 0 to 1 (`.` linear, `*` strongOut, `o` backOut):
///
/// ```text
///  1.1 |                   o o o o o o o
///  1.0 |               o o               o o o o o
///  0.9 |             o             * * *   . .
///  0.8 |           o         * * *     . .
///  0.7 |         o         *       . .
///  0.6 |       o       * *     . .
///  0.5 |             *     . .
///  0.4 |     o   * *   . .
///  0.3 |       *   . .
///  0.2 |   o * . .
///  0.1 |   * .
///  0.0 | o
///      +-----------------------------------------
///        0                  0.5                  1   t
/// ```
///
/// ## Usage
///
/// ```swift
/// import Fusion
///
/// let halfway = Ease.strongOut.calculate(0, 200, 0.5, 1.0)
/// let overshoot = Ease.backOut.calculate(100, 300, 0.25)
/// let samples = Ease.allCases.map { $0.calculate(0, 1, 0.5) }
/// ```
///
/// ## Behind the scenes
///
/// 1. Each built-in case maps to a static function in a private namespace. ``easingFunction`` returns that function as an ``Easing`` closure.
/// 2. `calculate(begin, change, percentage)` returns `change * f(percentage) + begin`. The percentage is not clamped.
/// 3. `calculate(begin, change, time, duration)` divides `time` by `duration` and calls the three-argument form.
/// 4. ``reversed`` swaps each in and out pair, and returns the same curve for the rest.
/// 5. ``allCases`` is a static array of the 16 built-in curves. It excludes ``custom(_:)``.
///
/// ## Thread safety
///
/// `Ease` is a value type, and the built-in curves are pure arithmetic with no shared state. Every method is safe to call from any thread. A custom closure must be thread-safe if you call it from more than one thread.
///
/// ## Performance
///
/// The committed baseline measures one `Ease.calculate` call per iteration across all built-in curves (`testEaseCalculate`): about 6 ns on macOS and 8 ns on iOS. A tween makes one call per animated key on each frame it updates, which is far inside the 5 µs per-frame budget (PERFORMANCE.md). Elastic curves call `sin` and `pow`, so they cost more than the polynomial curves.
///
/// - Complexity: O(1) per call. `allCases` is a stored array, so reading it is O(1), and iterating it is O(16).
/// - Important: `.custom` never compares equal to any value, including itself, because `==` has no case for it.
/// - Important: Values of `percentage` outside `0...1` are not clamped, so the curve is extrapolated. The back and elastic curves leave `0...1` by design.
/// - Important: `calculate(_:_:_:_:)` with a `duration` of zero divides by zero, so the progress is infinite or not a number and the result is not a usable value.
/// - SeeAlso: ``Tween``, ``calculate(_:_:_:_:)``, ``reversed``, ``Easing``.
public enum Ease : Equatable, CaseIterable {
	
	/// A straight line. The value moves at a constant speed.
	///
	/// `f(t) = t`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.250 | 0.500 | 0.750 | 1.000 |
	case linear
	
	/// Quartic ease-in. The value starts slowly and accelerates.
	///
	/// `f(t) = t⁴`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.004 | 0.062 | 0.316 | 1.000 |
	case smoothIn
	
	/// Quartic ease-out. The value starts fast and decelerates.
	///
	/// `f(t) = 1 − (1 − t)⁴`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.684 | 0.938 | 0.996 | 1.000 |
	case smoothOut
	
	/// Quartic ease-in-out. The value accelerates in the first half and decelerates in the second.
	///
	/// `f(t) = 8t⁴` for `t < 0.5`, otherwise `f(t) = 1 − 8(1 − t)⁴`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.031 | 0.500 | 0.969 | 1.000 |
	case smoothInOut
	
	/// Quadratic ease-in. The value starts slowly and accelerates.
	///
	/// `f(t) = t²`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.062 | 0.250 | 0.562 | 1.000 |
	case strongIn
	
	/// Quadratic ease-out. The value starts fast and decelerates.
	///
	/// `f(t) = 1 − (1 − t)²`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.438 | 0.750 | 0.938 | 1.000 |
	case strongOut
	
	/// Quadratic ease-in-out. The value accelerates in the first half and decelerates in the second.
	///
	/// `f(t) = 2t²` for `t < 0.5`, otherwise `f(t) = 1 − 2(1 − t)²`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.125 | 0.500 | 0.875 | 1.000 |
	case strongInOut
	
	/// Elastic ease-in. The value winds up below zero, then oscillates with growing amplitude before it reaches `1`.
	///
	/// `f(t) = sin(6.5π · t) · 2^(10(t − 1))`, with `0` and `1` returned exactly at the ends. The value dips to about −0.35 near `t = 0.875`.
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | -0.005 | -0.022 | 0.068 | 1.000 |
	case elasticIn
	
	/// Elastic ease-out. The value overshoots `1`, then settles with a decaying oscillation.
	///
	/// `f(t) = sin(−6.5π · (t + 1)) · 2^(−10t) + 1`, with `0` and `1` returned exactly at the ends. The value peaks at about 1.35 near `t = 0.125`.
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.932 | 1.022 | 1.005 | 1.000 |
	case elasticOut
	
	/// Elastic ease-in-out. The first half uses ``elasticIn`` and the second half uses ``elasticOut``.
	///
	/// `f(t) = ½ · elasticIn(2t)` for `t < 0.5`, otherwise `f(t) = ½ · elasticOut(2t − 1) + ½`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | -0.011 | 0.500 | 1.011 | 1.000 |
	case elasticInOut
	
	/// Bounce ease-in. The mirror image of ``bounceOut``: the value bounces near the start.
	///
	/// `f(t) = 1 − bounceOut(1 − t)`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.010 | 0.257 | 0.527 | 1.000 |
	case bounceIn
	
	/// Bounce ease-out. The value falls onto `1` in a series of shrinking bounces.
	///
	/// The curve is four quadratic segments, with breakpoints at `0.363636`, `0.727272`, and `0.909090`. The segments do not join, so the value jumps at each breakpoint: it drops from `1.000` to `0.977` at `t ≈ 0.364`, rises from `0.977` to `1.017` at `t ≈ 0.727`, and drops from `1.017` to `0.970` at `t ≈ 0.909`. It stays near `0.97` before it jumps to `1` at `t = 1`.
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.473 | 0.743 | 0.990 | 1.000 |
	case bounceOut
	
	/// Bounce ease-in-out. The first half uses ``bounceIn`` and the second half uses ``bounceOut``.
	///
	/// `f(t) = ½ · bounceIn(2t)` for `t < 0.5`, otherwise `f(t) = ½ · bounceOut(2t − 1) + ½`
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.129 | 0.500 | 0.871 | 1.000 |
	case bounceInOut
	
	/// Back ease-in. The value pulls back below zero before it moves forward.
	///
	/// `f(t) = t² · (2.656565 · t − 1.656565)`. The value dips to about −0.09 around `t = 0.375`.
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | -0.062 | -0.082 | 0.189 | 1.000 |
	case backIn
	
	/// Back ease-out. The value overshoots `1` and then comes back to it.
	///
	/// `f(t) = (t − 1)² · (2.656565 · (t − 1) + 1.656565) + 1`. The value peaks at about 1.09 around `t = 0.625`.
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | 0.811 | 1.082 | 1.062 | 1.000 |
	case backOut
	
	/// Back ease-in-out. The value pulls back below zero at the start and overshoots `1` at the end.
	///
	/// The curve uses the constant `3.232323`, and it ranges from about −0.14 to 1.14.
	///
	/// | t | 0 | 0.25 | 0.5 | 0.75 | 1 |
	/// |---|---|---|---|---|---|
	/// | f(t) | 0.000 | -0.140 | 0.500 | 1.140 | 1.000 |
	case backInOut
	
	/// A curve supplied by the caller. The closure receives progress and returns the eased progress.
	///
	/// No sample table is shown, because the output is whatever the closure returns. Custom curves never compare equal. The following curve is smoothstep:
	///
	/// ```swift
	/// let smooth = Ease.custom { t in t * t * (3 - 2 * t) }
	/// ```
	case custom(Easing)
	
	/// The easing function of this curve, as a closure that maps progress to eased progress.
	///
	/// For ``custom(_:)``, this is the closure you supplied. For the built-in curves, it is the matching private function.
	///
	/// - Complexity: O(1).
	public var easingFunction: Easing {
		switch self {
		case .linear:
			return EaseFunction.linear
		case .smoothIn:
			return EaseFunction.smoothIn
		case .smoothOut:
			return EaseFunction.smoothOut
		case .smoothInOut:
			return EaseFunction.smoothInOut
		case .strongIn:
			return EaseFunction.strongIn
		case .strongOut:
			return EaseFunction.strongOut
		case .strongInOut:
			return EaseFunction.strongInOut
		case .elasticIn:
			return EaseFunction.elasticIn
		case .elasticOut:
			return EaseFunction.elasticOut
		case .elasticInOut:
			return EaseFunction.elasticInOut
		case .bounceIn:
			return EaseFunction.bounceIn
		case .bounceOut:
			return EaseFunction.bounceOut
		case .bounceInOut:
			return EaseFunction.bounceInOut
		case .backIn:
			return EaseFunction.backIn
		case .backOut:
			return EaseFunction.backOut
		case .backInOut:
			return EaseFunction.backInOut
		case .custom(let easing):
			return easing
		}
	}
	
	/// The paired curve used when a tween mirrors its ease.
	///
	/// The in and out curves swap (for example, `smoothIn` becomes `smoothOut`). The curves without a pair, including the in-out curves, `linear`, and ``custom(_:)``, return themselves.
	///
	/// - Complexity: O(1).
	public var reversed: Ease {
		switch self {
		case .smoothIn:
			return .smoothOut
		case .smoothOut:
			return .smoothIn
		case .strongIn:
			return .strongOut
		case .strongOut:
			return .strongIn
		case .elasticIn:
			return .elasticOut
		case .elasticOut:
			return .elasticIn
		case .bounceIn:
			return .bounceOut
		case .bounceOut:
			return .bounceIn
		case .backIn:
			return .backOut
		case .backOut:
			return .backIn
		default:
			return self
		}
	}
	
	/// Calculates the value at a specific point in time, using a time-based approach.
	///
	/// The progress is `time / duration`, and the value is computed with ``calculate(_:_:_:)``.
	///
	/// - Parameters:
	///   - begin: The initial value.
	///   - change: The change in value.
	///   - time: The current time.
	///   - duration: The duration of the change. It must be greater than zero.
	///
	/// - Returns: The calculated value at the given time using the easing function.
	/// - Complexity: O(1).
	public func calculate(_ begin: FPoint, _ change: FPoint, _ time: FPoint, _ duration: FPoint) -> FPoint {
		calculate(begin, change, time / duration)
	}

	/// Calculates the value at a specific percentage of the change, using a percentage-based approach.
	///
	/// The result is `begin + change * f(percentage)`, where `f` is ``easingFunction``. The percentage is not clamped.
	///
	/// - Parameters:
	///   - begin: The initial value.
	///   - change: The change in value.
	///   - percentage: The progress percentage, from `0.0` to `1.0`.
	///
	/// - Returns: The calculated value at the given percentage using the easing function.
	/// - Complexity: O(1).
	public func calculate(_ begin: FPoint, _ change: FPoint, _ percentage: FPoint) -> FPoint {
		change * easingFunction(percentage) + begin
	}
	
	/// The 16 built-in curves, in declaration order. ``custom(_:)`` is not included.
	///
	/// - Complexity: O(1) to read.
	public static var allCases: [Ease] = [.linear,
										  .smoothIn, .smoothOut, .smoothInOut,
										  .strongIn, .strongOut, .strongInOut,
										  .elasticIn, .elasticOut, .elasticInOut,
										  .bounceIn, .bounceOut, .bounceInOut,
										  .backIn, .backOut, .backInOut]
	
	/// Returns whether two curves are the same built-in curve.
	///
	/// Two ``custom(_:)`` values are never equal, because closures can't be compared.
	///
	/// - Parameters:
	///   - lhs: The first curve.
	///   - rhs: The second curve.
	/// - Returns: `true` when both values are the same built-in case.
	public static func == (lhs: Self, rhs: Self) -> Bool {
		switch (lhs, rhs) {
		case (.linear, .linear),
			(.smoothIn, .smoothIn), (.smoothOut, .smoothOut), (.smoothInOut, .smoothInOut),
			(.strongIn, .strongIn), (.strongOut, .strongOut), (.strongInOut, .strongInOut),
			(.elasticIn, .elasticIn), (.elasticOut, .elasticOut), (.elasticInOut, .elasticInOut),
			(.bounceIn, .bounceIn), (.bounceOut, .bounceOut), (.bounceInOut, .bounceInOut),
			(.backIn, .backIn), (.backOut, .backOut), (.backInOut, .backInOut):
			return true
		default:
			return false
		}
	}
}
