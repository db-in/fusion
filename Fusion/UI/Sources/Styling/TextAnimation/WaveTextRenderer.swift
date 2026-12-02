//
//  Created by Diney Bomfim.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

// MARK: - Type - WaveNumberAttribute

/// A marker attribute that tags the number run of a `WaveText`, so that ``WaveTextRenderer`` can find its glyphs.
///
/// The attribute carries no value. The renderer checks each run for it, and runs without it are drawn unchanged.
@available(iOS 18.0, tvOS 18.0, visionOS 2.0, *)
struct WaveNumberAttribute: TextAttribute { }

// MARK: - Type - WaveTextRenderer

/// A text renderer that ripples the glyphs of a number in a wave, driven by an animatable cycle value.
///
/// SwiftUI calls the renderer each time it draws the text. Text without the number tag is drawn unchanged. Each glyph of the number is drawn at a vertical offset that depends on its index and on the fractional part of ``cycle``. The renderer is `Animatable`, so SwiftUI interpolates `cycle` when it changes inside an animation, and the wave moves smoothly. Earlier systems fall back to `numericText`, because the renderer needs iOS 18, tvOS 18, or visionOS 2.
///
/// ```text
///  cycle 0.5, amplitude 6, 4 digits: offset = -amplitude × sin(π × local)
///  local = clamp(2 × progress - index / total, 0, 1), progress = 0.5
///
///  index:    0      1      2      3
///  local:    1.00   0.75   0.50   0.25
///  offset:   0.00  -4.24  -6.00  -4.24
/// ```
///
/// ## Usage
///
/// ```swift
/// import SwiftUI
/// import Fusion
///
/// @available(iOS 18.0, *)
/// struct ScoreWave: View {
///     let segments: TextAnimationSegments
///     @State private var cycle: Double = 0
///
///     var body: some View {
///         WaveText(segments: segments, amplitude: 8, cycle: cycle)
///             .onTapGesture {
///                 withAnimation(.smooth(duration: 0.8)) { cycle += 1 }
///             }
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `WaveText` tags the number run with `WaveNumberAttribute`.
/// 2. ``draw(layout:in:)`` walks the lines and runs. Runs without the tag are drawn as they are.
/// 3. For each glyph slice of a tagged run, the renderer computes `local = clamp(2 × progress − index / total, 0, 1)`, where `total` is the digit count.
/// 4. The vertical offset is `−amplitude × sin(π × local)`. It is zero where `local` is `0` or `1`, and it reaches `−amplitude` at `0.5`.
/// 5. `progress` is the fractional part of `cycle`. A whole-number cycle draws the text at rest.
/// 6. ``animatableData`` is `cycle`, so SwiftUI calls the renderer on each animation frame.
///
/// ## Thread safety
///
/// The renderer is a value type with no shared state. SwiftUI draws the text, and the view that owns `cycle` is evaluated on the main thread.
///
/// ## Performance
///
/// No baseline benchmark measures the wave renderer, so this section quotes no measured numbers. Each glyph slice costs one `sin` call and one copy of the graphics context. The per-frame budget in PERFORMANCE.md is 5 µs, so measure long numbers before you rely on the wave on a hot path.
///
/// - Complexity: O(*g*) per frame, where *g* is the number of glyph slices in the number. Runs without the tag cost one draw each.
/// - Important: The index counts every glyph of the number, separators included, but `total` is the digit count. A number with two or more separators, such as `1,250,000`, has glyphs past the total. Near the end of a cycle those glyphs are still offset, so they jump back to rest when the cycle wraps.
/// - Important: The renderer needs iOS 18, tvOS 18, or visionOS 2.
/// - SeeAlso: ``TextAnimationStyle/wave(amplitude:)``, `WaveText`.
@available(iOS 18.0, tvOS 18.0, visionOS 2.0, *)
struct WaveTextRenderer: TextRenderer, Animatable {
	
	/// The animation position. Its fractional part sets how far the wave has moved, and each whole-number step is one full pass of the wave.
	var cycle: Double
	
	/// The largest upward offset of a glyph, in points. The offset is negative, so the glyphs move up.
	let amplitude: CGFloat
	
	/// The total that spreads the wave over the glyphs. `WaveText` passes the digit count of the number.
	let glyphCount: Int
	
	/// The value that SwiftUI interpolates. It is ``cycle``.
	var animatableData: Double {
		get { cycle }
		set { cycle = newValue }
	}
	
	/// Computes the vertical offset of one glyph.
	///
	/// The glyph starts to move when `progress` reaches `index / total / 2`, peaks halfway through its own motion, and returns to rest when `progress` reaches `(index / total + 1) / 2`.
	///
	/// - Parameters:
	///   - index: The position of the glyph in the number, counted from `0`.
	///   - total: The total that spreads the wave. When it is `0` or less, the offset is `0`.
	///   - progress: The fractional part of the cycle, from `0` to `1`. When it is `0`, the offset is `0`.
	///   - amplitude: The largest upward offset, in points.
	/// - Returns: The vertical offset in points. It is zero or negative.
	/// - Complexity: O(1), with one `sin` call.
	static func offset(index: Int, total: Int, progress: Double, amplitude: CGFloat) -> CGFloat {
		guard total > 0, progress > 0 else { return 0 }
		let local = min(max(progress * 2 - Double(index) / Double(total), 0), 1)
		return -amplitude * CGFloat(sin(local * .pi))
	}
	
	/// Draws the laid-out text, moving each glyph of the tagged number by its wave offset.
	///
	/// When the progress is `0`, every run is drawn at rest. Each glyph slice of a tagged run is drawn in a copy of the context that is translated by its offset.
	///
	/// - Parameters:
	///   - layout: The laid-out text to draw.
	///   - context: The graphics context to draw into.
	/// - Complexity: O(*g*), where *g* is the number of glyph slices in the tagged runs.
	func draw(layout: Text.Layout, in context: inout GraphicsContext) {
		let progress = cycle - cycle.rounded(.down)
		guard progress > 0, glyphCount > 0 else {
			for line in layout { context.draw(line) }
			return
		}
		
		var index = 0
		for line in layout {
			for run in line {
				guard run[WaveNumberAttribute.self] != nil else {
					context.draw(run)
					continue
				}
				
				for slice in run {
					var copy = context
					copy.translateBy(x: 0, y: Self.offset(index: index, total: glyphCount, progress: progress, amplitude: amplitude))
					copy.draw(slice)
					index += 1
				}
			}
		}
	}
}

// MARK: - Type - WaveText

/// A view that shows a text whose number ripples in a wave, using ``WaveTextRenderer``.
///
/// `WaveText` joins the prefix, the tagged number, and the suffix into one `Text`, and applies the renderer. Only the number moves. It is the view behind the ``TextAnimationStyle/wave(amplitude:)`` style.
///
/// ## Behind the scenes
///
/// 1. The number is built as a `Text` with the `WaveNumberAttribute` custom attribute, and the prefix and suffix are added without it.
/// 2. The renderer receives `cycle`, `amplitude`, and the digit count from the segments.
/// 3. The accessibility label is the source string, so VoiceOver reads the full text.
///
/// ## Thread safety
///
/// `WaveText` is a SwiftUI view with no shared state. SwiftUI creates and evaluates it on the main thread.
///
/// ## Performance
///
/// The body builds a `Text` on each evaluation. The per-glyph cost is in ``WaveTextRenderer``, and no baseline benchmark measures it.
///
/// - Complexity: O(*n*) to build the text, where *n* is the length of the source string. The renderer then costs O(*g*) per frame.
/// - Important: Requires iOS 18, tvOS 18, or visionOS 2.
@available(iOS 18.0, tvOS 18.0, visionOS 2.0, *)
struct WaveText: View {
	
	/// The parsed text to draw, including the prefix, the number, and the suffix.
	let segments: TextAnimationSegments
	
	/// The largest upward offset of a glyph, in points.
	let amplitude: CGFloat
	
	/// The animation position of the wave. See ``WaveTextRenderer/cycle``.
	let cycle: Double
	
	private var composed: Text {
		guard segments.hasNumber else { return Text(segments.full) }
		let number = Text(AttributedString(segments.number, attributes: segments.numberAttributes)).customAttribute(WaveNumberAttribute())
		return Text(segments.prefix) + number + Text(segments.suffix)
	}
	
	var body: some View {
		composed
			.textRenderer(WaveTextRenderer(cycle: cycle, amplitude: amplitude, glyphCount: segments.digitCount))
			.accessibilityLabel(segments.string)
	}
}

@available(iOS 18.0, tvOS 18.0, visionOS 2.0, *)
private struct WavePreview: View {
	
	@State private var value: Int = 4_210
	@State private var cycle: Double = 0
	
	var body: some View {
		VStack(spacing: 24) {
			WaveText(segments: .init(NSAttributedString(string: "Score \(value) pts", attributes: [.font: UIFont.systemFont(ofSize: 36, weight: .heavy)])),
					 amplitude: 12,
					 cycle: cycle)
			Button("Random") {
				value = Int.random(in: 1_000...9_999)
				withAnimation(.smooth(duration: 0.8)) { cycle += 1 }
			}
			.buttonStyle(.borderedProminent)
		}
	}
}

@available(iOS 18.0, tvOS 18.0, visionOS 2.0, *)
#Preview("Wave text") {
	WavePreview()
}
#endif
