//
//  Created by Diney Bomfim on 11/12/26.
//

import Foundation
#if canImport(UIKit) && !os(watchOS)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Definitions -

private struct PendingWrite {
	let value: Any?
	let generation: UInt64
	let write: () -> Void
}

private struct PendingState {
	var writes: [String : PendingWrite] = [:]
	var timers: [String : DispatchSourceTimer] = [:]
	var generation: UInt64 = 0
}

// MARK: - Type -

/// Coordinates the background writes of every ``DataManageable`` type, including throttled and asynchronous writes.
///
/// `StoragePersistence` keeps the values that wait to reach their Storage and writes them on one serial utility queue,
/// so ``DataManageable/set(_:forKey:)`` can return before any I/O happens. Only the latest pending value of each key is
/// written. It also flushes when the app resigns active, enters the background or terminates, so pending writes are not
/// lost at those moments. Call ``flushPendingWrites()`` when another process must read the storage right away. The type
/// has no cases and is used only through its static members.
///
/// ```text
/// set (async or throttled)
///   |
///   v
/// pending[key] = latest value              (ThreadSafe lock)
///   |
///   +-- async ----> queue.async ---------+
///   |                                    |
///   +-- throttled -> timer(interval) ----+--> commit(key) --> Storage.set
///                                        |
/// app resigns active / terminates        |
/// flushPendingWrites() --> cancel timers, commit every key
/// ```
///
/// ## Usage
///
/// ```swift
/// import Fusion
///
/// struct Session: Codable {
///     let token: String
/// }
///
/// enum AppStorage: DataManageable {
///     typealias Storage = FileManager
///
///     enum Key: String, CaseIterable {
///         case session
///     }
///
///     @Stored(AppStorage.self, key: .session)
///     static var session: Session?
/// }
///
/// AppStorage.session = Session(token: "abc123")
/// StoragePersistence.flushPendingWrites()
/// ```
///
/// ## Behind the scenes
///
/// 1. The shared state holds, for each key, the latest pending write with a generation number. A newer write replaces
///    the older one.
/// 2. Each queued write submits a commit to the serial queue. A commit writes only when its generation is still the
///    newest, so superseded values are skipped.
/// 3. A throttle starts one timer per key on its first write. When the timer fires, the latest value is committed.
///    Later writes do not restart the timer.
/// 4. Removing a key cancels its timer and drops its pending value.
/// 5. The lifecycle observers are registered on the first write. Each one calls ``flushPendingWrites()``.
/// 6. ``flushPendingWrites()`` runs on the queue. It cancels every timer, commits every pending key, and then waits
///    until the key index has been saved.
///
/// ## Thread safety
///
/// Pending writes sit behind a `ThreadSafe` lock. Commits run on the serial `utility` queue, and each Storage write runs
/// outside the lock, so a slow write never blocks a `set`. ``flushPendingWrites()`` blocks the calling thread until the
/// queue drains, so avoid calling it on the main thread while UI work is running. Writes happen off the main thread and
/// can wait behind other queued work under load.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - Idle ``flushPendingWrites()`` (`testFlushPendingWritesWhenIdle`): 134 ns / 197 ns.
/// - Flush of 50 pending `FileManager` writes (`testFlushPendingWritesWith50TrackedFileKeys`): 11.5 ms / 16.4 ms.
///
/// Queuing a write costs one lock and one queue submission, and the disk I/O runs later on the queue. The flush is the
/// expensive part, and its cost grows with the number of pending keys.
///
/// - Complexity: O(1) to queue a write. O(*p*) to flush, where p is the number of pending keys, plus their I/O.
/// - Important: Pending writes exist only in memory. If the process is killed before the queue runs, they are lost.
///   On watchOS no lifecycle flush is registered, so call ``flushPendingWrites()`` when the app moves to the background.
/// - SeeAlso: ``DataManageable/flushPendingWrites()``, ``DataManageable/persistsAsynchronously(forKey:)``,
///   ``DataManageable/throttleInterval(forKey:)``
public enum StoragePersistence {
	
// MARK: - Properties
	
	private static let queue = DispatchQueue(label: "Fusion.StoragePersistence", qos: .utility)
	private static let state = ThreadSafe<PendingState>(wrappedValue: .init())
	
	private static let lifecycleObservers: [NSObjectProtocol] = {
#if canImport(UIKit) && !os(watchOS)
		let names: [Notification.Name] = [
			UIApplication.willResignActiveNotification,
			UIApplication.didEnterBackgroundNotification,
			UIApplication.willTerminateNotification
		]
#elseif canImport(AppKit)
		let names: [Notification.Name] = [
			NSApplication.willResignActiveNotification,
			NSApplication.willTerminateNotification
		]
#else
		let names: [Notification.Name] = []
#endif
		return names.map {
			NotificationCenter.default.addObserver(forName: $0, object: nil, queue: nil) { _ in flushPendingWrites() }
		}
	}()
	
	static var pendingCount: Int { state.wrappedValue.writes.count }
	
// MARK: - Protected Methods
	
	private static func register(key: String, value: Any?, write: @escaping () -> Void) -> UInt64 {
		_ = lifecycleObservers
		return state.mutate {
			$0.generation &+= 1
			$0.writes[key] = PendingWrite(value: value, generation: $0.generation, write: write)
			return $0.generation
		}
	}
	
	private static func commit(key: String, generation: UInt64?) {
		let entry: PendingWrite? = state.mutate {
			guard let entry = $0.writes[key], generation == nil || entry.generation == generation else { return nil }
			return entry
		}
		guard let entry else { return }
		entry.write()
		state.mutate {
			if $0.writes[key]?.generation == entry.generation { $0.writes[key] = nil }
		}
	}
	
// MARK: - Internal Methods
	
	static func pendingValue(forKey key: String) -> (found: Bool, value: Any?) {
		guard let entry = state.wrappedValue.writes[key] else { return (false, nil) }
		return (true, entry.value)
	}
	
	static func enqueue(key: String, value: Any?, write: @escaping () -> Void) {
		let generation = register(key: key, value: value, write: write)
		queue.async { commit(key: key, generation: generation) }
	}
	
	static func throttle(key: String, value: Any?, interval: TimeInterval, write: @escaping () -> Void) {
		_ = register(key: key, value: value, write: write)
		state.mutate { state in
			guard state.timers[key] == nil else { return }
			let timer = DispatchSource.makeTimerSource(queue: queue)
			timer.schedule(deadline: .now() + interval)
			timer.setEventHandler {
				StoragePersistence.state.mutate { $0.timers[key] = nil }
				commit(key: key, generation: nil)
			}
			state.timers[key] = timer
			timer.resume()
		}
	}
	
	static func cancel(key: String) {
		state.mutate { state in
			state.timers.removeValue(forKey: key)?.cancel()
			state.writes[key] = nil
		}
	}
	
	static func waitForPendingWrites() {
		queue.sync { }
	}
	
// MARK: - Exposed Methods
	
	/// Saves every pending asynchronous or throttled write of every storage before returning.
	///
	/// Cancels the throttle timers, writes each pending value once, and waits until the key index has been saved.
	/// On iOS, tvOS and visionOS it also runs when the app resigns active, enters the background or terminates.
	/// On macOS it runs when the app resigns active or terminates. On watchOS it runs only when called.
	///
	/// - Complexity: O(*p*), where p is the number of keys with a pending write, plus their I/O.
	/// - Important: Blocks the calling thread until the writes finish.
	public static func flushPendingWrites() {
		queue.sync {
			let keys: [String] = state.mutate { state in
				state.timers.values.forEach { $0.cancel() }
				state.timers.removeAll()
				return Array(state.writes.keys)
			}
			keys.forEach { commit(key: $0, generation: nil) }
		}
		DataStorageableKeyTracking.flush()
	}
}
