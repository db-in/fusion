//
//  Created by Diney Bomfim on 5/2/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

/// Helpers that pair the start and end values of a ``Tween`` key by key.
extension Dictionary where Key == String, Value == CGFloat {
	
	/// Merges the start and end values of a tween into one table.
	///
	/// Keys that appear only in the receiver end at the target's current value. Keys that appear only in `other` start at the target's current value. Keys in both keep their own start and end.
	///
	/// - Parameters:
	///   - other: The dictionary that holds the end values.
	///   - target: The target that supplies current values for missing keys. Pass `nil` for callback tweens, which use zero.
	/// - Returns: A dictionary that maps each key to a two-element array `[start, end]`.
	/// - Complexity: O(k), where k is the number of keys in both dictionaries.
	func merge(with other: Self, target: Tween.Target? = nil) -> [Key: [Value]] {
		var combined: [Key: [Value]] = [:]
		
		forEach {
			combined[$0.key] = [$0.value, target?[$0.key] ?? 0]
		}
		
		other.forEach {
			if combined[$0.key] == nil {
				combined[$0.key] = [target?[$0.key] ?? 0, $0.value]
			} else {
				combined[$0.key]?[1] = $0.value
			}
		}
		
		return combined
	}
}

/// Receives the eased values of a ``Tween`` on every frame.
///
/// Implement this protocol when a tween should run code for each frame, or report values that are not stored in a view property. Attach the delegate with ``Tween/Option/delegate``. Delegate calls run on the main thread. The first call happens synchronously inside the tween initializer.
///
/// ```text
/// Tween frame ──► eased values ──► TweenDelegate.tween(_:values:) ──► your UI
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// final class ScoreLabelUpdater: TweenDelegate {
///     let label: UILabel
///
///     init(label: UILabel) {
///         self.label = label
///     }
///
///     func tween(_ tween: Tween, values: [String : CGFloat]) {
///         label.text = "\(Int(values["score"] ?? 0))"
///     }
/// }
///
/// let updater = ScoreLabelUpdater(label: UILabel())
/// Tween(duration: 1.0,
///       options: .init(ease: .strongOut, delegate: updater),
///       fromValues: ["score": 0],
///       toValues: ["score": 980])
/// ```
///
/// ## Behind the scenes
///
/// 1. The tween computes the eased value of each key for the current frame.
/// 2. It builds one `[String : CGFloat]` dictionary that contains every key.
/// 3. It calls the delegate with the tween and that dictionary, then calls the tween's callback, if any.
///
/// ## Thread safety
///
/// The delegate is called without the tween's lock held, on the main thread for frames. The first call runs on the thread that created the tween, so create tweens on the main thread.
///
/// ## Performance
///
/// The delegate runs once per accepted frame, so its cost counts against the frame budget. Keep it at or below 5 µs per call (PERFORMANCE.md). The tween allocates the values dictionary for each frame; no benchmark for this path is in the committed baseline.
///
/// - Complexity: O(k) per call, where k is the number of animated keys. The cost of your implementation is in addition to this.
/// - Important: The tween holds the delegate strongly until it stops. Do not store the tween in the delegate, or the two will keep each other alive.
/// - SeeAlso: ``Tween``, ``TweenCallback``, ``Tween/Option``.
public protocol TweenDelegate {
	
	/// Called on every eased frame with the current values of the tween.
	///
	/// - Parameters:
	///   - tween: The tween that produced the values.
	///   - values: The eased value of each key, using the keys given to the tween initializer.
	func tween(_ tween: Tween, values: [String : CGFloat])
}

/// Default implementations, so a delegate only implements the frames it uses.
public extension TweenDelegate {
	
	/// Does nothing. Override this method to receive frames.
	func tween(_ tween: Tween, values: [String : CGFloat]) { }
}

/// A closure that receives the eased values of a ``Tween`` on every frame.
///
/// The first parameter is the tween, and the second is the same dictionary a ``TweenDelegate`` receives. Use a callback with the callback initializer of ``Tween`` for animations that drive something other than a view property, such as a counter or a progress bar.
public typealias TweenCallback = (Tween, [String : CGFloat]) -> Void

// MARK: - Type -

/// A property animation that moves values along an ``Ease`` curve, frame by frame, on a shared frame driver.
///
/// A tween animates the UIKit properties of a view, or delivers eased values to a callback. It keeps running when the app is backgrounded (the time spent in the background is not counted), it can repeat or mirror, and it can be found and stopped by name or by target. Choose `Tween` when you need per-frame values, repetition, or cancellation control. Use `UIView.animate` for one-shot layout animations that UIKit can render itself.
///
/// The frame driver calls every running tween once per display frame. A tween emits a value only when a frame is due, which is at most `fps` times per second.
///
/// ```text
///  init ──► starting ─────────────► updating ──────────────────► final frame
///           deltaTime == 0          0 < deltaTime < duration     deltaTime == duration
///           currentCycle == 0             │                            │
///                                         │                            ▼
///                                         │                     finishCycle()
///                                         │                     currentCycle += 1
///                                         │                            │
///                    ┌────────────────────┘                            │
///                    │                                                 │
///                    │         currentCycle <= repetitionCount         │
///                    │ ◄───────────────────────────────────────────────┤
///                    │                                                 │
///                    │                                    otherwise    │
///                    │                                  stopTween(endState)
///                    │
///          repeating (currentCycle > 0): waits repetitionDelay, then
///          the next cycle starts at deltaTime == 0 and returns to updating
/// ```
///
/// ```text
/// Timeline of a repeating tween: duration 1.0 s, repetitionDelay 0.5 s,
/// repetitionCount 2, repetition .mirrorValues, delay 0
///
/// time     0.0        1.0   1.5        2.5   3.0        4.0
///          |----------|-----|----------|-----|----------|
/// cycle    cycle 0    wait  cycle 1    wait  cycle 2    stop
///          from→to          to→from          from→to    endState
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// final class BadgeView: UIView {
///
///     func pulse() {
///         Tween(self,
///               duration: 0.45,
///               options: .init(name: "badge.pulse",
///                              ease: .backOut,
///                              repetition: .mirrorValues,
///                              repetitionCount: 1,
///                              endState: .final),
///               fromValues: [\.alpha: 0.6],
///               toValues: [\.alpha: 1])
///     }
///
///     func cancelPulse() {
///         Tween.stopTweens(option: .final, withName: "badge.pulse")
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. The initializer registers the tween in a static registry, indexed by identifier and by name, and adds it to the frame driver.
/// 2. Each display frame, the driver runs the tween's timer callback on a background queue.
/// 3. The timer callback subtracts paused and background time from the wall clock, waits for ``Option/delay``, and applies the `fps` throttle (`1 / fps` seconds between accepted frames).
/// 4. When a frame is due, it sets ``deltaTime`` to the elapsed cycle time, clamped to ``duration``, and hops to the main thread.
/// 5. On the main thread, each key's value is `Ease.calculate(start, change, deltaTime, duration)`. The value is written to the view key path, then the delegate and callback receive it.
/// 6. On the final frame, `finishCycle()` advances ``currentCycle``, mirrors the values when configured, and either starts the next cycle or stops with ``Option/endState``.
/// 7. Start and change pairs are kept per key in `allValues`, so a cycle replays without recomputing the ranges.
///
/// ## Thread safety
///
/// - Mutable tween state is guarded by a recursive lock. ``isPaused``, ``restartTween()``, and ``stopTween(option:)`` take the lock and are safe from any thread.
/// - The registry is guarded by a `ThreadSafe` lock, and each driver table is guarded in the same way.
/// - Delegates and callbacks run after the lock is released, on the main thread for frames.
/// - Writes to UIKit properties happen only on the main thread. `DispatchQueue.asyncMainIfNeeded(_:)` runs the write inline when already on main and dispatches it otherwise.
/// - Create tweens on the main thread. The initializer writes the start values synchronously, so creating a tween from a background thread writes UIKit properties off the main thread.
///
/// ## Performance
///
/// The committed baseline has no benchmark for `Tween` itself. The parts it uses are measured:
///
/// - Ease evaluation (`testEaseCalculate`): about 6 ns per call on macOS and 8 ns on iOS, across all built-in curves.
/// - `ThreadSafe` reads and mutations, used by the registry and the driver: 6–7 ns.
///
/// Each accepted frame does one clock update, one ease call per key, one dictionary for the delegate, and two dispatches (driver to queue, queue to main). The frame budget is 5 µs per frame (PERFORMANCE.md). Tweens are cheap when the fps throttle limits the update rate and the number of keys is small. Each write goes through a key path and a string-keyed lookup, so keep the number of animated keys small.
///
/// - Complexity: Per accepted frame, O(k), where k is the number of animated keys. Per display frame, the driver is O(t), where t is the number of running tweens. Starting and stopping are O(1) on average.
/// - Important: The registry and the driver retain a running tween until it completes or is stopped. A tween with ``Option/repetitionCount`` set to `UInt32.max` runs until it is stopped.
/// - Important: The tween holds its target weakly. When the view is deallocated, the tween stops on its next frame with ``Behavior/current``.
/// - Important: Callback tweens have no target, so they do not stop when a view goes away. They stop when their cycles finish or when you call ``stopTween(option:)``.
/// - Important: `duration` must be greater than zero. With zero, the progress `deltaTime / duration` is not a number, and the final frame is never scheduled, so the tween does not complete.
/// - Important: Frames are delivered by `DisplayLinkDriver` on iOS and tvOS, which runs at 30 to 120 Hz. Other UIKit platforms use `TimerControl` at 60 Hz.
/// - Important: Gaps longer than 0.5 seconds between driver ticks count as background time, and the tween does not advance during them.
/// - SeeAlso: ``Option``, ``State``, ``Ease``, ``TweenDelegate``, ``TweenCallback``, ``stopTween(option:)``, ``restartTween()``, ``tweens(withName:)``.
public class Tween {
	
	/// Holds the view that a tween writes to, and maps string keys to its key paths.
	///
	/// The view is held weakly, so a tween never keeps its view alive.
	class Target {
		
		/// The animated view. Becomes `nil` when the view is deallocated, which stops the tween on its next frame.
		weak var view: UIView?
		
		/// Maps the string form of each key path to the key path, so string keys can address view properties.
		let keyPathMap: [String : ReferenceWritableKeyPath<UIView, CGFloat>]
		
		/// Reads or writes the view property that a key refers to.
		///
		/// Reads return zero, and writes do nothing, when the key or the view is missing.
		///
		/// - Parameter key: The string key of the property.
		subscript(_ key: String) -> CGFloat {
			get {
				guard let keyPath = keyPathMap[key] else { return 0 }
				return view?[keyPath: keyPath] ?? 0
			}
			set {
				guard let keyPath = keyPathMap[key] else { return }
				view?[keyPath: keyPath] = newValue
			}
		}
		
		/// Creates a target for a view.
		///
		/// - Parameters:
		///   - view: The view to animate.
		///   - paths: The dictionaries of start and end key paths. Their string forms become the keys.
		init(view: UIView, paths: [[ReferenceWritableKeyPath<UIView, CGFloat> : CGFloat]]) {
			self.view = view
			self.keyPathMap = paths.reduce(into: [:]) { result, pathDict in pathDict.keys.forEach { result["\($0)"] = $0 } }
		}
	}
	
	/// The phase of a ``Tween``, derived from ``deltaTime`` and ``currentCycle``.
	///
	/// Read ``currentState`` to decide what to show. The value is computed on every read, so it reflects the latest frame.
	///
	/// - Important: After a tween completes, ``currentState`` reports ``repeating``, because the cycle counter is advanced before the tween stops.
	public enum State {
		
		/// The tween has not moved past its start: `deltaTime` is zero and no cycle has completed.
		case starting
		
		/// A repeated cycle is active or waiting to start: ``currentCycle`` is greater than zero.
		case repeating
		
		/// The tween is between its start and end values in the current cycle.
		case updating
		
		/// The final frame of a tween that has no repetitions. It is reported only before the cycle is finished.
		case ending
	}
	
	/// What a ``Tween`` does with its target when it stops.
	///
	/// Pass a value to ``stopTween(option:)``, or set ``Option/endState`` for the natural end of the tween.
	public enum Behavior {
		
		/// Stops in place. The target keeps the values of the last frame.
		case current
		
		/// Moves the target to the end value of the current cycle, then stops.
		case final
	}
	
	/// How a repeated ``Tween`` plays each cycle after the first.
	///
	/// Repetition applies only when ``Option/repetitionCount`` is greater than zero.
	public enum Repetition {
		
		/// Each cycle restarts from the start values.
		case loop
		
		/// Each cycle swaps the start and end values, so the animation plays back and forth.
		case mirrorValues
		
		/// Swaps the start and end values like ``mirrorValues``, and also reverses the ``Ease``. For example, `smoothIn` becomes `smoothOut`.
		case mirrorValuesAndEase
	}
	
	/// The configuration of a ``Tween``.
	///
	/// Every field has a default, so pass only the fields you change:
	///
	/// ```swift
	/// let options = Tween.Option(name: "card.fade", ease: .smoothOut, delay: 0.2)
	/// ```
	public struct Option {
		
		/// The label used to find and stop groups of tweens with ``stopTweens(option:withName:)``. Changing it on a running tween re-indexes the tween.
		public var name: String?
		
		/// The easing curve applied to every key. The default is `.linear`.
		public var ease: Ease
		
		/// Seconds to wait before the first cycle starts. The default is `0`.
		public var delay: FPoint
		
		/// Whether the tween starts paused. Resume it with ``Tween/isPaused``.
		public var isPaused: Bool
		
		/// Whether the animation runs from the end values back to the start values.
		public var isReversed: Bool
		
		/// Whether the start and end values are offsets from the target's value when the tween starts. Callback tweens have no target, so this has no effect on them.
		public var isRelative: Bool
		
		/// How each cycle after the first is played. `nil` behaves like ``Repetition/loop``.
		public var repetition: Tween.Repetition?
		
		/// How many repetitions follow the first cycle. `0` plays once, and `UInt32.max` repeats until the tween is stopped.
		public var repetitionCount: UInt32
		
		/// Seconds to hold the end value before each repeated cycle starts.
		public var repetitionDelay: FPoint
		
		/// What happens to the target when the last cycle finishes.
		public var endState: Tween.Behavior
		
		/// Receives the eased values on every frame. The tween holds the delegate strongly until it stops.
		public var delegate: TweenDelegate?
		
		/// The maximum number of value updates per second. The default is `60`.
		public var fps: FPoint
		
		/// Creates options. Every parameter has a default.
		///
		/// - Parameters:
		///   - name: A label for grouped stops. The default is `nil`.
		///   - ease: The easing curve. The default is `.linear`.
		///   - delay: Seconds before the first cycle. The default is `0`.
		///   - isPaused: Whether the tween starts paused. The default is `false`.
		///   - isReversed: Whether the animation runs from the end values to the start values. The default is `false`.
		///   - isRelative: Whether the values are offsets from the target's current value. The default is `false`.
		///   - repetition: How repeated cycles are played. The default is `nil`.
		///   - repetitionCount: How many repetitions follow the first cycle. The default is `0`.
		///   - repetitionDelay: Seconds between cycles. The default is `0`.
		///   - endState: The behavior when the last cycle finishes. The default is `.current`.
		///   - delegate: The per-frame delegate. The default is `nil`.
		///   - fps: The maximum number of value updates per second. The default is `60`.
		public init(name: String? = nil,
					ease: Ease = .linear,
					delay: FPoint = 0,
					isPaused: Bool = false,
					isReversed: Bool = false,
					isRelative: Bool = false,
					repetition: Tween.Repetition? = nil,
					repetitionCount: UInt32 = 0,
					repetitionDelay: FPoint = 0,
					endState: Tween.Behavior = .current,
					delegate: TweenDelegate? = nil,
					fps: FPoint = 60.0) {
			self.name = name
			self.ease = ease
			self.delay = delay
			self.isPaused = isPaused
			self.isReversed = isReversed
			self.isRelative = isRelative
			self.repetition = repetition
			self.repetitionCount = repetitionCount
			self.repetitionDelay = repetitionDelay
			self.endState = endState
			self.delegate = delegate
			self.fps = fps
		}
	}
	
// MARK: - Properties
	
	/// The view wrapper that the tween writes to. `nil` for callback tweens.
	private var target: Target?
	
	/// The callback that receives the eased values, for callback tweens.
	private var callback: TweenCallback?
	
	/// The `[start, change]` pair of each key, computed when the start values are applied.
	private var allValues: [String : [CGFloat]] = [:]
	
	/// The tween clock time of the last accepted frame, used by the fps throttle.
	private var lastFrameTime: FPoint = 0
	
	/// The driver's background total that the tween has already accounted for.
	private var lastBackgroundTotal: FPoint = 0
	
	/// Whether the final frame of the current cycle has been scheduled. No further frames are scheduled until the cycle finishes.
	private var isFinalFrameScheduled: Bool = false
	
	/// Whether ``stopTween(option:)`` has run. A stopped tween ignores later frames.
	private var isStopped: Bool = false
	
	/// Guards the mutable state of the tween. It is recursive because a main-thread dispatch can run synchronously inside a locked section.
	private let lock = NSRecursiveLock()
	
	/// The live tweens, indexed by identifier and by name.
	private struct Registry {
		
		/// Every live tween, keyed by identifier.
		var tweens: [String : Tween] = [:]
		
		/// The identifiers of the tweens that share each name.
		var identifiersByName: [String : Set<String>] = [:]
		
		/// The name each identifier is indexed under, so the name index can be cleaned up.
		var nameByIdentifier: [String : String] = [:]
		
		/// Adds a tween and indexes it under its name.
		///
		/// - Parameters:
		///   - tween: The tween to add.
		///   - name: The name to index the tween under, or `nil` for no name.
		mutating func insert(_ tween: Tween, name: String?) {
			tweens[tween.identifier] = tween
			index(tween.identifier, name: name)
		}
		
		/// Removes a tween and its name index entry.
		///
		/// - Parameter identifier: The identifier of the tween to remove.
		mutating func remove(_ identifier: String) {
			tweens[identifier] = nil
			index(identifier, name: nil)
		}
		
		/// Moves an identifier to a new name in the name index.
		///
		/// The identifier is removed from its old name, and it is added to the new name only when the tween is still registered.
		///
		/// - Parameters:
		///   - identifier: The identifier to index.
		///   - name: The new name, or `nil` to remove the identifier from the name index.
		/// - Complexity: O(1) on average.
		mutating func index(_ identifier: String, name: String?) {
			if let oldName = nameByIdentifier.removeValue(forKey: identifier) {
				identifiersByName[oldName]?.remove(identifier)
				if identifiersByName[oldName]?.isEmpty == true { identifiersByName[oldName] = nil }
			}
			guard let name, tweens[identifier] != nil else { return }
			nameByIdentifier[identifier] = name
			identifiersByName[name, default: []].insert(identifier)
		}
	}
	
	/// The shared registry of live tweens. Guarded by a `ThreadSafe` lock.
	@ThreadSafe
	private static var registry: Registry = .init()
	
	/// A copy of every live tween.
	private static var tweens: [String: Tween] { registry.tweens }
	
#if os(iOS) || os(tvOS)
	/// The frame driver shared by all tweens. On iOS and tvOS it is a single display link.
	static var driver: FrameDriving { DisplayLinkDriver.shared }
#else
	/// The frame driver shared by all tweens. On other UIKit platforms it is a shared timer.
	static var driver: FrameDriving { TimerControl.shared }
#endif
	
	/// A unique key for this tween, used by the registry and the frame driver.
	public let identifier: String = UUID().uuidString
	
	/// The length of one cycle, in seconds. It must be greater than zero.
	public var duration: FPoint
	
	/// The configuration of the tween.
	///
	/// Changing ``Option/name`` re-indexes the tween for name lookups. The other fields are read by the frame loop, so changes take effect on the next frame.
	public var options: Option {
		didSet {
			guard oldValue.name != options.name else { return }
			let name = options.name
			Self._registry.mutate { $0.index(identifier, name: name) }
		}
	}
	
	/// The start value of each key.
	///
	/// For the view initializer, a key that is missing here starts at the target's current value. For callback tweens, a missing key starts at zero.
	public var fromValues: [String : CGFloat]
	
	/// The end value of each key.
	///
	/// A key that is missing here ends at the value the target had when the tween started. For callback tweens, a missing key ends at zero.
	public var toValues: [String : CGFloat]
	
	/// The view being animated. `nil` for callback tweens, and after the view is deallocated.
	public var targetView: UIView? { target?.view }
	
	/// Whether the start values have been captured. It becomes `true` on the main thread, after the initial values are applied.
	public private(set) var isReady: Bool = true
	
	/// Whether the current cycle runs with its values swapped, because of a mirrored repetition.
	public private(set) var isMirrored: Bool = false
	
	/// The seconds elapsed in the current cycle, clamped to ``duration``. It is zero before the first frame of the cycle.
	public private(set) var deltaTime: FPoint = 0
	
	/// The clock value of the first frame of the current cycle. It is zero until the first frame.
	public private(set) var beginTime: FPoint = 0
	
	/// The clock value of the latest frame tick, without paused and background time.
	public private(set) var currentTime: FPoint = 0
	
	/// The wall-clock time of the last pause transition. The tween uses it to measure how long it was paused.
	public private(set) var lastTime: FPoint = 0
	
	/// The wall-clock reference of the current cycle, moved forward by paused and background time.
	public private(set) var idleTime: FPoint = 0
	
	/// The number of cycles that have finished. It is zero during the first cycle.
	public private(set) var currentCycle: UInt32 = 0
	
	/// The phase of the tween, computed from ``deltaTime`` and ``currentCycle``. See ``State``.
	public var currentState: State {
		switch (deltaTime, currentCycle) {
		case (0.0, 0):
			return .starting
		case (0.0, _):
			return .repeating
		case (duration, let cycle) where cycle > 0:
			return .repeating
		case (duration, let cycle) where cycle >= options.repetitionCount:
			return .ending
		default:
			return .updating
		}
	}
	
	/// Whether the tween is paused.
	///
	/// Pausing records the time, and resuming adds the paused time to ``idleTime``, so the tween continues from where it stopped. Safe from any thread.
	public var isPaused: Bool {
		get { lock.withLock { options.isPaused } }
		set {
			lock.withLock {
				guard options.isPaused != newValue else { return }
				
				if lastTime == 0.0 || newValue {
					lastTime = CFAbsoluteTimeGetCurrent()
				}
				
				if !newValue {
					idleTime += CFAbsoluteTimeGetCurrent() - lastTime
				}
				
				options.isPaused = newValue
			}
		}
	}
	
// MARK: - Constructors
	
	/// Creates a tween that animates UIKit properties of a view, and starts it immediately.
	///
	/// The tween registers with the frame driver and runs until it completes or is stopped. The initializer applies the start values synchronously, so call it on the main thread. The return value is discardable, because the tween keeps itself alive until it stops.
	///
	/// ```swift
	/// Tween(card, duration: 0.45, options: .init(ease: .smoothOut), toValues: [\.alpha: 1])
	/// ```
	///
	/// - Parameters:
	///   - targetView: The view whose properties are animated. The tween holds it weakly.
	///   - duration: The duration in seconds. It must be greater than zero.
	///   - options: The tween options. See ``Tween/Option``.
	///   - fromValues: A dictionary defining the values from where the tween will start. If none is provided, the current values will be used.
	///   - toValues: A dictionary defining the values to where the tween will end.
	/// - Complexity: O(k), where k is the number of animated keys.
	@discardableResult public init(_ targetView: UIView,
								   duration: FPoint,
								   options: Option = .init(),
								   fromValues: [ReferenceWritableKeyPath<UIView, CGFloat> : CGFloat] = [:],
								   toValues: [ReferenceWritableKeyPath<UIView, CGFloat> : CGFloat] = [:]) {
		self.duration = duration
		self.options = options
		self.target = .init(view: targetView, paths: [fromValues, toValues])
		self.fromValues = fromValues.reduce(into: [:]) { $0["\($1.key)"] = $1.value }
		self.toValues = toValues.reduce(into: [:]) { $0["\($1.key)"] = $1.value }
		startTween()
	}
	
	/// Creates a tween that delivers eased values to a callback, and starts it immediately.
	///
	/// Use this initializer for values that are not view properties. Callback tweens have no target, so they do not stop when a view goes away. They stop when their cycles finish, or when you call ``stopTween(option:)``. Keep the returned tween, or set ``Option/name``, to stop it later.
	///
	/// ```swift
	/// Tween(duration: 1.0,
	///       options: .init(name: "progress", ease: .strongOut),
	///       fromValues: ["progress": 0],
	///       toValues: ["progress": 1]) { _, values in
	///     progressView.progress = Float(values["progress"] ?? 0)
	/// }
	/// ```
	///
	/// - Parameters:
	///   - duration: The duration in seconds. It must be greater than zero.
	///   - options: The tween options. See ``Tween/Option``.
	///   - fromValues: The start value of each key. Missing keys start at zero.
	///   - toValues: The end value of each key. Missing keys end at zero.
	///   - callback: Called with the tween and the eased values on every frame. The first call runs inside the initializer, and later calls run on the main thread.
	/// - Complexity: O(k), where k is the number of keys.
	@discardableResult public init(duration: FPoint,
								   options: Option = .init(),
								   fromValues: [String : CGFloat] = [:],
								   toValues: [String : CGFloat] = [:],
								   callback: TweenCallback? = nil) {
		self.duration = duration
		self.options = options
		self.callback = callback
		self.fromValues = fromValues
		self.toValues = toValues
		startTween()
	}
	
// MARK: - Protected Methods
	
	/// Registers the tween with the registry and the frame driver, then applies its start values.
	private func startTween() {
		lock.withLock {
			isReady = false
			currentCycle = 0
			resetTime()
		}
		let name = options.name
		Self._registry.mutate { $0.insert(self, name: name) }
		updateTargetValues()
		Self.driver.addItem(key: identifier, queue: .global(qos: .userInteractive)) {
			self.timerCallBack()
		}
	}
	
	/// Rewinds the clock for a new cycle. It clears the frame times and moves the wall-clock reference to now.
	private func resetTime() {
		beginTime = 0.0
		currentTime = 0.0
		lastFrameTime = 0.0
		isFinalFrameScheduled = false
		idleTime = CFAbsoluteTimeGetCurrent()
		lastBackgroundTotal = Self.driver.totalBackgroundTime
	}
	
	/// Completes the current cycle.
	///
	/// Advances ``currentCycle``. When repetitions remain, the values are mirrored if the repetition asks for it. When none remain, the tween stops with ``Option/endState``.
	private func finishCycle() {
		resetTime()
		currentCycle += 1
		
		guard currentCycle <= options.repetitionCount else {
			stopTween(option: options.endState)
			return
		}
		
		switch options.repetition {
		case .mirrorValues:
			isMirrored.toggle()
			setTargetValues(reverting: true, revertEase: false)
		case .mirrorValuesAndEase:
			isMirrored.toggle()
			setTargetValues(reverting: true, revertEase: true)
		default:
			break
		}
	}
	
	/// Applies the reverted start values on the main thread.
	///
	/// - Parameters:
	///   - reverting: Whether the values are swapped.
	///   - revertEase: Whether the easing curve is reversed too.
	private func setTargetValues(reverting: Bool, revertEase: Bool) {
		DispatchQueue.asyncMainIfNeeded {
			self.updateTargetValues(reverting: reverting, revertEase: revertEase)
		}
	}
	
	/// Captures the start values on the first call, and swaps them on later calls.
	///
	/// The first call computes the `[start, change]` pair of each key from the target's current values. Later calls swap the pair so that the next cycle runs in the opposite direction. Runs under `lock`.
	///
	/// - Parameters:
	///   - reverting: Whether the values are swapped.
	///   - revertEase: Whether the easing curve is reversed too.
	private func updateTargetValues(reverting: Bool, revertEase: Bool) {
		lock.lock()
		defer { lock.unlock() }
		
		if !isReady {
			isReady = true
			
			let allKeys = fromValues.merge(with: toValues, target: target)
			let isRelative = options.isRelative
			
			allKeys.forEach {
				let originalValue = target?[$0.key] ?? 0
				let fromValue = isRelative ? originalValue + $0.value[0] : $0.value[0]
				let toValue = isRelative ? originalValue + $0.value[1] : $0.value[1]
				let inValue = reverting ? toValue : fromValue
				let outValue = reverting ? fromValue - toValue : toValue - fromValue
				
				target?[$0.key] = inValue
				allValues[$0.key] = [inValue, outValue]
			}
		} else {
			allValues.forEach {
				let fromValue = $0.value[0]
				let toValue = $0.value[1]
				let inValue = fromValue + toValue
				let outValue = -toValue
				
				allValues[$0.key] = [inValue, outValue]
			}
		}
		
		if revertEase {
			options.ease = options.ease.reversed
		}
	}
	
	/// Applies the start values before the first frame of the first cycle, when the tween is still starting.
	private func preUpdateValues() {
		guard currentState == .starting && !isReady else { return }
		setTargetValues(reverting: options.isReversed, revertEase: false)
	}
	
	/// Finishes the cycle when its final frame has been delivered.
	private func postUpdateValues() {
		guard currentState != .starting && deltaTime == duration && isFinalFrameScheduled else { return }
		finishCycle()
	}
	
	/// Computes the eased value of each key at the current ``deltaTime``, writes the targets, and notifies the delegate and the callback.
	///
	/// The frame loop calls this on the main thread. The initializers call it directly, which is why they must run on the main thread.
	private func updateTargetValues() {
		let (currentValues, delegate, callback) = lock.withLock { () -> ([String : CGFloat], TweenDelegate?, TweenCallback?) in
			guard !isStopped else { return ([:], nil, nil) }
			preUpdateValues()
			var currentValues: [String : CGFloat] = [:]
			allValues.forEach {
				let value = options.ease.calculate($0.value[0], $0.value[1], deltaTime, duration)
				currentValues[$0.key] = value
				target?[$0.key] = value
			}
			return (currentValues, options.delegate, self.callback)
		}
		delegate?.tween(self, values: currentValues)
		callback?(self, currentValues)
		lock.withLock {
			guard !isStopped else { return }
			postUpdateValues()
		}
	}
	
	/// Runs on the driver queue for every display tick.
	///
	/// It stops the tween when its view is gone. Otherwise it advances the tween clock, applies the delay and the fps throttle, and sets ``deltaTime`` for the frame. When a frame is due, it schedules the main-thread update.
	private func timerCallBack() {
		if target != nil && target?.view == nil {
			stopTween(option: .current)
			return
		}
		
		let shouldUpdate = lock.withLock { () -> Bool in
			guard !isPaused else { return false }
			
			let backgroundTotal = Self.driver.totalBackgroundTime
			idleTime += backgroundTotal - lastBackgroundTotal
			lastBackgroundTotal = backgroundTotal
			currentTime = CFAbsoluteTimeGetCurrent() - idleTime
			
			let delay = currentCycle == 0 ? options.delay : options.repetitionDelay
			guard delay <= currentTime, !isFinalFrameScheduled else { return false }
			
			let isFirstFrame = beginTime == 0.0
			let isFinalFrame = !isFirstFrame && currentTime - beginTime >= duration
			let frameInterval = 1.0 / options.fps
			guard isFirstFrame || isFinalFrame || currentTime - lastFrameTime >= frameInterval else { return false }
			lastFrameTime = currentTime
			
			beginTime = (beginTime == 0.0) ? currentTime : beginTime
			deltaTime = min(currentTime - beginTime, duration)
			isFinalFrameScheduled = duration > 0 && deltaTime == duration
			return true
		}
		
		guard shouldUpdate else { return }
		
		DispatchQueue.asyncMainIfNeeded {
			self.updateTargetValues()
		}
	}
	
// MARK: - Exposed Methods
	
	/// Rewinds the tween to the start of its first cycle.
	///
	/// A paused tween stays paused. A mirrored tween returns to its original direction, and the values are reset on the main thread. Safe from any thread.
	public func restartTween() {
		lock.withLock {
			resetTime()
			
			if isMirrored {
				setTargetValues(reverting: true, revertEase: options.repetition == .mirrorValuesAndEase)
				isMirrored = false
			}
			
			DispatchQueue.asyncMainIfNeeded {
				self.lock.withLock {
					self.allValues.forEach {
						self.target?[$0.key] = $0.value[0]
					}
				}
			}
			
			currentCycle = 0
		}
	}
	
	/// Stops the tween and removes it from the registry and the frame driver.
	///
	/// A stopped tween can't be resumed. Create a new tween instead. Calling this again is harmless, except that `.final` sets the end values again. Safe from any thread.
	///
	/// - Parameter option: `.current` leaves the view at its last value. `.final` moves each value to the end of the current cycle.
	public func stopTween(option: Tween.Behavior = .current) {
		lock.withLock {
			isStopped = true
			
			switch option {
			case .final:
				if isMirrored {
					setTargetValues(reverting: true, revertEase: options.repetition == .mirrorValuesAndEase)
					isMirrored = false
				}
				
				if allValues.isEmpty {
					setTargetValues(reverting: options.isReversed, revertEase: false)
				}
				
				DispatchQueue.asyncMainIfNeeded {
					self.lock.withLock {
						self.allValues.forEach {
							self.target?[$0.key] = $0.value[0] + $0.value[1]
						}
					}
				}
			default:
				break
			}
		}
		
		Self._registry.mutate { $0.remove(identifier) }
		Self.driver.removeItem(key: identifier)
	}
}

// MARK: - Extension - Tween (Hashable)

extension Tween : Hashable {
	
	/// Hashes the tween by its identifier.
	///
	/// - Parameter hasher: The hasher to combine the identifier into.
	public func hash(into hasher: inout Hasher) {
		hasher.combine(identifier)
	}
	
	/// Returns whether two tweens are the same tween.
	///
	/// - Parameters:
	///   - lhs: The first tween.
	///   - rhs: The second tween.
	/// - Returns: `true` when both tweens have the same identifier.
	public static func == (lhs: Tween, rhs: Tween) -> Bool {
		lhs.identifier == rhs.identifier
	}
}

// MARK: - Extension - Tween

/// Registry lookups that find running tweens by their target view or by their name.
public extension Tween {
	
	/// Returns the running tweens whose target is the given view.
	///
	/// - Parameter target: The view whose tweens you want.
	/// - Returns: The tweens that animate `target`. The array is empty when there are none.
	/// - Complexity: O(t), where t is the number of running tweens.
	static func tweens(withTarget target: UIView) -> [Tween] {
		tweens.values.filter { $0.targetView == target }
	}
	
	/// Returns the running tweens that share a name.
	///
	/// - Parameter name: The name set in ``Tween/Option/name``.
	/// - Returns: The tweens with that name. The array is empty when there are none.
	/// - Complexity: O(m), where m is the number of tweens with that name.
	static func tweens(withName name: String) -> [Tween] {
		let candidates = _registry.mutate { registry in
			(registry.identifiersByName[name] ?? []).compactMap { registry.tweens[$0] }
		}
		return candidates.filter { tween in tween.lock.withLock { tween.options.name } == name }
	}
	
	/// Stops every running tween whose target is the given view.
	///
	/// Each matching tween is stopped with ``stopTween(option:)``.
	///
	/// - Parameters:
	///   - option: How to stop. `.current` leaves each view at its last value. `.final` moves each value to the end of its cycle.
	///   - target: The view whose tweens you want to stop.
	static func stopTweens(option: Tween.Behavior = .current, withTarget target: UIView) {
		tweens(withTarget: target).forEach { $0.stopTween(option: option) }
	}
	
	/// Stops every running tween that has the given name.
	///
	/// Each matching tween is stopped with ``stopTween(option:)``.
	///
	/// - Parameters:
	///   - option: How to stop. `.current` leaves each view at its last value. `.final` moves each value to the end of its cycle.
	///   - name: The name set in ``Tween/Option/name``.
	static func stopTweens(option: Tween.Behavior = .current, withName name: String) {
		tweens(withName: name).forEach { $0.stopTween(option: option) }
	}
}

extension Tween.State: CustomStringConvertible {
	
	/// A short label, with an emoji, for debug output.
	public var description: String {
		switch self {
		case .starting: return "starting 🟢"
		case .updating: return "updating ⚡️"
		case .repeating: return "repeating 🔄"
		case .ending: return "ending 🏁"
		}
	}
}

extension Tween.Behavior: CustomStringConvertible {
	
	/// A short label, with an emoji, for debug output.
	public var description: String {
		switch self {
		case .current: return "current ⏺️"
		case .final: return "final 🎯"
		}
	}
}

extension Tween.Repetition: CustomStringConvertible {
	
	/// A short label, with an emoji, for debug output.
	public var description: String {
		switch self {
		case .loop: return "loop 🔁"
		case .mirrorValues: return "mirror 🪞"
		case .mirrorValuesAndEase: return "mirrorWithEase ✨"
		}
	}
}

extension Tween : CustomStringConvertible {
	
	/// A debug description that includes the address, name, target, state, timing, progress, and current values.
	public var description: String {
		let address = "\(Unmanaged.passUnretained(self).toOpaque())"
		let name = options.name.map { " name = '\($0)'" } ?? ""
		let target = targetView.map { String(describing: type(of: $0)) } ?? "callback"
		let progress = duration > 0 ? Int((deltaTime / duration) * 100) : 0
		let components = [
			"ease = \(options.ease) 📈",
			"state = \(currentState)",
			"duration = \(String(format: "%.2f", duration))s ⏱️",
			"\(isPaused ? "paused ⏸️" : "running ▶️") = \(String(format: "%.2f", deltaTime))s (\(progress)%)",
			"fps = \(String(format: "%.0f", options.fps)) ⚡️",
			"cycle = \(currentCycle)/\(options.repetitionCount == .max ? "∞" : "\(options.repetitionCount)") 🔄",
			"endState = \(options.endState)",
			options.delay > 0 ? "delay = \(String(format: "%.2f", options.delay))s ⏲️" : nil,
			options.repetitionDelay > 0 ? "repeatDelay = \(String(format: "%.2f", options.repetitionDelay))s ⌛️" : nil,
			options.isReversed ? "reversed ◀️" : nil,
			options.isRelative ? "relative 🔗" : nil,
			"repetition = \(options.repetition?.description ?? "none")"
		].compactMap { $0 }
		
		let values = allValues.map { key, values in
			"\(key): \(String(format: "%.2f", values[0])) → \(String(format: "%.2f", values[0] + values[1]))"
		}.joined(separator: "; ")
		
		return "<Tween: \(address)\(name) target=\(target); \(components.joined(separator: "; ")); values = {\(values)}>"
	}
}
#endif
