//
//  Created by Diney Bomfim on 11/12/26.
//

#if os(iOS) || os(tvOS)
import UIKit
import QuartzCore

// MARK: - Type -

/// A frame driver that calls registered callbacks on every display refresh. It is the frame source of ``Tween`` on iOS and tvOS.
///
/// A `CADisplayLink` runs on a dedicated thread, so tween frames do not depend on the main thread being free. The link asks for a rate between 30 and 120 Hz, and the system picks a rate in that range that matches the display. `Tween` uses it on iOS and tvOS in place of ``TimerControl``, because a display link paces the callbacks to the screen.
///
/// ```text
///  Tween, or any caller
///      │ addItem(key:queue:callback:)
///      ▼
///  startIfNeeded() ── isRunning = true ──► perform(startLink) on the driver thread
///                                                  │
///                                                  ▼
///                                        CADisplayLink (30 to 120 Hz)
///                                                  │ every display frame
///                                                  ▼
///  tick() ──► handleTick(at:) ──► clock.tick(at:) ── gaps over 0.5 s count as background
///                                                  │
///                                                  ▼
///                               for each item: queue.async(callback)
///
///  removeItem(key:) ── last item gone ──► stopIfNeeded() ──► stopLink()
/// ```
///
/// ## Usage
///
/// ```swift
/// let driver: FrameDriving = DisplayLinkDriver.shared
/// driver.addItem(key: "hud", queue: .main) {
///     print("next frame")
/// }
/// driver.removeItem(key: "hud")
/// ```
///
/// ## Behind the scenes
///
/// 1. `runLoopMain()` runs a `RunLoop` forever on the thread named `Fusion.DisplayLinkDriver`, with a user-interactive quality of service. The thread starts the first time it is used, and it is never stopped.
/// 2. The first `addItem` sets `isRunning`, resets the clock, and schedules `startLink()` on the thread. That creates one `CADisplayLink`, which joins the common run loop modes.
/// 3. `items` maps each key to its callback and queue. Adding an existing key replaces its entry.
/// 4. Each display frame calls `handleTick(at:)`, which updates the clock first. A gap of more than 0.5 seconds since the previous tick counts as background time.
/// 5. For each item, the tick calls `queue.async` with the callback. Unlike ``TimerControl``, the tick does not check the key again, so a callback that was already dispatched still runs after its key is removed.
/// 6. When the last item is removed, `stopIfNeeded()` schedules `stopLink()`. The link is invalidated only if no item was added in the meantime.
///
/// ## Thread safety
///
/// `items`, `clock`, and `isRunning` are each stored in a ``ThreadSafe`` value, so every access takes a lock. `displayLink` is read and written only on the driver thread, so it needs no lock. ``addItem(key:queue:callback:)`` and ``removeItem(key:)`` can be called from any thread, because they update the locked state and then hop to the driver thread. The callbacks run on the queue given to ``addItem(key:queue:callback:)``, not on the driver thread. ``itemsCount``, ``backgroundTime``, ``totalBackgroundTime``, and ``isActive`` are safe to read from any thread.
///
/// ## Performance
///
/// No baseline benchmark measures the driver. Each tick takes the clock lock once, reads the item table under its lock, and dispatches one block per item. The callbacks run on every frame, so keep them short. The frame budget in PERFORMANCE.md is 5 µs per frame. The README table measures ``ThreadSafe`` reads and mutations at 6–7 ns, so the locks themselves are cheap.
///
/// - Complexity: Each tick is O(*n*), where *n* is the number of items. Adding and removing an item are O(1) on average.
/// - Important: The whole file is compiled only for iOS and tvOS. Other platforms use ``TimerControl``.
/// - Important: The display sets the tick rate. The system chooses a rate between 30 and 120 Hz, and the link prefers 120 Hz.
/// - Important: Once started, the driver thread is never stopped. Only the display link is invalidated.
/// - SeeAlso: ``Tween``, ``TimerControl``, ``ThreadSafe``.
final class DisplayLinkDriver : NSObject, FrameDriving {
	
// MARK: - Properties
	
	/// The process-wide driver. ``Tween`` uses it on iOS and tvOS.
	static let shared: DisplayLinkDriver = .init()
	
	/// The registered callbacks, keyed by item key, each with the queue on which it runs. Guarded by a lock.
	private let items = ThreadSafe<[String : (callback: TimerCallback, queue: DispatchQueue)]>(wrappedValue: [:])
	/// The gap tracker that measures suspensions between ticks. Guarded by a lock.
	private let clock = ThreadSafe<TimerClock>(wrappedValue: .init())
	/// Whether the driver has been started and not stopped. Guarded by a lock.
	private let isRunning = ThreadSafe<Bool>(wrappedValue: false)
	/// The active display link. It is read and written only on the driver thread.
	private var displayLink: CADisplayLink?
	
	/// The dedicated thread that runs the run loop and owns the display link. It starts the first time it is used.
	private lazy var thread: Thread = {
		let thread = Thread { [weak self] in self?.runLoopMain() }
		thread.name = "Fusion.DisplayLinkDriver"
		thread.qualityOfService = .userInteractive
		thread.start()
		return thread
	}()
	
	/// The number of registered callbacks.
	///
	/// - Complexity: O(1).
	var itemsCount: Int { items.wrappedValue.count }
	
	/// The sum of every background gap the clock has measured, in seconds.
	///
	/// ``Tween`` compares this value with the total it last saw, and adds the difference to its idle time.
	var totalBackgroundTime: Double { clock.wrappedValue.totalGap }
	
	/// The gap before the latest tick, in seconds, when it was longer than 0.5 seconds. Otherwise it is `0`.
	var backgroundTime: Double { clock.wrappedValue.lastGap }
	
	/// Whether the driver is running, which means it was started and has not been stopped.
	var isActive: Bool { isRunning.wrappedValue }
	
// MARK: - Protected Methods
	
	/// Keeps the driver thread's run loop alive.
	///
	/// The loop adds a port so that it does not return at once, then runs in the default mode forever. Each pass runs inside an autorelease pool.
	private func runLoopMain() {
		let runLoop = RunLoop.current
		runLoop.add(NSMachPort(), forMode: .default)
		while true {
			autoreleasepool {
				_ = runLoop.run(mode: .default, before: .distantFuture)
			}
		}
	}
	
	/// Creates the display link on the driver thread, unless one already exists.
	///
	/// The link asks for 30 to 120 Hz, prefers 120 Hz, and joins the common run loop modes.
	@objc private func startLink() {
		guard displayLink == nil else { return }
		let link = CADisplayLink(target: self, selector: #selector(tick))
		link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
		link.add(to: .current, forMode: .common)
		displayLink = link
	}
	
	/// Invalidates the display link on the driver thread, if the driver is still running with no items.
	@objc private func stopLink() {
		let shouldStop = isRunning.mutate { running -> Bool in
			guard running, items.wrappedValue.isEmpty else { return false }
			running = false
			return true
		}
		guard shouldStop else { return }
		displayLink?.invalidate()
		displayLink = nil
	}
	
	/// Marks the driver as running and asks the driver thread to start the display link.
	///
	/// Does nothing when the driver is already running.
	private func startIfNeeded() {
		let shouldStart = isRunning.mutate { running -> Bool in
			guard !running else { return false }
			running = true
			return true
		}
		guard shouldStart else { return }
		clock.mutate { $0.lastTick = 0.0 }
		perform(#selector(startLink), on: thread, with: nil, waitUntilDone: false)
	}
	
	/// Asks the driver thread to stop the display link, when the driver is running and has no items.
	private func stopIfNeeded() {
		guard items.wrappedValue.isEmpty, isRunning.wrappedValue else { return }
		perform(#selector(stopLink), on: thread, with: nil, waitUntilDone: false)
	}
	
	/// Called by the display link on every frame. It forwards the current time to ``handleTick(at:)``.
	@objc func tick() {
		handleTick(at: CFAbsoluteTimeGetCurrent())
	}
	
	/// Updates the clock, then dispatches each registered callback to its queue.
	///
	/// - Parameter now: The current time in seconds, as returned by `CFAbsoluteTimeGetCurrent()`.
	/// - Complexity: O(*n*), where *n* is the number of items.
	func handleTick(at now: Double) {
		clock.mutate { $0.tick(at: now) }
		items.wrappedValue.values.forEach { item in
			item.queue.async(execute: item.callback)
		}
	}
	
// MARK: - Exposed Methods
	
	/// Registers a callback that runs on every display frame. Adding an existing key replaces its callback and queue.
	///
	/// - Parameters:
	///   - key: A unique key for the callback. Pass it to ``removeItem(key:)`` to remove the callback.
	///   - queue: The queue on which the callback runs.
	///   - callback: The closure that runs on every frame.
	/// - Complexity: O(1) on average.
	func addItem(key: String, queue: DispatchQueue, callback: @escaping TimerCallback) {
		items.mutate { $0[key] = (callback, queue) }
		startIfNeeded()
	}
	
	/// Removes the callback registered with a key. When the last item is removed, the display link is scheduled to stop on the driver thread.
	///
	/// - Parameter key: The key that was passed to ``addItem(key:queue:callback:)``.
	/// - Complexity: O(1) on average.
	func removeItem(key: String) {
		items.mutate { $0[key] = nil }
		stopIfNeeded()
	}
}
#endif
