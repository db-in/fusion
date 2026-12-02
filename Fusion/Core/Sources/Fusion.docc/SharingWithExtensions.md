# Sharing with Extensions

A widget or other extension is a separate process with its own memory. Fusion shares data with it through the app group: a `UserDefaults` suite and a directory in the shared container. Anything that lives only in one process's memory, such as ``StateStorage``, pending writes, and bindings, is invisible to the others. The app has to save before it asks an extension to read, and every process has to name the same app group.

## Setup

`Bundle.appGroup` is an in-memory static string that defaults to an empty string. Fusion does not read it from entitlements, so the app and every extension must set it at launch, to the same group identifier, before their first storage access.

- `UserDefaults.appGroup` is a `public static let`. It is created on first access with `UserDefaults(suiteName: Bundle.appGroup)`, and falls back to `UserDefaults.standard` if that returns `nil`. Set `Bundle.appGroup` before that first access, or the value is fixed to the fallback for the process lifetime.
- `FileManager.default.appGroup` resolves the shared container directory once per group identifier and caches it. If `Bundle.appGroup` is empty, or the system cannot resolve the group because the entitlement is missing, the temporary directory is used instead. The system can clear that directory, and nothing reports the fallback.
- In Debug builds, `FileManager.default.appGroup` writes into a `Debug` subfolder, and the namespace of every `DataManageable` type gets a `d-` prefix. The app and its extensions must run in the same build configuration, or they will not see each other's data.

## Flow between app and widget

```text
App process                               Widget process
----------------------------------------  ------------------------------------
Shared.set(value, forKey: .lastScore)
  InMemoryCache (app) updated
  write queued in app memory
Shared.flushPendingWrites()
  written to the app group container ---> file exists in the container
WidgetCenter.reloadAllTimelines() -----> timeline provider runs
                                          Shared.value(forKey: .lastScore)
                                            cache miss, read the file
```

## What an extension can and cannot see

Can see:

- Values saved to the app group `UserDefaults` suite. The write is synchronous by default.
- Values saved to the app group container by `FileManager` storage, once the app has flushed them.
- The key-tracking table that the app saved, because it is stored with the values.

Cannot see:

- Pending writes that are still queued in the app's memory. Call `flushPendingWrites()` first.
- ``StateStorage`` contents. The store is in RAM of one process.
- ``Keychain`` items. Fusion sets no access group, and the service name is the bundle identifier of the process that wrote the item.
- Bindings, streams, and Combine publishers. They work inside one process only, so they never fire across the boundary.
- The app's ``InMemoryCache``. An extension that has read a key before can keep returning its own cached copy of an older value.

## Example

Both the app and the widget run the same setup code. Put it in a shared file, and call it from the app's launch path and from the widget's entry point.

```swift
import Fusion

func configureSharedStorage() {
    Bundle.appGroup = "group.com.example.app"
}

enum SharedStore: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case lastScore
    }
}

enum SharedDefaults: DataManageable {
    typealias Storage = UserDefaults

    enum Key: String {
        case theme
    }
}
```

In the app, after a change that the widget displays:

```swift
configureSharedStorage()
SharedStore.set(42, forKey: .lastScore)
SharedStore.flushPendingWrites()
SharedDefaults.set("dark", forKey: .theme)
WidgetCenter.shared.reloadAllTimelines()
```

In the widget's timeline provider:

```swift
configureSharedStorage()
let score: Int? = SharedStore.value(forKey: .lastScore)
let theme: String? = SharedDefaults.value(forKey: .theme)
```

## Complexity and cost

- Resolving the app group URL after the first call is O(1). The baseline `testAppGroupURL` measures 45 ns on macOS and 41 ns on iOS.
- Accessing `URLCache.appGroup` measures 1,148 ns on iOS in the baseline (`testURLCacheAppGroupAccess`).
- The first read of a key in an extension process is a cold read from the container. A present key read from disk after a cache flush measures 16,692 ns on macOS and 38,495 ns on iOS in the baseline.
- ``DataManageable/flushPendingWrites()`` is O(p) in the number of pending keys. Flushing a tracked set of 50 file keys measures 11,494,000 ns on macOS and 16,405,000 ns on iOS, once.

## Common mistakes

- Setting `Bundle.appGroup` in the app but not in the extension. The extension then reads from the temporary directory and sees nothing.
- Setting `Bundle.appGroup` after `UserDefaults.appGroup` or `FileManager.default.appGroup` has been accessed. The value is fixed at first access.
- Building the app in Debug and the widget in Release. The namespaces and folders differ.
- Calling `WidgetCenter.shared.reloadAllTimelines()` before `flushPendingWrites()`. The widget reloads and reads the old file.
- Expecting ``StateStorage`` or ``Keychain`` values to reach the widget.
- Missing the app group entitlement on one target. The container cannot be resolved, so storage silently falls back to the temporary directory.

## See also

- <doc:ChoosingStorage>
- <doc:ThrottlingAndPersistence>
- <doc:StorageArchitecture>
- ``DataManageable``
- ``DataStorageable``
- ``Keychain``
- ``StateStorage``
