# ``Fusion``

Fusion is a Swift framework for Apple platforms that bundles the app plumbing most projects rebuild: typed storage with an in-memory cache, reactive bindings, a typed REST client, UIKit and SwiftUI animation, an image pipeline, and a navigation coordinator.

Storage is the core of the framework. Every read and write goes through an in-memory cache first, and persistence runs either right away, on a background queue, or after a per-key throttle. Start with <doc:CheatSheet> if you are wiring Fusion into an app, or with <doc:ChoosingStorage> if you are picking where a value should live.

## Website

- [Fusion website](https://db-in.github.io/fusion/): overview, install and the two entry points
- [Online documentation](https://db-in.github.io/fusion/docs/documentation/fusion/): this reference, published on GitHub Pages
- [Benchmarks](https://db-in.github.io/fusion/benchmarks/): the live dashboard for every hot path

## Topics

### Storage

- ``DataManageable``
- ``DataBindable``
- ``Stored``
- ``StoredReadOnly``
- ``DataStorageable``
- ``StateStorage``
- ``Keychain``
- ``InMemoryCache``
- ``StoragePersistence``

### Networking

- ``RESTBuilder``
- ``RESTAuthenticator``
- ``RESTError``
- ``HTTPMethod``
- ``Response``
- ``Headers``

### Animation

- ``Tween``
- ``TweenDelegate``
- ``TweenCallback``
- ``Ease``
- ``Easing``

### Images

- ``AsyncImageCached``
- ``ImageConvertible``
- ``ImageDownloadCallback``
- ``ImageLoadOrDownloadCallback``

The `UIImage` and `String` helpers that load images, such as `UIImage.loadOrDownload(url:allowsBadge:storage:then:)`, `UIImage.loadCache(url:allowsBadge:storage:)`, `UIImage.flushCache(storage:)`, and `String.downloadImageIfNeeded(allowsBadge:storage:then:)`, are extensions on types from other frameworks. They are documented in <doc:ImagePipeline>.

### UI

- ``UserFlow``
- ``UserFlowHook``
- ``UserFlowUniversalLink``
- ``PresentationStyle``
- ``TextAnimationStyle``
- ``TextUpdateModifier``

### Core

- ``ThreadSafe``
- ``TextConvertible``
- ``Constant``
- ``Logger``
- ``AnyCodable``
- ``CaseDefaultable``
- ``CaseInsensitive``
- ``FPoint``
- ``Callback``

### Articles

- <doc:CheatSheet>
- <doc:ChoosingStorage>
- <doc:StorageArchitecture>
- <doc:ThrottlingAndPersistence>
- <doc:SharingWithExtensions>
- <doc:BindingsCombineAsync>
- <doc:NetworkToStorage>
- <doc:AnimationWithTween>
- <doc:TextAnimations>
- <doc:ImagePipeline>
- <doc:PerformanceBudgets>
