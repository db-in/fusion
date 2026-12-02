# Bindings, Combine, and AsyncStream

Every value written with `set` or `remove` is fanned out to the observers registered for that key. Fusion offers four observer styles: closure binds, selector binds, Combine publishers, and `AsyncStream`s. Closure and Combine observers receive values on the main queue after a hop with `asyncMain`. Streams receive values synchronously on the thread that performed the write. Each observer style has its own lifecycle, and the cancellable you pass in controls how long a closure bind stays alive.

## Delivery

```text
set(value, forKey:) on any thread
        |
        v
send(forKey:value:)     synchronous fan-out, on the writer's thread
        |
        +-- closure bind -------> asyncMain { callback(value) }          main queue
        +-- selector bind ------> asyncMain { target.perform(method) }   main queue
        +-- Combine publisher --> asyncMain { subject.send(value) }      main queue
        +-- AsyncStream --------> continuation.yield(value)              writer thread
```

The registry is keyed by namespace and key. Each observer is stored with a weak reference to its owner (`cancellable` or `target`). Writes that happen while the owner is gone are dropped and the entry is pruned.

## Closure binds

`bind(key:cancellable:callback:)` takes a callback of type `(T?) -> Void`. The type must match the value type you write. If it does not, the cast in the delivery path fails and the callback never runs. Pass `self` as the cancellable and capture `self` weakly.

`bindOnce(key:_:)` delivers the next value and removes the observer.

`unbind(key:cancellable:)` removes the observer before its owner deallocates.

## Selector binds

`bind(key:target:method:)` calls a method on an `NSObject` target. The target is held weakly, and the selector runs on the main queue.

## Combine publisher

`bind(key:)` returns an `AnyPublisher`. The publisher shares one `PassthroughSubject` per key and type. The observer is attached when the first subscriber arrives and detached when the last subscriber cancels.

```text
subscriber 1 ---+
subscriber 2 ---+--> one shared subject --> one registry entry for the key
subscriber 3 ---+
                 (attached on first, detached on last cancel)
```

## AsyncStream

`stream(key:bufferingPolicy:)` returns an `AsyncStream<T?>`. The default buffering policy is `.unbounded`. Use `.bufferingNewest(1)` when only the latest value matters. The observer is removed when the stream terminates, either because the iterating task was cancelled or because the loop was left.

`waitForValue(key:)` suspends until the next value arrives and returns it. It returns `nil` when the key is removed or when the calling task is cancelled.

## Example

```swift
import Fusion
import Combine

enum Scoreboard: DataManageable {
    typealias Storage = StateStorage

    enum Key: String {
        case score
    }
}

final class ScoreViewModel {
    private var cancellables = Set<AnyCancellable>()
    private var updates: Task<Void, Never>?

    func start() {
        Scoreboard.bind(key: .score, cancellable: self) { [weak self] (score: Int?) in
            self?.render(score)
        }

        let publisher: AnyPublisher<Int?, Never> = Scoreboard.bind(key: .score)
        publisher
            .sink { [weak self] score in self?.render(score) }
            .store(in: &cancellables)

        updates = Task { [weak self] in
            let stream = Scoreboard.stream(key: .score, bufferingPolicy: .bufferingNewest(1)) as AsyncStream<Int?>
            for await score in stream {
                await MainActor.run { self?.render(score) }
            }
        }
    }

    func render(_ score: Int?) {}
}
```

Writing a value notifies every observer:

```swift
Scoreboard.set(120, forKey: .score)
```

To wait for one update:

```swift
let next: Int? = await Scoreboard.waitForValue(key: .score)
```

## Complexity and cost

- `bind`, `bindOnce`, `unbind`, and `stream` register or remove one entry in the registry: O(1) per call, plus the cost of the registry lock.
- `send` is O(n), where n is the number of observers bound to the key. The baseline benchmark for fan-out to ten subscribers measures 3,256 ns on macOS and 3,408 ns on iOS.
- Each closure or Combine observer adds one main-queue hop per value. Hop cost is not measured in the baseline, so treat it as a scheduling cost, not as a per-frame budget item.
- A stream observer costs one `yield` per value on the writer's thread, and the buffer grows without limit under `.unbounded` if the consumer is slow.

## Common mistakes

- Capturing the cancellable strongly in a closure bind. The closure keeps the owner alive, so the observer never deallocates. Capture `self` weakly.
- Writing a value of one type and binding with another. The cast fails silently, and the callback never fires.
- Assuming stream values arrive on the main queue. They arrive on the writer's thread. Switch to `MainActor` before touching UI.
- Using `.unbounded` for a stream that drains slowly. Use `.bufferingNewest(1)` when only the latest value matters.
- Treating `waitForValue` as "non-nil only". It returns `nil` on removal or cancellation.
- Creating a new stream or bind on every layout pass. Register once in `start()` and keep the cancellable.
- Expecting a bind in one process to see writes from an extension. Bindings are in-process only.

## See also

- <doc:StorageArchitecture>
- <doc:NetworkToStorage>
- <doc:TextAnimations>
- ``DataBindable``
- `DataBindable.bind(key:cancellable:callback:)`
- `DataBindable.bindOnce(key:_:)`
- `DataBindable.stream(key:bufferingPolicy:)`
- ``DataBindable/waitForValue(key:)``
