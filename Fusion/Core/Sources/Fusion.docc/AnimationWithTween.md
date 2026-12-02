# Animation with Tween

`Tween` is a frame-by-frame property animator. It evaluates an ``Ease`` curve for each animated key on every accepted frame, writes the value to a view key path or passes it to a callback, and keeps going until its cycles finish or it is stopped. Use it when you need per-frame values, mirrored or repeated cycles, background-aware timing, or group cancellation by name or target. Use `UIView.animate` for one-shot layout animations that UIKit can render on its own.

`Tween` is compiled only where UIKit can be imported, which excludes macOS and watchOS. Frames are delivered on a shared driver: `DisplayLinkDriver` on iOS and tvOS, and `TimerControl` on other UIKit platforms. Each accepted frame applies its values on the main thread.

```text
Tween.init --> register in Registry --> driver.addItem(key:)
                                              |
              driver tick (background queue)  v
              clock minus background and paused time
              delay elapsed? fps throttle passed?
                    | yes
                    v
              main queue: ease each key --> write view key path
                                        --> delegate(values)
                                        --> callback(values)
                    |
                    v
              final frame of cycle?
                    | yes                      | no
                    v                           v
              repetitionCount left?       next tick
                    | yes      | no
                    v           v
              next cycle    stopTween(endState)
```

## Basics

Animate view properties with key paths and a start-to-end dictionary:

```swift
Tween(card,
      duration: 0.45,
      options: .init(ease: .smoothOut),
      toValues: [\.alpha: 1])
```

Omit `fromValues` to start from the view's current value. Set `isRelative` to treat the values as offsets from that current value.

Use the callback initializer for values that are not view properties:

```swift
Tween(duration: 1.0,
      options: .init(name: "progress", ease: .strongOut),
      fromValues: ["progress": 0],
      toValues: ["progress": 1]) { _, values in
    progressView.progress = Float(values["progress"] ?? 0)
}
```

## Options

| Option | Default | Effect |
| --- | --- | --- |
| `name` | `nil` | Label for group stops with `stopTweens(option:withName:)`. Changing it re-indexes the tween. |
| `ease` | `.linear` | Easing curve applied to every key. |
| `delay` | `0` | Seconds before the first cycle. |
| `isPaused` | `false` | Starts paused. Resume with `isPaused = false`. |
| `isReversed` | `false` | Runs from the end values back to the start values. |
| `isRelative` | `false` | Values are offsets from the target's value at start. |
| `repetition` | `nil` | `nil` behaves like `.loop`. `.mirrorValues` swaps values, `.mirrorValuesAndEase` swaps values and reverses the ease. |
| `repetitionCount` | `0` | Repetitions after the first cycle. `UInt32.max` repeats until stopped. |
| `repetitionDelay` | `0` | Seconds to hold the end value before each repeated cycle. |
| `endState` | `.current` | `.final` moves the target to the end value when the last cycle finishes. |
| `delegate` | `nil` | Receives eased values every frame. The tween holds it strongly until it stops. |
| `fps` | `60` | Maximum value updates per second. |

## Repetition

```text
duration 1.0 s, repetitionDelay 0.5 s, repetitionCount 2, .mirrorValues
time     0.0        1.0   1.5        2.5   3.0        4.0
         |----------|-----|----------|-----|----------|
cycle    cycle 0    wait  cycle 1    wait  cycle 2    stop
         from->to         to->from          from->to    endState
```

`repetitionCount` counts cycles after the first. A count of `2` plays three cycles in total.

## Frame driver and background time

Each tick, the driver runs the tween's timer callback on a background queue. The tween subtracts background time from its clock, waits for `delay`, and applies the `fps` throttle. When a frame is due, it hops to the main queue and computes the values.

Background time is measured by `TimerClock`. A gap longer than `0.5` seconds between two ticks counts as suspension, and the tween does not advance during it. A tween that is paused by `isPaused` stops advancing and resumes from where it stopped.

## Easing choice

| Motion | Curve to start with |
| --- | --- |
| Entering content | `.smoothOut` or `.strongOut` |
| Leaving content | `.smoothIn` or `.strongIn` |
| Movement that should settle | `.smoothInOut` or `.strongInOut` |
| Small overshoot on arrival | `.backOut` |
| Elastic or bouncing feedback | `.elasticOut` or `.bounceOut` |
| Constant speed, progress bars | `.linear` |

`Ease.custom(_:)` accepts your own `Easing` function. Use `Ease.reversed` for the mirrored curve.

## Example

```swift
import UIKit
import Fusion

final class BadgeView: UIView {

    func pulse() {
        Tween(self,
              duration: 0.45,
              options: .init(name: "badge.pulse",
                             ease: .backOut,
                             repetition: .mirrorValues,
                             repetitionCount: 1,
                             endState: .final),
              fromValues: [\.alpha: 0.6],
              toValues: [\.alpha: 1])
    }

    func cancelPulse() {
        Tween.stopTweens(option: .final, withName: "badge.pulse")
    }
}
```

Stopping by target stops every tween that animates the view:

```swift
Tween.stopTweens(option: .current, withTarget: badge)
```

## Complexity and cost

- Per accepted frame: O(k), where k is the number of animated keys. Each key costs one `Ease.calculate` and one key-path write.
- Per display tick: O(t), where t is the number of running tweens, because the driver visits each one.
- Starting and stopping a tween: O(1) on average for the registry. `tweens(withTarget:)` scans every running tween, so it is O(t).
- `tweens(withName:)` and `stopTweens(option:withName:)` are O(m), where m is the number of tweens with that name.
- Ease evaluation measures 6 ns per call on macOS and 8 ns on iOS (`testEaseCalculate`). That is well inside the 5 µs per frame budget for a small number of keys.
- The baseline has no benchmark for a `Tween` end to end. Keep the delegate and the callback at or below 5 µs per frame, as stated in PERFORMANCE.md.

## Common mistakes

- Creating a tween on a background thread. The initializer writes the start values synchronously, so UIKit properties are written off the main thread.
- Using `duration: 0`. The tween never schedules its final frame and never completes.
- Starting a callback tween with `repetitionCount: UInt32.max` and no name or stored reference. Nothing stops it, and the registry keeps it alive.
- Storing the tween in its own delegate. The delegate and the tween keep each other alive.
- Expecting a change to `options` to replace the animation in progress. The frame loop reads the new fields on the next frame, so set the options you need when you create the tween.
- Animating many keys at a high `fps` in a long list. Each accepted frame writes every key, so the cost grows with k and with the number of visible tweens.
- Using `Tween` in a macOS or watchOS target. The file is excluded there, so the type is unavailable.

## See also

- <doc:TextAnimations>
- <doc:PerformanceBudgets>
- ``Tween``
- ``Tween/Option``
- ``Ease``
- ``TweenDelegate``
- ``TweenCallback``
- ``Tween/stopTweens(option:withName:)``
- ``Tween/stopTweens(option:withTarget:)``
