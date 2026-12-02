//
//  Created by Diney Bomfim.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

// MARK: - Type - OdometerGlyph

/// One character of an odometer number, identified by its position from the trailing end.
///
/// The identifier counts from the end of the string, so the trailing character has an `id` of `0`. The stagger delay of a glyph is its `id` times the stagger step. Characters that are not digits are drawn as plain text and do not roll.
///
/// ```text
///  character:  1   ,   2   5   0
///  id:         4   3   2   1   0
/// ```
///
/// - Complexity: O(*n*) to split a string, where *n* is the number of characters.
struct OdometerGlyph: Identifiable, Equatable {
	
	/// The position of the character, counted from the trailing end. It is the identity in a `ForEach` and the stagger step.
	let id: Int
	
	/// The character that this glyph draws.
	let character: Character
	
	/// The digit value of the character, or `nil` when the character is not a digit.
	var digit: Int? { character.wholeNumberValue }
	
	/// Splits a string into one glyph per character.
	///
	/// - Parameter string: The number to split.
	/// - Returns: The glyphs, in the order of the characters, each with its position counted from the end.
	/// - Complexity: O(*n*), where *n* is the number of characters in `string`.
	static func glyphs(for string: String) -> [OdometerGlyph] {
		let count = string.count
		var result: [OdometerGlyph] = []
		result.reserveCapacity(count)
		var index = 0
		for character in string {
			result.append(.init(id: count - 1 - index, character: character))
			index += 1
		}
		return result
	}
}

// MARK: - Type - OdometerDigit

/// A single digit column that rolls vertically to show its value.
///
/// The view draws its first run hidden, which gives it the size of one digit. The ten runs, one for each digit from `0` to `9`, are stacked in a column. The column moves up by `digit` heights and is clipped, so only the wanted digit is visible. The movement is animated by the view that owns the column.
struct OdometerDigit: View {
	
	/// The digit to show, from `0` to `9`.
	let digit: Int
	
	/// The ten strings for the digits `0` to `9`, in order. Index `i` holds digit `i`. The view needs at least ten entries, and it reads the first one to size the column.
	let runs: [AttributedString]
	
	var body: some View {
		Text(runs[0])
			.hidden()
			.overlay(alignment: .top) {
				GeometryReader { proxy in
					VStack(spacing: 0) {
						ForEach(0..<10, id: \.self) { value in
							Text(runs[value])
								.frame(width: proxy.size.width, height: proxy.size.height)
						}
					}
					.offset(y: -CGFloat(digit) * proxy.size.height)
				}
			}
			.clipped()
	}
}

// MARK: - Type - OdometerText

/// A view that shows a number as a row of rolling digit columns.
///
/// `OdometerText` is the view behind the ``TextAnimationStyle/odometer(stagger:)`` style. The prefix and the suffix are drawn as plain text. Each digit of the number is an `OdometerDigit`, so a change to one digit rolls only that column. Other characters are drawn as they are.
///
/// ```text
///  TextAnimationSegments
///     │ prefix ──► Text
///     │ glyphs ──► ForEach
///     │              ├─ digit ──► OdometerDigit, animated with delay id × stagger
///     │              └─ other ──► Text
///     │ suffix ──► Text
/// ```
///
/// ## Usage
///
/// ```swift
/// let segments = TextAnimationSegments(NSAttributedString(string: "1,250"), includeDigitRuns: true)
/// OdometerText(segments: segments, animation: Ease.backOut.animation(duration: 0.6), stagger: 0.05)
/// ```
///
/// ## Behind the scenes
///
/// 1. The segments provide the prefix, the glyphs, and the suffix. The ten digit strings are shared by every column.
/// 2. The body lays out the prefix, the glyphs, and the suffix in one row, aligned on the first text baseline.
/// 3. Each digit column is animated with `animation.delay(id × stagger)`, keyed on the digit value. SwiftUI animates only the columns whose digit changed.
/// 4. Glyphs enter with a move from the bottom combined with an opacity change.
/// 5. Without a number, the body shows the full text.
///
/// ## Thread safety
///
/// `OdometerText` is a SwiftUI view with no shared state. SwiftUI creates and evaluates it on the main thread.
///
/// ## Performance
///
/// No baseline benchmark measures this view. Each digit column evaluates ten `Text` views, so the cost grows with the number of digits. The per-frame budget of 5 µs (PERFORMANCE.md) applies to the work that runs during each animation frame.
///
/// - Complexity: O(*d*) views per body evaluation, where *d* is the number of characters in the number. Each digit column adds ten `Text` views.
/// - Important: The segments must be built with `includeDigitRuns: true`. Without the digit runs, a number that contains a digit traps when the column reads `runs[0]`.
/// - Important: `accessibilityElement(children: .ignore)` gives VoiceOver the whole number as one label, instead of the individual columns.
/// - SeeAlso: ``TextAnimationStyle``, `OdometerDigit`, `TextAnimationSegments`.
struct OdometerText: View {
	
	/// The parsed text to draw, including the prefix, the glyphs, the suffix, and the digit runs.
	let segments: TextAnimationSegments
	
	/// The animation applied to each digit column. The stagger delay is added to it.
	let animation: Animation
	
	/// The delay, in seconds, for each character position, counted from the trailing end.
	let stagger: Double
	
	/// Draws one glyph as a rolling column when it is a digit, or as plain text otherwise.
	///
	/// - Parameter glyph: The glyph to draw.
	@ViewBuilder
	private func glyphView(_ glyph: OdometerGlyph) -> some View {
		if let digit = glyph.digit {
			OdometerDigit(digit: digit, runs: segments.digitRuns)
				.animation(animation.delay(Double(glyph.id) * stagger), value: digit)
		} else {
			Text(AttributedString(String(glyph.character), attributes: segments.numberAttributes))
		}
	}
	
	var body: some View {
		if segments.hasNumber {
			HStack(alignment: .firstTextBaseline, spacing: 0) {
				Text(segments.prefix)
				ForEach(segments.glyphs) { glyph in
					glyphView(glyph)
						.transition(.move(edge: .bottom).combined(with: .opacity))
				}
				Text(segments.suffix)
			}
			.accessibilityElement(children: .ignore)
			.accessibilityLabel(segments.string)
		} else {
			Text(segments.full)
		}
	}
}

private struct OdometerPreview: View {
	
	@State private var value: Int = 1_284
	
	var body: some View {
		VStack(spacing: 24) {
			OdometerText(segments: .init(NSAttributedString(string: "\(value)", attributes: [.font: UIFont.systemFont(ofSize: 48, weight: .bold)]), includeDigitRuns: true),
						 animation: Ease.backOut.animation(duration: 0.6),
						 stagger: 0.05)
			Button("Random") {
				withAnimation { value = Int.random(in: 0...99_999) }
			}
			.buttonStyle(.borderedProminent)
		}
	}
}

#Preview("Odometer text") {
	OdometerPreview()
}
#endif
