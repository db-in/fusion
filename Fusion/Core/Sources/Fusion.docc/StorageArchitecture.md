# Storage Architecture

Every ``DataManageable`` read and write goes through an in-memory cache first. A write updates that cache at once, then reaches the backend on one of three paths: a throttle window, a background queue, or the calling thread. A read is served from the cache, then from writes that are still pending, and only then from the backend. A small side store records which keys exist, so ``DataManageable/keys(prefix:)`` and ``DataManageable/removeAllKeys(except:)`` never need to scan the file system.

## Write path

```text
set(value, forKey: key)
  |
  v
[1] InMemoryCache.set              reads see the new value from now on
  |
  v
[2] Storage.track(key:isStored:)   key table updated in memory,
  |                                 side key saved later on keysQueue
  +-- throttleInterval > 0 -----> [3a] StoragePersistence.throttle
  |                                   fixed window, last value wins
  +-- persistsAsynchronously --> [3b] StoragePersistence.enqueue
  |                                   serial queue Fusion.StoragePersistence
  +-- otherwise -------------->  [3c] Storage.set on the calling thread
  |
  v
[4] send(forKey:value:)            bind closures, selectors, Combine, streams
```

Before step 1, a type that sets ``DataManageable/notifiesOnlyOnChange(forKey:)`` to `true` returns early when the value is unchanged, so steps 1 to 4 are skipped.

## Read path

```text
value(forKey: key)
  |
  v
[1] InMemoryCache.getOrLoad        hit: return the cached value
  |  miss
  v
[2] StoragePersistence.pendingValue  a write is still queued: return it
  |  not pending
  v
[3] Storage.value(forKey:)         read the backend and decode
  |
  v
[4] InMemoryCache.set              cache the loaded value
```

## Key tracking side store

``DataStorageable`` keeps a dictionary of the keys it holds. The dictionary lives in `InMemoryCache` under a name built from the storage type, such as `FileManager.keys`. The first access loads it from the backend. Each `track(key:isStored:)` call updates it in memory at once and schedules one save on a background queue, and calls made while that save is queued are merged into it. ``DataManageable/keys(prefix:)`` reads this table, so it costs time proportional to the number of tracked keys rather than the number of files.

`flushPendingWrites()` also drains this side store, so the table on disk matches the table in memory before another process reads it.

## Example

```swift
import Fusion

enum Library: DataManageable {
    typealias Storage = FileManager

    enum Key: String, CaseIterable {
        case books
        case lastOpened
    }

    static func throttleInterval(forKey key: Key) -> TimeInterval {
        key == .lastOpened ? 1 : 0
    }
}

Library.set(["Dune", "Hyperion"], forKey: .books)
Library.set(Date(), forKey: .lastOpened)

let books: [String]? = Library.value(forKey: .books)
let storedKeys = Library.keys()

Library.remove(keys: [.lastOpened])
Library.removeAllKeys(except: [.books])
```

## Complexity and cost

- A cache hit on read is O(1) on average and takes a lock. The baseline measures `InMemoryCache.getOrSet` at 74 ns on macOS and 73 ns on iOS over a mix that is mostly hits.
- A write costs O(1) on the calling thread, plus the cost of the chosen path. On the background path, the caller pays for the cache update and the queueing only. The baseline's file storage write measures 3,249 ns on macOS and 3,412 ns on iOS.
- A cache miss costs one backend read, O(s) in the encoded size s. A present key read from disk after a cache flush measures 16,692 ns on macOS and 38,495 ns on iOS.
- ``DataManageable/keys(prefix:)`` is O(n), where n is the number of tracked keys of that storage.
- ``DataManageable/removeAllKeys(except:)`` is O(n) in the number of tracked keys plus the number of cases in `allCases`.
- ``DataManageable/flushPendingWrites()`` on an idle queue measures 134 ns on macOS and 197 ns on iOS. With 50 tracked file keys it measures 11,494,000 ns on macOS and 16,405,000 ns on iOS, once.

## Common mistakes

- Reading the backend directly, for example with `T.loadFile(key:)`. The cache and the pending queue are skipped, so you can see a stale value.
- Renaming a `DataManageable` type, or moving it inside another type. Its type name is part of every stored key, so the old values are orphaned.
- Assuming Debug and Release share data. In Debug builds the key namespace gets a `d-` prefix, and `FileManager` writes into a `Debug` subfolder of the storage directory.
- Calling ``DataManageable/keys(prefix:)`` to find values written before the type was tracked. It reports tracked keys, not a file system scan.
- Calling ``DataManageable/flushPendingWrites()`` on the main thread during an animation or a scroll. It blocks the calling thread until the background queue drains.
- Writing the same value on every frame. Set ``DataManageable/notifiesOnlyOnChange(forKey:)`` to `true` for that key so unchanged writes return early.

## See also

- <doc:ChoosingStorage>
- <doc:ThrottlingAndPersistence>
- <doc:SharingWithExtensions>
- <doc:BindingsCombineAsync>
- ``DataManageable``
- ``DataStorageable``
- ``InMemoryCache``
- ``StoragePersistence``
