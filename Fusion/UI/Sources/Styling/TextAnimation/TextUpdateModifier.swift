//
//  Created by Diney Bomfim on 6/30/23.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

/// A view modifier that animates the numeric part of a text whenever its source content changes.
///
/// `TextUpdateModifier` finds the first number in the text, such as `1,250.50`, and animates only that part. The prefix, the suffix, and the attributes such as font and color stay as they are. Choose it when a label shows a value that changes at runtime and should move smoothly between values. Static text does not need it, because a plain `Text` is cheaper. Apply it with `View.textTransition(_:style:duration:animationCurve:fps:throttle:)` or `TextConvertible.textAnimated(style:duration:animationCurve:fps:throttle:)`. Its memberwise initializer is internal.
///
/// ```text
///  sourceText.content changes (.task(id:))
///          │
///          ▼
///  first appearance? ── yes ──► prepare(from:): show the value, no animation
///          │ no
///          ▼
///  last animation less than throttle ago? ── yes ──► sleep for the rest of the window
///          │ no                                          │ cancelled by a newer value ──► drop
///          ▼                                             ▼ finished
///  animate(to:) ◄────────────────────────────────────────┘
///          │
///  animate(to:) ─┬─ counting ───► Tween "value"    ──► tween(_:values:) ──► updateDisplay
///                ├─ scramble ───► Tween "progress" ──► tween(_:values:) ──► updateScramble
///                ├─ numericText, odometer ──► withAnimation { prepare(from:) }
///                └─ wave ──► withAnimation { waveCycle += 1 }
/// ```
///
/// ## Usage
///
/// ```swift
/// import SwiftUI
/// import Fusion
///
/// struct BalanceView: View {
///     let balance: String
///
///     var body: some View {
///         balance.textAnimated(style: .counting, duration: 0.8, animationCurve: .strongOut)
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. Each new source text is parsed once into a `TextAnimationSegments` value, which holds the prefix, the number, and the suffix.
/// 2. The first appearance shows the value without animation. Later changes start the animation of the chosen style.
/// 3. Animations start at most once per ``throttle`` seconds. A change inside the window waits for the window to end. If a newer value arrives meanwhile, SwiftUI cancels the waiting task, so only the latest value animates. With a throttle of `0.3` and ten changes in one second, animations start at `0`, `0.3`, `0.6`, and `0.9` seconds.
/// 4. `counting` runs a ``Tween`` from the displayed value to the new one. On each frame the number is rebuilt only when the value truncated to the source decimals changes (see `quantized(_:decimals:)`).
/// 5. `scramble` runs a ``Tween`` from `0` to `1` on the key `progress`. Digits are settled from left to right as the progress reaches them, and the rest are random.
/// 6. `numericText` and `odometer` set the new segments inside `withAnimation`, so SwiftUI interpolates the change.
/// 7. `wave` increments a cycle counter inside `withAnimation`. `WaveText` animates its renderer from that counter.
/// 8. Each counting tween has a name built from a UUID, so the modifier stops the previous count before it starts a new one.
///
/// ## Thread safety
///
/// SwiftUI calls `body`, the `.task` closure, and the `@State` storage on the main thread. Tween frames arrive on a background queue, so ``tween(_:values:)`` hops to the main thread with `DispatchQueue.asyncMainIfNeeded(_:)` before it touches the state. The static helpers are pure, so they are safe from any thread.
///
/// ## Performance
///
/// No baseline benchmark in `Benchmarks/Baselines/2.1.1-M4Pro.md` measures this modifier, so this section quotes no measured numbers. PERFORMANCE.md sets the budgets: 5 µs per frame, 50 µs per value change, and 1 ms per appearance. Measure against them before you rely on the modifier in a hot path.
///
/// - A value change parses the whole source once, and the cost grows with the length of the text.
/// - A `counting` frame that does not change the displayed digits is O(1), because the rebuild is skipped.
/// - A `scramble` frame rebuilds the whole text on every tick, so it is the most expensive style per frame.
/// - `numericText`, `odometer`, and `wave` do their per-frame work inside SwiftUI.
///
/// - Complexity: O(*L*) per value change, where *L* is the length of the source text. A `counting` or `scramble` frame that rebuilds the text is also O(*L*).
/// - Important: The `.wave` style needs iOS 18, tvOS 18, or visionOS 2. Other platforms fall back to `numericText`.
/// - Important: Only `counting` and `scramble` use ``fps``. `duration` is in seconds for every style.
/// - Important: The throttle applies to every style and is measured from the start of the previous animation. A throttle of `0` or less animates every change right away and skips the throttle bookkeeping.
/// - Important: An animation starts only when `sourceText.content` changes. A change to attributes alone does not start one. Text without a number is shown unchanged.
/// - Important: Parsing and formatting use `Locale.preferredLocale`.
/// - SeeAlso: ``TextAnimationStyle``, ``Ease``, ``Tween``.
public struct TextUpdateModifier: ViewModifier, TweenDelegate {
	
// MARK: - Properties
	
	@State private var segments: TextAnimationSegments = .init()
	@State private var display: AttributedString = .init()
	@State private var lastNumber: String = ""
	@State private var lastQuantized: Double = .nan
	@State private var identifier: String = ""
	@State private var isPrepared: Bool = false
	@State private var currentValue: Double = 0
	@State private var tweenStartValue: Double = 0
	@State private var targetValue: Double = 0
	@State private var waveCycle: Double = 0
	@State private var scrambleSeed: UInt64 = 0x9E3779B97F4A7C15
	@State private var tweenName: String = UUID().uuidString
	@State private var lastAnimationDate: Date = .distantPast
	
	/// The text to display and animate. A change to its `content` starts a new animation.
	public let sourceText: TextConvertible
	
	/// The style that animates the numeric part of the text. See ``TextAnimationStyle``.
	public let style: TextAnimationStyle
	
	/// The length of one animation between two values, in seconds.
	public let duration: Double
	
	/// The easing curve of the animation.
	///
	/// The `counting` and `scramble` styles use it as the curve of their ``Tween``. The other styles pass it to `Ease.animation(duration:)`.
	public let ease: Ease
	
	/// The frame rate of the `counting` and `scramble` tweens. The other styles ignore it.
	public let fps: FPoint
	
	/// The minimum time, in seconds, between the starts of two animations. A value of `0` or less animates every change.
	public let throttle: TimeInterval
	
	private var animation: Animation { ease.animation(duration: duration) }
	
	@ViewBuilder
	private var styledText: some View {
		switch style {
		case .counting, .scramble:
			Text(display)
		case .numericText:
			numericText
		case .odometer(let stagger):
			OdometerText(segments: segments, animation: animation, stagger: stagger)
		case .wave(let amplitude):
			if #available(iOS 18.0, tvOS 18.0, visionOS 2.0, *) {
				WaveText(segments: segments, amplitude: amplitude, cycle: waveCycle)
			} else {
				numericText
			}
		}
	}
	
	private var numericText: some View {
		Text(segments.full)
			.contentTransition(.numericText(value: targetValue))
	}
	
// MARK: - Protected Methods
	
	private func attributedFrom(_ source: TextConvertible) -> NSAttributedString {
		if let attributed = source as? NSAttributedString { return attributed }
		return NSAttributedString(string: source.content)
	}
	
	private var needsDigitRuns: Bool {
		if case .odometer = style { return true }
		return false
	}
	
	private func prepare(from attributed: NSAttributedString) {
		segments = .init(attributed, includeDigitRuns: needsDigitRuns)
		currentValue = segments.value
		tweenStartValue = currentValue
		targetValue = currentValue
		lastNumber = segments.number
		lastQuantized = Self.quantized(segments.value, decimals: segments.decimals)
		display = segments.full
	}
	
	/// Scales a value by `10^decimals` and truncates it toward zero.
	///
	/// Two values that give the same result display the same digits, so the counting frame skips the rebuild when the result has not changed.
	///
	/// - Parameters:
	///   - value: The value to scale.
	///   - decimals: The number of decimal digits to keep. A value of `0` or less keeps only the integer part.
	/// - Returns: The truncated value, scaled by `10^decimals`.
	/// - Complexity: O(*d*), where *d* is `decimals`.
	static func quantized(_ value: Double, decimals: Int) -> Double {
		if decimals <= 0 { return value.rounded(.towardZero) }
		var scale = 1.0
		for _ in 0..<decimals { scale *= 10 }
		return (value * scale).rounded(.towardZero)
	}
	
	/// Returns how long a change waits before it animates, so that animations start at most once per `interval`.
	///
	/// - Parameters:
	///   - last: The start of the previous animation.
	///   - now: The current date.
	///   - interval: The minimum time, in seconds, between the starts of two animations.
	/// - Returns: The remaining time of the window, in seconds, or `0` when the change can animate now.
	/// - Complexity: O(1).
	static func throttleDelay(since last: Date, now: Date, interval: TimeInterval) -> TimeInterval {
		max(0, interval - now.timeIntervalSince(last))
	}
	
	/// Chooses the start value of a new counting tween.
	///
	/// If a count is running and has not moved the displayed value off its start yet, the new count starts from the previous target. The display is updated to match. Otherwise the new count starts from the value on screen.
	///
	/// - Parameters:
	///   - current: The value on screen.
	///   - tweenStart: The start value of the running tween.
	///   - previousTarget: The target value of the running tween.
	///   - isRunning: Whether a tween with the same name is still running.
	/// - Returns: The value the new tween starts from.
	/// - Complexity: O(1).
	static func startValue(current: Double, tweenStart: Double, previousTarget: Double, isRunning: Bool) -> Double {
		guard isRunning, current == tweenStart else { return current }
		return previousTarget
	}
	
	/// Replaces the digits that have not settled yet with random digits.
	///
	/// The digit at 1-based position *i* among the digits settles once `progress` reaches *i* divided by `digitCount`. Settled digits keep the target character, and the others become random digits from `0` to `9`. Characters that are not digits are always kept.
	///
	/// - Parameters:
	///   - target: The final text.
	///   - progress: The progress, from `0` to `1`.
	///   - digitCount: The number of digits in `target`. When it is `0`, `target` is returned unchanged.
	///   - generator: The random number generator that supplies the random digits.
	/// - Returns: The scrambled text.
	/// - Complexity: O(*n*), where *n* is the number of characters in `target`.
	static func scrambled<G: RandomNumberGenerator>(_ target: String, progress: Double, digitCount: Int, using generator: inout G) -> String {
		guard digitCount > 0 else { return target }
		var result = ""
		result.reserveCapacity(target.utf8.count)
		var index = 0
		for character in target {
			guard character.isWholeNumber else {
				result.append(character)
				continue
			}
			index += 1
			if progress >= Double(index) / Double(digitCount) {
				result.append(character)
			} else {
				result.unicodeScalars.append(Unicode.Scalar(UInt8.random(in: 48...57, using: &generator)))
			}
		}
		return result
	}
	
	/// Scrambles `target`, counting its digits first.
	///
	/// - Parameters:
	///   - target: The final text.
	///   - progress: The progress, from `0` to `1`.
	///   - generator: The random number generator that supplies the random digits.
	/// - Returns: The scrambled text.
	/// - Complexity: O(*n*), where *n* is the number of characters in `target`.
	static func scrambled<G: RandomNumberGenerator>(_ target: String, progress: Double, using generator: inout G) -> String {
		let digitCount = target.reduce(0) { $1.isWholeNumber ? $0 + 1 : $0 }
		return scrambled(target, progress: progress, digitCount: digitCount, using: &generator)
	}
	
	private func throttledAnimate(to source: TextConvertible) async {
		guard throttle > 0 else {
			animate(to: attributedFrom(source))
			return
		}
		let delay = Self.throttleDelay(since: lastAnimationDate, now: .now, interval: throttle)
		if delay > 0 {
			try? await Task.sleep(for: .seconds(delay))
			guard !Task.isCancelled else { return }
		}
		lastAnimationDate = .now
		animate(to: attributedFrom(source))
	}
	
	private func animate(to attributed: NSAttributedString) {
		switch style {
		case .counting:
			animateCounting(to: attributed)
		case .scramble:
			animateScramble(to: attributed)
		case .numericText, .odometer:
			withAnimation(animation) {
				prepare(from: attributed)
			}
		case .wave:
			let previous = targetValue
			prepare(from: attributed)
			guard targetValue != previous else { return }
			withAnimation(animation) {
				waveCycle += 1
			}
		}
	}
	
	private func animateCounting(to attributed: NSAttributedString) {
		segments = .init(attributed, includeDigitRuns: false)
		let newTarget = segments.value
		guard newTarget != currentValue else {
			if !Tween.tweens(withName: tweenName).isEmpty { return }
			lastNumber = segments.number
			lastQuantized = Self.quantized(segments.value, decimals: segments.decimals)
			display = segments.full
			return
		}
		let isRunning = !Tween.tweens(withName: tweenName).isEmpty
		let start = Self.startValue(current: currentValue, tweenStart: tweenStartValue, previousTarget: targetValue, isRunning: isRunning)
		Tween.stopTweens(withName: tweenName)
		if start != currentValue { updateDisplay(value: start) }
		tweenStartValue = start
		targetValue = newTarget
		Tween(duration: duration,
			  options: .init(name: tweenName, ease: ease, delegate: self, fps: fps),
			  fromValues: ["value": CGFloat(start)],
			  toValues: ["value": CGFloat(newTarget)])
	}
	
	private func animateScramble(to attributed: NSAttributedString) {
		Tween.stopTweens(withName: tweenName)
		let previous = targetValue
		prepare(from: attributed)
		guard targetValue != previous, segments.hasNumber else { return }
		updateScramble(progress: 0)
		Tween(duration: duration,
			  options: .init(name: tweenName, ease: ease, delegate: self, fps: fps),
			  fromValues: ["progress": 0],
			  toValues: ["progress": 1])
	}
	
	private func updateDisplay(value: Double) {
		currentValue = value
		let quantized = Self.quantized(value, decimals: segments.decimals)
		guard quantized != lastQuantized else { return }
		lastQuantized = quantized
		let formatted = segments.formatted(value: value)
		lastNumber = formatted
		display = segments.composed(number: formatted)
	}
	
	private func updateScramble(progress: Double) {
		var generator = ScrambleGenerator(state: scrambleSeed &+ UInt64((progress * 1_000_000).rounded()))
		let formatted = Self.scrambled(segments.number, progress: progress, digitCount: segments.digitCount, using: &generator)
		lastNumber = formatted
		display = segments.composed(number: formatted)
	}
	
// MARK: - Exposed Methods
	
	/// Returns the styled text and starts an animation whenever the content of ``sourceText`` changes.
	///
	/// The first call shows the value without animation. Later changes run the animation of the chosen style, at most once per ``throttle`` seconds. The view gets the accessibility identifier from the original localization key, when there is one.
	///
	/// - Parameter content: The content that the modifier is applied to. It is not used directly, because the styled text replaces it.
	/// - Returns: The styled text view.
	public func body(content: Content) -> some View {
		styledText
			.accessibilityIdentifier(identifier)
			.task(id: sourceText.content) {
				if isPrepared {
					await throttledAnimate(to: sourceText)
				} else {
					identifier = sourceText.content.originalKey ?? ""
					isPrepared = true
					prepare(from: attributedFrom(sourceText))
				}
			}
	}
	
	/// Receives each frame of the tween and updates the displayed value.
	///
	/// The `value` key drives `counting`, and the `progress` key drives `scramble`. The update runs on the main thread.
	///
	/// - Parameters:
	///   - tween: The tween that produced the values.
	///   - values: The current values of the tween, keyed by name.
	public func tween(_ tween: Tween, values: [String : CGFloat]) {
		DispatchQueue.asyncMainIfNeeded {
			if let value = values["value"] {
				updateDisplay(value: Double(value))
			} else if let progress = values["progress"] {
				updateScramble(progress: Double(progress))
			}
		}
	}
}

// MARK: - Type - ScrambleGenerator

/// A linear congruential generator that gives the same sequence for the same seed.
///
/// Each call multiplies the state by `6364136223846793005` and adds `1`, then returns the new state. The scramble frame seeds it with the progress, so the same progress always gives the same random digits.
private struct ScrambleGenerator: RandomNumberGenerator {
	
	var state: UInt64
	
	mutating func next() -> UInt64 {
		state = state &* 6364136223846793005 &+ 1
		return state
	}
}
#endif
