# Text Animations

`textAnimated` and `textTransition` animate only the first number inside a string. The prefix, the suffix, and the text attributes such as font and color are kept. The source string is parsed once per value change into segments (prefix, number, suffix), so each frame rebuilds only what changed. Pick the style that matches the motion you want: `counting` and `scramble` run a `Tween` on the main thread, while `numericText`, `odometer`, and `wave` hand the motion to SwiftUI.

```text
source text changes (.task(id: content))
        |
        v
first appearance? --yes--> show value, no animation
        | no
        v
inside throttle window? --yes--> sleep for the rest of it (a newer value cancels it)
        | no
        v
animate(to:) ----------------------------------------------+
   counting   --> Tween "value"    --> updateDisplay      |
   scramble   --> Tween "progress" --> updateScramble     |
   numericText, odometer --> withAnimation { prepare }    |
   wave       --> withAnimation { waveCycle += 1 }        |
                                                          v
                    SwiftUI draws segments.full, number run, or glyphs
```

## Styles

| Style | Driver | Per-frame work | Notes |
| --- | --- | --- | --- |
| `.counting` | `Tween` on key `value` | Rebuilds the number only when the truncated value changes | Default style. |
| `.scramble` | `Tween` on key `progress` | Rebuilds the whole number on every tick | Digits settle left to right. Costliest per frame. |
| `.numericText` | SwiftUI `contentTransition(.numericText(value:))` | Done by SwiftUI | Fewest app-side frame updates. |
| `.odometer(stagger:)` | Core Animation per digit | One layer per character, with a cached image of the ten digits | Built once per value change. Each digit is delayed by its position times `stagger`. |
| `.wave(amplitude:)` | `WaveTextRenderer` driven by a cycle counter | Done in the renderer | Needs iOS 18, tvOS 18, or visionOS 2. Other platforms use `numericText`. |

`Tween`-based styles (`counting`, `scramble`) use `fps` and `duration`. The other styles use `duration` and the easing curve only.

## Throttle

Every style starts at most one animation per `throttle` seconds. The default is `0.3`. The first change after a quiet period animates right away. A change inside the window waits until the window ends, and a newer change replaces the waiting one, so only the latest value animates. With ten changes in one second, animations start at `0`, `0.3`, `0.6`, and `0.9` seconds. The last value is always shown, at most `throttle` seconds late. Pass `throttle: 0`, or any negative value, to animate every change.

## Segments

`TextAnimationSegments` is built once per value change. It holds the first number's range, the parsed `value`, the number of decimals, and the prefix, number, and suffix as `AttributedString`s. Each frame calls `composed(number:)` to join the prefix, a new number string, and the suffix. The number string comes from `formatted(value:)`, which uses the parsed locale.

If the text has no number, the view shows the text unchanged.

## Quantized skip

`counting` truncates the displayed value to the source's decimal count (`quantized(_:decimals:)`) and compares that key with the last one. When the visible digits have not changed, the frame returns before formatting. A tween spends many frames on the same visible digits, so this skip is what keeps most frames cheap.

## Example

```swift
import SwiftUI
import Fusion

struct BalanceView: View {
    let balance: String

    var body: some View {
        balance.textAnimated(style: .counting, duration: 0.8, animationCurve: .strongOut)
    }
}

struct ScoreView: View {
    let score: String

    var body: some View {
        Text(verbatim: "")
            .textTransition(score, style: .odometer(stagger: 0.04), duration: 0.6, animationCurve: .smoothOut)
    }
}
```

## Frame budget

PERFORMANCE.md applies these budgets: 5 µs per frame, 50 µs per value change, and 1 ms per appearance. Counting and scramble frames fall under the 5 µs per frame budget, which is why the design moves parsing and attributed-string conversion to the value change, and leaves only the number run for each frame. The baseline has no benchmark for `TextUpdateModifier`, so no timings are quoted here.

## Complexity and cost

- A value change parses the source once: O(L), where L is the length of the source text.
- A `counting` frame with the same visible digits: O(1), because the rebuild is skipped.
- A `counting` frame that changes a visible digit: O(L), because the number and the composed text are rebuilt.
- A `scramble` frame: O(L), because the whole text is rebuilt on every tick.
- `numericText`, `odometer`, and `wave`: the per-frame work runs inside SwiftUI and the renderer. The app code does O(L) work per value change to prepare the segments.

## Common mistakes

- Using `textAnimated` for static text. A plain `Text` is cheaper.
- Expecting an attribute change, such as a color change, to start an animation. Only a change of the source content starts one.
- Expecting every number in the text to animate. Only the first number is animated.
- Using `.scramble` on long strings in a list. Each tick rebuilds the whole text, so prefer `.counting` or `.numericText`.
- Using `.wave` and expecting it on iOS 17. Those platforms fall back to `numericText`.
- Passing a value in a different locale format than the one the modifier parses. Parsing and formatting use `Locale.preferredLocale`.
- Setting `fps` above the default `60` and expecting a smoother result. Frames are produced by the tween's `fps` throttle and the display driver, and more frames mean more rebuilds.
- Changing the source faster than `duration` with a `throttle` shorter than `duration`. Each change stops the running `counting` tween and starts a new one from the value currently on screen. If the running count hasn't moved off its start yet, the new tween starts from the previous target instead.

## See also

- <doc:AnimationWithTween>
- <doc:PerformanceBudgets>
- ``TextUpdateModifier``
- ``TextAnimationStyle``
- ``Tween``
- ``Ease``
- ``TextConvertible``
- `View.textTransition(_:style:duration:animationCurve:fps:throttle:)`
- ``TextConvertible/textAnimated(style:duration:animationCurve:fps:throttle:)``
