# Choosing a Storage

Fusion lets every ``DataManageable`` type pick one backend with `typealias Storage`. The four built-in choices are ``StateStorage``, `FileManager`, `UserDefaults`, and ``Keychain``. Each differs in durability, who can read the data, whether writes wait for the disk, and what a cold read costs. Choose the backend from the value's lifetime and sensitivity, not from habit.

## Decision table

| Storage | Survives relaunch | Readable by extensions | Default writes | Cold read cost | Use it for |
|---|---|---|---|---|---|
| `StateStorage` | No, RAM only | No, per process | Synchronous (`persistsAsynchronously` is `false`) | None. It is a dictionary in memory | Hot transient state: flags, screen state, values derived in this process |
| `FileManager` | Yes | Yes, through the app group container | Asynchronous (`persistsAsynchronously` is `true`) | File read and JSON decode. Measured at about 17 µs on macOS and 38 µs on iOS | `Codable` models, lists, caches, anything large |
| `UserDefaults` (app group suite) | Yes | Yes, through the app group suite | Synchronous (`persistsAsynchronously` is `false`) | Not measured in the baseline. Plist types only | Small settings that a widget also reads |
| `Keychain` | Yes | No, unless you add an access group yourself | Synchronous (`persistsAsynchronously` is `false`) | A keychain query and JSON decode. A write and read round trip measured 2.31 ms per operation on iOS | Secrets: tokens, passwords, keys |

Notes that the table depends on:

- `typealias Storage = UserDefaults` uses the app group suite, `UserDefaults(suiteName: Bundle.appGroup)`, and falls back to `UserDefaults.standard` only when that suite cannot be created.
- `FileManager` writes use the default `isSecure: false`, so files are not written with complete file protection. Do not use them for secrets.
- `Keychain` items use `kSecAttrAccessibleAfterFirstUnlock` and are scoped to the bundle identifier of the process that writes them.

## Decision flow

```text
Need to store a value?
  |
  +-- Is it a secret (token, password, key)?
  |     |
  |     +-- yes --> Keychain
  |
  +-- Must it survive a relaunch?
  |     |
  |     +-- no --> StateStorage
  |     |
  |     +-- yes
  |           |
  |           +-- Is it a small plist value that a widget reads?
  |           |     |
  |           |     +-- yes --> UserDefaults (app group suite)
  |           |     |
  |           |     +-- no  --> FileManager (app group container)
```

## Example

```swift
import Fusion

enum Session: DataManageable {
    typealias Storage = StateStorage

    enum Key: String {
        case isOnline
    }
}

enum Preferences: DataManageable {
    typealias Storage = UserDefaults

    enum Key: String {
        case distanceUnit
    }
}

enum Credentials: DataManageable {
    typealias Storage = Keychain

    enum Key: String {
        case refreshToken
    }
}

enum Library: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case books
    }
}

Session.set(true, forKey: .isOnline)
Preferences.set("metric", forKey: .distanceUnit)
Credentials.set("refresh-value", forKey: .refreshToken)
Library.set(["Dune", "Hyperion"], forKey: .books)
```

## Complexity and cost

- `StateStorage` get and set are O(1) on average and perform no disk I/O. The baseline benchmark for a `StateStorage` set followed by a read measures 2,872 ns on macOS and 2,820 ns on iOS.
- `FileManager` writes are O(s), where s is the encoded size. The file storage write benchmark measures 3,249 ns on macOS and 3,412 ns on iOS. A present key read from disk measures 16,692 ns on macOS and 38,495 ns on iOS. An absent key read measures 2,945 ns on macOS and 8,592 ns on iOS.
- `UserDefaults` has no baseline benchmark. Treat its cost as unmeasured and keep it out of per-frame code.
- `Keychain` reads and writes are O(s) plus a call into the system keychain service. The write and read round trip measures 10,150,276 ns per operation on macOS and 2,310,004 ns on iOS. Never read a keychain item on every render.
- Every read in every storage goes through ``InMemoryCache`` first, so a repeated read of the same key costs the cache lookup, not the backend.

## Common mistakes

- Using `FileManager` for hot transient state. Use `StateStorage`, which is RAM and has no disk I/O.
- Expecting `StateStorage` values to survive a relaunch. They do not.
- Assuming `typealias Storage = UserDefaults` means `UserDefaults.standard`. Fusion uses the app group suite.
- Storing a token in `FileManager` or `UserDefaults`. Use `Keychain`.
- Storing a `Codable` model in `UserDefaults`. Only property-list types belong there.
- Reading a `Keychain` value from a SwiftUI `body`, which runs on every render.
- Expecting `Keychain` items to be visible to a widget. Fusion sets no access group, so items are not shared.

## See also

- <doc:StorageArchitecture>
- <doc:ThrottlingAndPersistence>
- <doc:SharingWithExtensions>
- ``DataManageable``
- ``DataStorageable``
- ``StateStorage``
- ``Keychain``
- ``InMemoryCache``
