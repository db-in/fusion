# Fusion Cheat Sheet

A dense reference for AI coding agents that write app code with Fusion. Pick the row that matches the request, then copy the matching snippet. Every pattern here is detailed in the linked article.

## When the user asks for X, use Y

| The user asks for | Use | Details |
|---|---|---|
| Persist a model across launches | ``DataManageable`` with `typealias Storage = FileManager` | <doc:ChoosingStorage> |
| Hot transient state, not persisted | ``DataManageable`` with `typealias Storage = StateStorage` | <doc:ChoosingStorage> |
| Store a secret (token, password) | ``DataManageable`` with `typealias Storage = Keychain` | <doc:ChoosingStorage> |
| Refresh a view model when keys change | `bind(key:to:_:)` | <doc:BindingsCombineAsync> |
| Receive every value of a key in a closure | `bind(key:cancellable:callback:)` | <doc:BindingsCombineAsync> |
| Consume updates with async/await | `stream(key:)` in a `for await` loop | <doc:BindingsCombineAsync> |
| Throttle a frequent write | Override `throttleInterval(forKey:)` | <doc:ThrottlingAndPersistence> |
| Share data with a widget or extension | `Bundle.appGroup`, then `FileManager` or `UserDefaults`, then `flushPendingWrites()` before the reload | <doc:SharingWithExtensions> |
| Call a JSON API | ``RESTBuilder`` with `execute` | <doc:NetworkToStorage> |
| Store an API response | `store(_:nonDestructive:_:)` or `map(_:nonDestructive:to:)` | <doc:NetworkToStorage> |
| Animate a view | ``Tween`` (UIKit: iOS, tvOS, visionOS) | <doc:AnimationWithTween> |
| Animate a number in text | `textAnimated(style:duration:animationCurve:fps:throttle:)` (UIKit, not watchOS) | <doc:TextAnimations> |
| Load a remote image in SwiftUI | ``AsyncImageCached`` | <doc:ImagePipeline> |
| Navigate with a flow | ``UserFlow`` with `startAsPush()`, `startAsRoot()` or `startAsModal(withNavigation:style:)` | <doc:CheatSheet> |

## Do not

- Do not use `FileManager` for hot transient state. Use `StateStorage`, which is RAM only and does no disk I/O.
- Do not forget `flushPendingWrites()` before asking a widget to reload. Pending asynchronous writes live only in the app's memory until they are saved.
- Do not store secrets in `UserDefaults` or with `FileManager`. The `FileManager` path writes without complete file protection, and `UserDefaults` is a plist in the app group. Use `Keychain`.
- Do not create `Keychain()` yourself. The class has no public initializer. Use `typealias Storage = Keychain` or `Keychain.shared`.
- Do not use `Tween`, `textAnimated`, or `UserFlow` on macOS or watchOS. They require UIKit and are not available there.
- Do not capture `self` strongly in a bind closure. The closure is retained by the global bind registry, so a strong capture keeps the object alive. Use `[weak self]`, or `bind(key:to:_:)`, which passes the owner to the action.
- Do not update UI in a `RESTBuilder` completion. It runs on a background queue. Use `map` or `asyncResponse` so the UI update hops to main.
- Do not store values that are not property-list types in `UserDefaults`. Use `FileManager` for `Codable` models.
- Do not throttle a value that must survive a crash. Pending writes are lost if the process dies.
- Do not rename a `DataManageable` type or move it inside another type. Its type name is part of every stored key.
- Do not share a `RESTBuilder` across requests whose URL changes. A shared builder is fine for a constant endpoint because it is immutable; build a new one per call when the URL carries per-request values.
- Do not expect `waitForValue` to tell a removal from a cancellation. Both return `nil`.

## Canonical snippets

### Persist a model

```swift
import Fusion

struct Profile: Codable {
    let id: String
    let name: String
}

enum ProfileStore: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case current
    }
}

ProfileStore.set(Profile(id: "1", name: "Ana"), forKey: .current)
let profile: Profile? = ProfileStore.value(forKey: .current)
```

### Hot transient state

```swift
enum UIState: DataManageable {
    typealias Storage = StateStorage

    enum Key: String {
        case isSigningIn
    }
}

UIState.set(true, forKey: .isSigningIn)
let signingIn: Bool? = UIState.value(forKey: .isSigningIn)
```

### Secrets

```swift
enum Secrets: DataManageable {
    typealias Storage = Keychain

    enum Key: String {
        case accessToken
    }
}

Secrets.set("token-value", forKey: .accessToken)
let token: String? = Secrets.value(forKey: .accessToken)
```

### Keep a view model up to date

```swift
@MainActor
@Observable
final class ProfileModel {
    private(set) var profile = ProfileStore.value(forKey: .current) as Profile?

    init() {
        ProfileStore.bind(key: .current, to: self) { $0.profile = ProfileStore.value(forKey: .current) }
    }
}
```

### Bind to a value

```swift
final class ProfileViewModel {

    init() {
        ProfileStore.bind(key: .current, cancellable: self) { [weak self] (profile: Profile?) in
            self?.render(profile)
        }
    }

    func render(_ profile: Profile?) { }
}
```

### Async stream

```swift
let watcher = Task {
    for await profile in ProfileStore.stream(key: .current) as AsyncStream<Profile?> {
        render(profile)
    }
}
```

### Throttle a write

```swift
enum Metrics: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case scrollOffset
    }

    static func throttleInterval(forKey key: Key) -> TimeInterval {
        0.5
    }
}
```

### Share with a widget

```swift
Bundle.appGroup = "group.com.example.app"

enum SharedStore: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case lastScore
    }
}

SharedStore.set(42, forKey: .lastScore)
SharedStore.flushPendingWrites()
WidgetCenter.shared.reloadAllTimelines()
```

Set `Bundle.appGroup` in the app and in the widget target, at launch, before any storage access.

### Call a JSON API

```swift
struct Weather: Codable {
    let temperature: Double
}

let weather = RESTBuilder<Weather>(url: "https://api.example.com/weather")
let (current, _) = try await weather.execute(headers: ["Accept": "application/json"])
```

### Store an API response

```swift
let profile = try await ProfileStore.store(.current) {
    try await RESTBuilder<Profile>(url: "https://api.example.com/me").execute().0
}
```

### Animate a view

```swift
let fade = Tween(view, duration: 0.3, options: .init(ease: .smoothOut), fromValues: [\.alpha: 0], toValues: [\.alpha: 1])
```

### Animate a number in text

```swift
"\(count) items".textAnimated(style: .counting)
```

### Load a remote image

```swift
AsyncImageCached(product.imageURL, maxPixelSize: 200) { image in
    image.resizable().scaledToFit()
} placeholder: {
    ProgressView()
}
```

### Navigate with a flow

```swift
let settings = UserFlow({ _ in SettingsViewController() })
settings.startAsPush()
```

## See also

- <doc:ChoosingStorage>
- <doc:BindingsCombineAsync>
- <doc:NetworkToStorage>
- <doc:SharingWithExtensions>
- ``DataManageable``
- ``DataBindable``
- ``RESTBuilder``
- ``Tween``
- ``AsyncImageCached``
- ``UserFlow``
