//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

/// A closure called on every tick of a ``TimerControl`` item.
public typealias TimerCallback = () -> Void

struct TimerClock {
	
	static let suspensionThreshold: Double = 0.5
	
	var lastTick: Double = 0.0
	var lastGap: Double = 0.0
	var totalGap: Double = 0.0
	
	mutating func tick(at now: Double) {
		let gap = lastTick > 0.0 ? now - lastTick : 0.0
		lastGap = gap > Self.suspensionThreshold ? gap : 0.0
		totalGap += lastGap
		lastTick = now
	}
}

protocol FrameDriving : AnyObject {
	var totalBackgroundTime: Double { get }
	func addItem(key: String, queue: DispatchQueue, callback: @escaping TimerCallback)
	func removeItem(key: String)
}

// MARK: - Type -

/// Calls many registered callbacks from one shared repeating timer that ticks at ``Constant/maxFps`` (60 times per second by default).
///
/// Use it when several parts of the interface need a regular tick, such as a progress indicator, a live counter, or an animation step,
/// and each one should not own its own `Timer`. All items share a single `DispatchSourceTimer`. It starts when the first item is added
/// and is cancelled when the last item is removed. Each item is identified by a string key, so the same key can be used to remove it later.
/// On iOS and tvOS, `Tween` uses a display link instead of this timer.
///
/// ```text
/// addItem(key:queue:callback:)
///        │ stores the item under a lock
///        ▼
///  items: [key: (callback, queue)]
///        ▲
///        │ every 1 / maxFps seconds
/// DispatchSourceTimer ──► handleTimerTick()
///                              │ records the gap since the last tick
///                              ▼
///                   for each item: queue.async { callback() }
/// ```
///
/// ## Usage
///
/// ```swift
/// final class StopwatchLabel {
///     private let key = UUID().uuidString
///     private var elapsedTicks = 0
///
///     func start() {
///         TimerControl.shared.addItem(key: key) { [weak self] in
///             self?.elapsedTicks += 1
///         }
///     }
///
///     func stop() {
///         TimerControl.shared.removeItem(key: key)
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. The internal items dictionary maps the caller's key to its callback and target queue. Adding an existing key replaces its entry.
/// 2. A `DispatchSourceTimer` on a private concurrent queue fires every `1 / maxFps` seconds. The first ``addItem(key:queue:callback:)`` creates it, and removing the last item cancels it.
/// 3. Each tick records the gap since the previous tick when that gap is longer than 0.5 seconds. That gap is what ``backgroundTime`` reports.
/// 4. For each item the tick dispatches the callback asynchronously to the item's queue. The dispatched block skips the call if the key has been removed by then.
///
/// ## Thread safety
///
/// The items, the timer, and the clock are each stored in a ``ThreadSafe`` value, so every access takes a lock.
/// ``addItem(key:queue:callback:)``, ``removeItem(key:)``, and ``removeAll()`` can be called from any thread.
/// Callbacks run on the queue given when the item was added, which is the main queue by default.
///
/// ## Performance
///
/// No baseline benchmark covers the timer tick. Each lock access is cheap: ``ThreadSafe`` reads and mutations measure
/// 6–7 ns in the README table. The tick cost grows with the number of items, because each tick copies the dictionary
/// and dispatches one block per item. Keep the callbacks short, since they run 60 times per second. The per-frame budget in
/// PERFORMANCE.md applies to them.
///
/// - Complexity: Adding and removing an item is O(1). Each tick is O(*n*), where *n* is the number of items.
/// - Important: Ticks are best effort. Under load a tick can arrive late or be skipped, so don't use the timer to count exact time.
/// - Important: Callbacks run on the main queue by default. Update the interface there, or pass another queue to ``addItem(key:queue:callback:)``.
/// - SeeAlso: ``shared``, ``Constant/maxFps``
final public class TimerControl {

// MARK: - Properties
	
	@ThreadSafe
	private var items: [String : (callback: TimerCallback, queue: DispatchQueue)] = [:]
	
	@ThreadSafe
	private var timer: DispatchSourceTimer?
	
	@ThreadSafe
	private var clock: TimerClock = .init()
	
	private lazy var timerQueue: DispatchQueue = { .init(label: "timer.\(UUID().uuidString)", attributes: .concurrent) }()
	
	/// The number of callbacks currently registered.
	///
	/// An item counts as soon as it is added, even before its first tick.
	///
	/// - Complexity: O(1).
	public var itemsCount: Int { items.count }
	
	/// The time the app spent suspended, measured as the gap between the last two ticks, in seconds.
	///
	/// The value is non-zero only on the first tick after a pause longer than 0.5 seconds, typically when the app returns from the background.
	/// On every other tick it is `0`. Use `totalBackgroundTime` to get the sum over the whole session.
	public var backgroundTime: Double { clock.lastGap }
	
	var totalBackgroundTime: Double { clock.totalGap }
	
	/// The app-wide timer. Use it unless a component needs its own isolated timer.
	public static let shared: TimerControl = TimerControl()

// MARK: - Constructors
	
	/// Creates an independent timer with no items.
	///
	/// Each instance owns its own dispatch source and queue, and starts them when its first item is added.
	/// Most code should use ``shared`` so that all callbacks share one timer.
	public init() {
		startIfNeeded()
	}

// MARK: - Protected Methods
	
	private func newDispatch(fps: FPoint = Constant.maxFps) -> DispatchSourceTimer {
		let source = DispatchSource.makeTimerSource(queue: timerQueue)
		source.schedule(deadline: .now(), repeating: Double(1.0 / fps))
		source.setEventHandler(handler: handleTimerTick)
		source.activate()
		return source
	}
	
	private func startIfNeeded() {
		_timer.mutate { timer in
			guard timer == nil, !items.isEmpty else { return }
			_clock.mutate { $0.lastTick = 0.0 }
			timer = newDispatch()
		}
	}
	
	private func cancelIfNeeded() {
		_timer.mutate { timer in
			guard items.isEmpty else { return }
			timer?.cancel()
			timer = nil
		}
	}
	
	func handleTimerTick() {
		let now = CFAbsoluteTimeGetCurrent()
		_clock.mutate { $0.tick(at: now) }
		
		items.forEach { item in
			let key = item.key
			let callback = item.value.callback
			let queue = item.value.queue
			queue.async { [weak self] in
				guard self?.items[key] != nil else { return }
				callback()
			}
		}
	}
	
// MARK: - Exposed Methods
	
	/// Registers a callback that runs on every tick of the timer.
	///
	/// The item is stored immediately, under the lock, so it is part of ``itemsCount`` right away. The first call happens on the
	/// next tick. Adding a key that already exists replaces its callback and queue.
	///
	/// - Parameters:
	///   - key: A unique key for the callback. Pass the same key to ``removeItem(key:)`` to remove it later.
	///   - queue: The queue on which the callback runs. The default is the main queue.
	///   - callback: The closure called on every tick.
	/// - Complexity: O(1) on average.
	public func addItem(key: String, queue: DispatchQueue = .main, callback: @escaping TimerCallback) {
		_items.mutate { $0[key] = (callback, queue) }
		startIfNeeded()
	}
	
	/// Removes the callback registered with a key.
	///
	/// When the last item is removed, the timer is cancelled. A callback that was already dispatched to its queue, but has not run yet,
	/// is skipped once its key is gone.
	///
	/// - Parameter key: The key that was passed to ``addItem(key:queue:callback:)``.
	/// - Complexity: O(1) on average.
	public func removeItem(key: String) {
		_items.mutate { $0[key] = nil }
		cancelIfNeeded()
	}
	
	/// Removes every callback and stops the timer.
	///
	/// Callbacks that were already dispatched to their queues but have not run yet are skipped.
	///
	/// - Complexity: O(*n*), where *n* is the number of items.
	public func removeAll() {
		_items.mutate { $0.removeAll() }
		cancelIfNeeded()
	}
	
// MARK: - Overridden Methods
	
}

extension TimerControl : FrameDriving { }

// MARK: - Extension - DispatchQueue

/// Helpers for dispatching work to the main queue without an extra hop when it is already there.
public extension DispatchQueue {
	
	/// Runs `work` synchronously when called on the main thread, otherwise schedules it asynchronously on the main queue.
	///
	/// Use it when the work must touch the interface but the caller may already be on the main thread.
	///
	/// - Parameter work: The closure to run on the main thread.
	/// - Important: On the main thread the closure runs before this call returns, so it can run inside the caller's own code.
	/// - Complexity: O(1), plus the cost of `work`.
	static func asyncMainIfNeeded(_ work: @escaping () -> Void) {
		if Thread.isMainThread {
			work()
		} else {
			DispatchQueue.main.async {
				work()
			}
		}
	}
}
