# Throttling and Persistence

A throttle limits how often a key reaches its backend. Fusion opens a fixed window at the first write to a key, keeps only the latest value while the window is open, and writes that value when the window closes. Asynchronous persistence moves the backend write off the calling thread. Both trade a short window of possible loss for fewer disk writes, so the choice depends on what a crash may cost.

## Throttle timeline

The window is fixed. A later write updates the pending value but does not move the deadline, so this is a throttle, not a debounce.

```text
time    call              pending value   backend
0.00    set("A")          A               window opens, closes at 1.00
0.30    set("B")          B               window unchanged
0.90    set("C")          C               window unchanged
1.00    window closes     -               writes "C"
1.40    set("D")          D               new window, closes at 2.40
2.40    window closes     -               writes "D"
```

Reads do not wait for the window. ``InMemoryCache`` holds the new value from the moment of each `set`, so at 0.30 a read returns `"B"`, and at 0.90 it returns `"C"`.

## Enabling a throttle or async persistence

The defaults come from the storage type: `persistsAsynchronously` is `false` for `StateStorage`, `Keychain`, and `UserDefaults`, and `true` for everything else. Both can be overridden per key.

```swift
import Fusion

enum Editor: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case draftText
        case caretPosition
        case documentID
    }

    static func throttleInterval(forKey key: Key) -> TimeInterval {
        switch key {
        case .caretPosition: return 0.5
        case .draftText: return 2
        default: return 0
        }
    }

    static func persistsAsynchronously(forKey key: Key) -> Bool {
        key != .documentID
    }
}

Editor.set("Hello", forKey: .draftText)
Editor.set("Hello, world", forKey: .draftText)
let draft: String? = Editor.value(forKey: .draftText)
Editor.flushPendingWrites()
```

A key with a throttle interval above 0 always takes the throttle path, even if `persistsAsynchronously` is `false`. The check order is throttle first, then asynchronous, then synchronous.

## When pending writes are saved

- On iOS, tvOS, and visionOS, Fusion saves all pending writes when the app resigns active, enters the background, or terminates.
- On macOS, it saves them when the app resigns active or terminates. AppKit has no background notification in this path.
- On watchOS, nothing is saved automatically. Call ``DataManageable/flushPendingWrites()`` when the app moves to the background.
- Any platform: call ``DataManageable/flushPendingWrites()`` before another process reads the same storage.

Flushing cancels every throttle timer, saves the latest pending value of each key, and then saves the key-tracking table. It blocks the calling thread until the work is done.

## Crash semantics

A pending write exists only in memory until its backend write runs. If the process crashes, is killed, or runs out of memory, the pending write is lost. The backend keeps the last value that was saved, not the last value that was set. Terminate notifications are not delivered after a crash, so nothing saves the pending writes at that point.

For a key whose loss is unacceptable, use synchronous persistence and no throttle. Set `persistsAsynchronously` to `false` and leave `throttleInterval` at `0`.

## When not to throttle

- Values that must survive a crash, such as an unsaved edit that the user has not confirmed, or a purchase state.
- Values that a widget or extension reads right away, unless you call `flushPendingWrites()` before the reload.
- Keys written once per user action. The window only adds delay to the disk write.
- Keys in `StateStorage`, because it has no disk. A throttle on those keys only adds a queue hop.
- Keychain and UserDefaults keys that are already synchronous, unless you have measured a reason to change them.

## Complexity and cost

- A throttled `set` is O(1): it updates the in-memory cache, the key table, and the pending entry under a lock. Each key has at most one timer, so the backend is written at most once per key per interval.
- An asynchronous `set` is O(1) on the caller, plus the backend write on the queue. Repeated writes to the same key before the queue runs are coalesced, so only the latest reaches the backend.
- ``DataManageable/flushPendingWrites()`` costs O(p) backend writes, where p is the number of pending keys. The baseline measures an idle flush at 134 ns on macOS and 197 ns on iOS. A flush with 50 tracked file keys measures 11,494,000 ns on macOS and 16,405,000 ns on iOS, once.
- A read of a pending key is served from the cache, so it adds no backend cost.

## Common mistakes

- Expecting a debounce. Each write does not reset the window, so the value reaches the disk at most one interval after the first write.
- Throttling a key that a widget reads, and then reloading the widget without calling `flushPendingWrites()` first.
- Throttling a value that must survive a crash.
- Calling `flushPendingWrites()` on the main thread during an animation or a scroll, because it blocks until the queue drains.
- Forgetting the manual flush on watchOS when the app goes to the background.
- Assuming `UserDefaults` writes are asynchronous by default. They are synchronous.

## See also

- <doc:StorageArchitecture>
- <doc:ChoosingStorage>
- <doc:SharingWithExtensions>
- ``DataManageable``
- ``StoragePersistence``
- ``InMemoryCache``
