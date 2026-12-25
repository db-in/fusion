//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

private struct Keys {
	static var deinitCallbackKey: UInt8 = 0
}

struct Observers {
	
	var targets: [ObjectIdentifier : TargetWrapper] = [:]
	var owners: [ObjectIdentifier : OwnerBinding] = [:]
	
	mutating func remove(_ identifier: ObjectIdentifier) -> (TargetWrapper?, OwnerBinding?) {
		(targets.removeValue(forKey: identifier), owners.removeValue(forKey: identifier))
	}
}

struct Wrapper {

	@ThreadSafe
	static var all: [String : Observers] = [:]
	
	static let prefixes = ThreadSafe<[ObjectIdentifier : String]>(wrappedValue: [:])

	@discardableResult
	static func mutate<Result>(_ transform: (inout [String : Observers]) -> Result) -> Result {
		_all.mutate(transform)
	}
	
	static func attach(nameKey: String, identifier: ObjectIdentifier, object: AnyObject, callback: Any) {
		mutate { all in
			if let target = all[nameKey]?.targets[identifier] {
				target.binds.append(callback)
			} else {
				all[nameKey, default: .init()].targets[identifier] = TargetWrapper(object, callback: callback)
			}
		}
	}
	
	static func replace(nameKeys: [String], identifier: ObjectIdentifier, binding: OwnerBinding) {
		let replaced = mutate { all in
			nameKeys.map { all[$0, default: .init()].owners.updateValue(binding, forKey: identifier) }
		}
		withExtendedLifetime(replaced) { }
	}
	
	static func detach(nameKeys: Set<String>, identifier: ObjectIdentifier) {
		let removed = mutate { all in nameKeys.map { all[$0]?.remove(identifier) } }
		withExtendedLifetime(removed) { }
	}
	
	static func detach(nameKey: String, identifier: ObjectIdentifier) {
		let removed = mutate { $0[nameKey]?.remove(identifier) }
		withExtendedLifetime(removed) { }
	}
	
	private static func scheduleOwners(nameKey: String) -> [(identifier: ObjectIdentifier, target: TargetWrapper, binds: [Any?])] {
		var runs: [OwnerBinding.Run] = []
		let snapshot = mutate { all -> [(identifier: ObjectIdentifier, target: TargetWrapper, binds: [Any?])] in
			guard let observers = all[nameKey] else { return [] }
			if !observers.owners.isEmpty { runs = observers.owners.values.compactMap { $0.takeRun() } }
			return observers.targets.map { (identifier: $0.key, target: $0.value, binds: $0.value.binds) }
		}
		runs.forEach { DispatchQueue.main.async(execute: $0) }
		return snapshot
	}
	
	static func deliver<T>(nameKey: String, value: T?) {
		let snapshot = scheduleOwners(nameKey: nameKey)
		guard !snapshot.isEmpty else { return }
		var expired: [(ObjectIdentifier, TargetWrapper)] = []
		
		for entry in snapshot {
			guard entry.target.object != nil else {
				expired.append((entry.identifier, entry.target))
				continue
			}
			TargetWrapper.perform(entry.binds, value: value)
		}
		
		guard !expired.isEmpty else { return }
		mutate { all in
			expired.forEach { identifier, target in
				if all[nameKey]?.targets[identifier] === target { all[nameKey]?.targets[identifier] = nil }
			}
		}
	}
}

final class DeinitCallback {
	
	var nameKeys: Set<String> = []
	private let identifier: ObjectIdentifier
	
	private init(_ identifier: ObjectIdentifier) {
		self.identifier = identifier
	}
	
	deinit { Wrapper.detach(nameKeys: nameKeys, identifier: identifier) }
	
	static func attached(to object: AnyObject) -> DeinitCallback {
		if let callback = objc_getAssociatedObject(object, &Keys.deinitCallbackKey) as? DeinitCallback {
			return callback
		} else {
			let callback = DeinitCallback(ObjectIdentifier(object))
			objc_setAssociatedObject(object, &Keys.deinitCallbackKey, callback, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
			return callback
		}
	}
}

final class OwnerBinding {
	
	typealias Run = @Sendable @convention(block) () -> Void
	
	private let isPending = ThreadSafe(wrappedValue: false)
	private let action: @MainActor () -> Void
	private lazy var run: Run = { [weak self] in self?.perform() }
	
	init(_ action: @escaping @MainActor () -> Void) {
		self.action = action
	}
	
	func takeRun() -> Run? {
		isPending.mutate { pending in
			defer { pending = true }
			return !pending
		} ? run : nil
	}
	
	private func perform() {
		isPending.mutate { $0 = false }
		MainActor.assumeIsolated(action)
	}
}

final class TargetWrapper {	
	weak var object: AnyObject?
	var binds: [Any?] = []

	init(_ object: AnyObject?, callback: Any?) {
		self.object = object
		self.binds = [callback]
	}

	static func perform<T>(_ binds: [Any?], value: T?) {
		binds.forEach {
			if let stream = ($0 as? StreamInput<T>) {
				stream.yield(value)
			} else if let stream = ($0 as? StreamSignal) {
				stream.yield()
			} else if let callback = ($0 as? Input<T>) {
				asyncMain { callback(value) }
			} else if let callback = ($0 as? () -> Void) {
				asyncMain { callback() }
			}
		}
	}
}

private struct StreamInput<T> {
	let yield: Input<T>
}

private struct StreamSignal {
	let yield: () -> Void
}

/// A closure that receives the new value of a key. The value is `nil` when the key was removed.
///
/// Closures of this type run on the main queue, asynchronously.
public typealias Input<T> = (T?) -> Void

// MARK: - Type - DataBindable

/// A protocol that lets other objects observe the keys of a type and react to every update, with bindings that end
/// automatically.
///
/// Observers register an owner with an action, a closure, a target method, a Combine publisher or an `AsyncStream`. A
/// binding lasts as long as the object that owns it, which can be an instance of any class. When that object deallocates, its bindings are removed, so the
/// observer does not keep itself alive. Choose `DataBindable` when several views or view models must react to the same
/// key. It only delivers updates: the value itself is read through ``DataManageable``. ``DataManageable`` inherits from
/// this protocol, so every storage type is observable.
///
/// ```text
/// set(_:forKey:) / remove(keys:)
///        |
///        v
/// send(forKey:value:) --> observers of "Type.key" (owners and targets are weak)
///        |
///        +-- bind(key:to:) action -----> main queue -> action(owner), once per burst
///        +-- Input<T> closure ---------> main queue -> closure(value)
///        +-- () -> Void closure -------> main queue -> closure()
///        +-- target and selector ------> main queue -> perform(selector)
///        +-- AsyncStream -------------> yield on the sending thread
///        +-- Combine publisher --------> main queue (through the closure path)
/// ```
///
/// ## Usage
///
/// ```swift
/// import Fusion
///
/// enum Preferences: DataManageable {
///     typealias Storage = UserDefaults
///
///     enum Key: String, CaseIterable {
///         case theme
///     }
///
///     @Stored(Preferences.self, key: .theme)
///     static var theme: String?
/// }
///
/// @MainActor
/// final class ThemeModel {
///
///     private(set) var theme = Preferences.theme
///
///     init() {
///         Preferences.bind(key: .theme, to: self) { $0.theme = Preferences.theme }
///     }
/// }
/// ```
///
/// Use `bind(key:cancellable:callback:)` when every single value matters, because it delivers each update with its value:
///
/// ```swift
/// Preferences.bind(key: .theme, cancellable: self) { (theme: String?) in
///     print(theme ?? "default")
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. ``namespace(_:)`` builds the name `Type.key` from the conforming type's name and the key's raw value. Debug builds
///    add a `d-` prefix. The type part is computed once per type and cached.
/// 2. A registration stores a target in a table keyed by that name. A target holds its callbacks and a weak reference to
///    the cancellable, and the table is keyed by the cancellable's object identifier.
/// 3. ``send(forKey:value:)`` copies the live targets of the name under the lock, releases the lock, and then runs each
///    target's callbacks. Targets whose cancellable has deallocated are removed.
/// 4. `bind(key:to:_:)` stores one binding object for all its keys. A send marks it as pending and queues one main-queue
///    block. More sends do nothing until that block starts, clears the mark and runs the action. The sending thread never
///    touches the owner, so it can never be the one that releases it.
/// 5. When an owner or cancellable deallocates, a deinit hook attached to it through an associated object removes its
///    bindings. The hook stores the set of bound names, so binding a key again does not make it grow.
/// 6. A Combine publisher is shared per key and output type. Its first subscriber registers one binding, and its last
///    cancelled subscriber removes it.
/// 7. `bindOnce(key:_:)` registers a temporary holder object. Its callback removes the holder after the first call.
///
/// ## Thread safety
///
/// The binding table is guarded by a `ThreadSafe` lock, and ``send(forKey:value:)`` works from a copy of the target list.
/// A binding can therefore be added or removed while a send is running. Closures typed with ``Input`` or `() -> Void`
/// run on the main queue, so they can update the UI. `AsyncStream` bindings yield on the thread that sent the value.
/// The per-object deinit hook is not locked, so bind the same cancellable from one thread at a time.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - ``send(forKey:value:)`` to 10 subscribers (`testSendToTenSubscribers`, 2,000 sends): 3.3 µs / 3.4 µs per send.
///
/// Each send copies the target list and queues one main-queue block for each typed or void closure, so its cost grows
/// with the number of subscribers. A `bind(key:to:_:)` binding queues at most one block until its action runs, so the
/// other sends of a burst only check a flag (`testSendToTenOwners`).
///
/// - Complexity: O(1) per registration and per ``unbind(key:cancellable:)``. ``send(forKey:value:)`` is O(*n*), where n
///   is the number of cancellables bound to the key.
/// - Important: Names come from the type name and the key's raw value, so two types with the same name share bindings.
/// - Important: Typed closures are matched by the value's type, so a closure typed `(Int?)` receives only `Int` updates.
///   A removal reaches typed closures only through ``DataManageable/remove(keys:bindType:)`` with the matching type.
/// - Important: Bindings are not persisted. Bind again after the observer is recreated.
/// - SeeAlso: ``DataManageable``, ``DataManageable/set(_:forKey:)``, ``DataManageable/remove(keys:bindType:)``
public protocol DataBindable {

	/// The keys that this type can observe, usually a `String`-backed enum that lists every observable key.
	associatedtype Key : RawRepresentable
}

public extension DataBindable {
	
	internal static var prefix: String {
		let identifier = ObjectIdentifier(Self.self)
		if let cached = Wrapper.prefixes.mutate({ $0[identifier] }) { return cached }
		let value = "\(Constant.isDebug ? "d-" : "")\(Self.self)"
		Wrapper.prefixes.mutate { $0[identifier] = value }
		return value
	}
	
	/// Returns the name under which the bindings of a key are registered.
	///
	/// The name combines the type name and the key's raw value, for example `Preferences.theme`, with a `d-` prefix in
	/// debug builds.
	///
	/// - Parameter key: The key to name.
	/// - Returns: The registration name of the key.
	/// - Complexity: O(1) on average, after the first call for the type.
	static func namespace<T: RawRepresentable>(_ key: T) -> String { "\(prefix).\(key.rawValue)" }

	/// Binds a closure that runs on every update of a key, including its removal, which it receives as `nil`.
	///
	/// The closure runs on the main queue, asynchronously. Only updates whose value has type `T` reach it. The binding lasts
	/// while `cancellable` is alive, and it is removed when `cancellable` deallocates.
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - cancellable: The object that owns the binding, of any class. Its deallocation removes the binding.
	///   - callback: The closure that receives the new value.
	static func bind<T>(key: Key, cancellable: AnyObject, callback: @escaping Input<T>) {
		register(key: key, cancellable: cancellable, callback: callback)
	}
	
	/// Binds a closure that runs on every update of a key, including its removal.
	///
	/// The closure runs on the main queue, asynchronously, and receives no value. The binding lasts while `cancellable` is
	/// alive, and it is removed when `cancellable` deallocates.
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - cancellable: The object that owns the binding, of any class. Its deallocation removes the binding.
	///   - callback: The closure that runs on every update or removal of the key.
	static func bind(key: Key, cancellable: AnyObject, callback: @escaping (() -> Void)) {
		register(key: key, cancellable: cancellable, callback: callback)
	}
	
	private static func register(key: Key, cancellable: AnyObject, callback: Any) {
		let nameKey = namespace(key)
		
		Wrapper.attach(nameKey: nameKey, identifier: ObjectIdentifier(cancellable), object: cancellable, callback: callback)
		DeinitCallback.attached(to: cancellable).nameKeys.insert(nameKey)
	}
	
	/// Binds an owner to one or more keys and runs an action with that owner after they are updated or removed.
	///
	/// The owner is held weakly and passed to the action, so the closure does not need to capture it. The binding ends when
	/// the owner deallocates or when ``unbind(key:cancellable:)`` is called with the owner. Binding a key again to the same
	/// owner replaces the earlier binding made with this method, and keeps the callbacks registered with
	/// `bind(key:cancellable:callback:)`.
	///
	/// The action runs on the main queue, asynchronously. Updates sent before it runs are merged into one run, also across
	/// the keys of the same call, so read the latest values from the storage inside the action. An update sent during the
	/// action schedules another run. A run that is already queued does nothing once every key of the call was unbound or
	/// bound again, or once the owner deallocated.
	///
	/// ```swift
	/// Preferences.bind(key: .theme, .accent, to: self) { $0.reloadAppearance() }
	/// ```
	///
	/// - Complexity: O(*k*), where k is the number of keys.
	/// - Parameters:
	///   - keys: The keys to observe. They share one action and one pending run.
	///   - owner: The object that owns the binding, of any class. It is referenced weakly.
	///   - action: The closure that receives the owner after one or more updates or removals.
	/// - Important: Do not capture the owner strongly in the action. Use the owner that the action receives.
	/// - Important: Bind the same owner from one thread at a time.
	static func bind<Owner: AnyObject>(key keys: Key..., to owner: Owner, _ action: @escaping @MainActor (Owner) -> Void) {
		let nameKeys = keys.map { namespace($0) }
		let binding = OwnerBinding { [weak owner] in
			guard let owner else { return }
			action(owner)
		}
		
		Wrapper.replace(nameKeys: nameKeys, identifier: ObjectIdentifier(owner), binding: binding)
		DeinitCallback.attached(to: owner).nameKeys.formUnion(nameKeys)
	}
	
	/// Binds a method of a target object to every update of a key.
	///
	/// The target is held weakly. The method is performed on the main queue, asynchronously, so it must take no arguments.
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - target: The object that contains the method. It is referenced weakly.
	///   - method: The selector to perform on every update or removal of the key.
	static func bind(key: Key, target: NSObject, method: Selector) {
		bind(key: key, cancellable: target) { [weak target] in
			target?.perform(method)
		}
	}
	
	/// Removes every binding that a cancellable, target or owner registered for a key.
	///
	/// Use it to stop observing before the object deallocates. Calling it for a binding that does not exist does nothing.
	/// When the object was bound to several keys in one call, the other keys stay bound.
	///
	/// - Complexity: O(1) on average.
	/// - Parameters:
	///   - key: The key whose bindings are removed.
	///   - cancellable: The object of any class that was passed to an earlier `bind` call as its cancellable, target or owner.
	static func unbind(key: Key, cancellable: AnyObject) {
		Wrapper.detach(nameKey: namespace(key), identifier: ObjectIdentifier(cancellable))
	}
	
	/// Binds a closure that runs on the next update of a key, receives its value, and then removes itself.
	///
	/// The closure runs on the main queue. It also runs for a removal, which it receives as `nil`. Only updates whose value
	/// has type `T` reach it.
	///
	/// ```swift
	/// Preferences.bindOnce(key: .theme) { (theme: String?) in
	///     print(theme ?? "default")
	/// }
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - completion: The closure that receives the next value of the key.
	static func bindOnce<T>(key: Key, _ completion: @escaping (T?) -> Void) {
		let holder = NSObject()
		bind(key: key, cancellable: holder) { (value: T?) in
			completion(value)
			unbind(key: key, cancellable: holder)
		}
	}
	
	/// Binds a closure that runs on the next update or removal of a key and then removes itself.
	///
	/// The closure runs on the main queue and receives no value.
	///
	/// ```swift
	/// Preferences.bindOnce(key: .theme) {
	///     reloadTheme()
	/// }
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - completion: The closure that runs on the next update or removal of the key.
	static func bindOnce(key: Key, _ completion: @escaping () -> Void) {
		let holder = NSObject()
		bind(key: key, cancellable: holder) {
			completion()
			unbind(key: key, cancellable: holder)
		}
	}
	
	/// Passes an update of a key to every live binding of that key.
	///
	/// Typed closures receive `value` when its type matches their type. Void closures receive only the notification. Pass
	/// `nil` to signal a removal. Bindings whose cancellable has deallocated are removed during the call.
	///
	/// - Complexity: O(*n*), where n is the number of cancellables bound to the key.
	/// - Parameters:
	///   - key: The key that was updated.
	///   - value: The new value of the key, or `nil` for a removal.
	static func send<T>(forKey key: Key, value: T?) {
		Wrapper.deliver(nameKey: namespace(key), value: value)
	}
}

#if canImport(Combine)
import Combine

private final class SharedPublisher<Output> {
	
	let publisher: AnyPublisher<Output, Never>
	
	init(nameKey: String, deliver: @escaping (PassthroughSubject<Output, Never>) -> Any) {
		let subject = PassthroughSubject<Output, Never>()
		let holder = NSObject()
		let identifier = ObjectIdentifier(holder)
		let subscribers = ThreadSafe(wrappedValue: 0)
		let callback = deliver(subject)
		
		publisher = subject
			.handleEvents(receiveSubscription: { _ in
				subscribers.mutate {
					$0 += 1
					guard $0 == 1 else { return }
					Wrapper.attach(nameKey: nameKey, identifier: identifier, object: holder, callback: callback)
				}
			}, receiveCancel: {
				subscribers.mutate {
					$0 -= 1
					guard $0 == 0 else { return }
					Wrapper.detach(nameKey: nameKey, identifier: identifier)
				}
			})
			.eraseToAnyPublisher()
	}
}

private struct SharedPublisherKey : Hashable {
	let nameKey: String
	let type: ObjectIdentifier
}

private let sharedPublishers = ThreadSafe<[SharedPublisherKey : Any]>(wrappedValue: [:])

private func sharedPublisher<Output>(nameKey: String, deliver: @escaping (PassthroughSubject<Output, Never>) -> Any) -> AnyPublisher<Output, Never> {
	let key = SharedPublisherKey(nameKey: nameKey, type: ObjectIdentifier(Output.self))
	return sharedPublishers.mutate { all in
		if let existing = all[key] as? SharedPublisher<Output> { return existing.publisher }
		let shared = SharedPublisher<Output>(nameKey: nameKey, deliver: deliver)
		all[key] = shared
		return shared.publisher
	}
}

public extension DataBindable {
	
	/// Creates a publisher that emits each time the key is updated or removed.
	///
	/// The binding is attached while at least one subscriber is alive and removed when the last subscriber cancels, so
	/// SwiftUI's `onReceive` removes it when its view goes away. Publishers are shared by key and output type, and events
	/// are emitted on the main queue.
	///
	/// ```swift
	/// Text(title)
	///     .onReceive(Preferences.bind(key: .theme)) {
	///         refresh()
	///     }
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameter key: The key to observe.
	/// - Returns: A publisher that emits once for each update or removal of the key.
	static func bind(key: Key) -> AnyPublisher<Void, Never> {
		sharedPublisher(nameKey: namespace(key)) { subject in
			{ () -> Void in subject.send() }
		}
	}
	
	/// Creates a publisher that emits the new value each time the key is updated, and `nil` when it is removed.
	///
	/// The binding is attached while at least one subscriber is alive and removed when the last subscriber cancels.
	/// Only updates whose value has type `T` are emitted. Events are emitted on the main queue.
	///
	/// ```swift
	/// let themePublisher: AnyPublisher<String?, Never> = Preferences.bind(key: .theme)
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameter key: The key to observe.
	/// - Returns: A publisher that emits the optional value of the key on each update or removal.
	static func bind<T>(key: Key) -> AnyPublisher<T?, Never> {
		sharedPublisher(nameKey: namespace(key)) { subject in
			{ (value: T?) -> Void in subject.send(value) } as Input<T>
		}
	}
}
#endif

public extension DataBindable {
	
	/// Creates an `AsyncStream` that yields each new value of a key, and `nil` when the key is removed.
	///
	/// The binding is created immediately and removed when the stream terminates, either because the iterating task is
	/// cancelled or because the loop exits. Values are yielded on the thread that sent them, not on the main queue.
	/// Only updates whose value has type `T` are yielded.
	///
	/// ```swift
	/// for await theme: String? in Preferences.stream(key: .theme) {
	///     print(theme ?? "default")
	/// }
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - bufferingPolicy: How values are buffered while the consumer is busy. The default keeps every value.
	/// - Returns: A stream of the optional value of the key.
	static func stream<T>(key: Key, bufferingPolicy: AsyncStream<T?>.Continuation.BufferingPolicy = .unbounded) -> AsyncStream<T?> {
		AsyncStream(bufferingPolicy: bufferingPolicy) { continuation in
			let holder = NSObject()
			register(key: key, cancellable: holder, callback: StreamInput<T> { continuation.yield($0) })
			continuation.onTermination = { _ in unbind(key: key, cancellable: holder) }
		}
	}
	
	/// Creates an `AsyncStream` that yields once for each update or removal of a key.
	///
	/// The binding is created immediately and removed when the stream terminates, either because the iterating task is
	/// cancelled or because the loop exits. Signals are yielded on the thread that sent them, not on the main queue.
	///
	/// ```swift
	/// for await _ in Preferences.stream(key: .theme) as AsyncStream<Void> {
	///     reloadTheme()
	/// }
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameters:
	///   - key: The key to observe.
	///   - bufferingPolicy: How signals are buffered while the consumer is busy. The default keeps every signal.
	/// - Returns: A stream that yields once for each update or removal of the key.
	static func stream(key: Key, bufferingPolicy: AsyncStream<Void>.Continuation.BufferingPolicy = .unbounded) -> AsyncStream<Void> {
		AsyncStream(bufferingPolicy: bufferingPolicy) { continuation in
			let holder = NSObject()
			register(key: key, cancellable: holder, callback: StreamSignal { continuation.yield() })
			continuation.onTermination = { _ in unbind(key: key, cancellable: holder) }
		}
	}
	
	/// Suspends until the next update or removal of a key.
	///
	/// The method returns early when the current task is cancelled.
	///
	/// ```swift
	/// await Preferences.waitForNotification(key: .theme)
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameter key: The key to observe.
	static func waitForNotification(key: Key) async {
		for await _ in stream(key: key) as AsyncStream<Void> { return }
	}
	
	/// Suspends until the next update of a key, and returns the new value.
	///
	/// The method returns `nil` when the key is removed, and also when the current task is cancelled.
	///
	/// ```swift
	/// let theme: String? = await Preferences.waitForValue(key: .theme)
	/// ```
	///
	/// - Complexity: O(1).
	/// - Parameter key: The key to observe.
	/// - Returns: The next value of the key, or `nil` when it was removed or the task was cancelled.
	static func waitForValue<T>(key: Key) async -> T? {
		for await value in stream(key: key) as AsyncStream<T?> { return value }
		return nil
	}
}
