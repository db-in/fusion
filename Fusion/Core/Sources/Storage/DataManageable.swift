//
//  Created by Diney Bomfim on 6/14/23.
//

import Foundation

// MARK: - Definitions -

private func isEqualValue<L : Equatable>(_ lhs: L, _ rhs: Any) -> Bool {
	guard let rhs = rhs as? L else { return false }
	return lhs == rhs
}

private func isSameValue(_ lhs: Any?, _ rhs: Any?) -> Bool {
	switch (lhs, rhs) {
	case (nil, nil):
		return true
	case let (lhs as any Equatable, rhs?):
		return isEqualValue(lhs, rhs)
	default:
		return false
	}
}

/// A property wrapper that reads and writes a `Codable` value through a ``DataManageable`` type.
///
/// Use `@Stored` on a static property of a `DataManageable` type when the value must survive launches or be shared
/// between processes. Reads call ``DataManageable/value(forKey:)`` and writes call ``DataManageable/set(_:forKey:)``,
/// so the property follows the cache, throttling and persistence rules of its key. Use ``StoredReadOnly`` when the
/// property must never write.
///
/// ```text
/// property read  --> value(forKey:) --> InMemoryCache --hit--> value
///                                           |
///                                         miss
///                                           v
///                                  pending write or Storage
/// property write --> set(_:forKey:) --> InMemoryCache --> Storage (sync, async or throttled)
/// ```
///
/// ## Usage
///
/// ```swift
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
/// let token = AppStorage.session?.token
/// AppStorage.session = nil
/// ```
///
/// ## Behind the scenes
///
/// 1. The wrapper stores only its key. The parent type is a generic parameter, so each access calls the static
///    methods of that type directly.
/// 2. The getter returns the cached value. On a miss it loads the pending write or the Storage.
/// 3. Assigning `nil` removes the value, the same as calling ``DataManageable/set(_:forKey:)`` with `nil`.
///
/// ## Thread safety
///
/// The wrapper holds no state of its own, so it is as thread-safe as the parent's ``DataManageable/value(forKey:)``
/// and ``DataManageable/set(_:forKey:)``. Reading and then writing the property are two separate operations, so the
/// pair is not atomic when several threads update the same key.
///
/// ## Performance
///
/// No benchmark measures the wrapper on its own. Its cost is the cost of the parent's read and write, listed in
/// ``DataManageable``.
///
/// - Complexity: O(1) on a cache hit. A cache miss also pays for the read from the Storage.
/// - Important: With asynchronous persistence, other processes see a removal only after the queued write runs.
/// - SeeAlso: ``StoredReadOnly``, ``DataManageable``, ``DataManageable/value(forKey:)``, ``DataManageable/set(_:forKey:)``
@propertyWrapper
public struct Stored<Parent : DataManageable, Value : Codable> {

	private let key: Parent.Key

	/// Creates a wrapper that reads and writes the value of a key in the storage of a ``DataManageable`` type.
	///
	/// - Parameters:
	///   - type: The `DataManageable` type whose storage the property uses. Only the type is used.
	///   - key: The key that identifies the value.
	public init(_ type: Parent.Type, key: Parent.Key) { self.key = key }

	/// The value stored under the key, or `nil` when no value is stored.
	///
	/// Reading returns the cached value when present. Assigning `nil` removes the stored value.
	///
	/// - Complexity: O(1) on a cache hit.
	public var wrappedValue: Value? {
		get { Parent.value(forKey: key) }
		set { Parent.set(newValue, forKey: key) }
	}
}

/// A property wrapper that reads a `Codable` value from a ``DataManageable`` type and never writes it.
///
/// Use `@StoredReadOnly` when a property only observes a value that another part of the app or another process
/// owns, such as a value written by a widget or a background task. The wrapper reads through
/// ``DataManageable/value(forKey:)``, so it returns the same cached value as a ``Stored`` property with the same key.
/// Use ``Stored`` when the property must also write.
///
/// ```text
/// property read --> value(forKey:) --> InMemoryCache --hit--> value
///                                           |
///                                         miss
///                                           v
///                                  pending write or Storage
/// ```
///
/// ## Usage
///
/// ```swift
/// struct WidgetSnapshot: Codable {
///     let title: String
/// }
///
/// enum WidgetStorage: DataManageable {
///     typealias Storage = FileManager
///
///     enum Key: String, CaseIterable {
///         case snapshot
///     }
///
///     @StoredReadOnly(WidgetStorage.self, key: .snapshot)
///     static var snapshot: WidgetSnapshot?
/// }
///
/// let title = WidgetStorage.snapshot?.title
/// ```
///
/// ## Behind the scenes
///
/// 1. The wrapper stores only its key and exposes no setter, so the compiler rejects writes.
/// 2. Each read calls ``DataManageable/value(forKey:)``. A cold read loads from the Storage and caches a non-`nil`
///    result, so later reads stay in memory.
///
/// ## Thread safety
///
/// The wrapper holds no state of its own. It inherits the thread safety of ``DataManageable/value(forKey:)``. When
/// several threads read a cold key at once, each may load from the Storage, but readers of the same `FileManager` file
/// share one decode while it runs.
///
/// ## Performance
///
/// No benchmark measures the wrapper on its own. Its cost is the cost of ``DataManageable/value(forKey:)``, listed in
/// ``DataManageable``.
///
/// - Complexity: O(1) on a cache hit. A cache miss also pays for the read from the Storage.
/// - Important: A cached value is not refreshed when another process writes the Storage. It stays cached until this
///   process sets or removes the key. Keys that are absent are not cached, so they are read from the Storage each time.
/// - SeeAlso: ``Stored``, ``DataManageable``, ``DataManageable/value(forKey:)``, ``DataManageable/flushPendingWrites()``
@propertyWrapper
public struct StoredReadOnly<Parent : DataManageable, Value : Codable> {

	private let key: Parent.Key

	/// Creates a wrapper that reads the value of a key in the storage of a ``DataManageable`` type.
	///
	/// - Parameters:
	///   - type: The `DataManageable` type whose storage the property reads from. Only the type is used.
	///   - key: The key that identifies the value.
	public init(_ type: Parent.Type, key: Parent.Key) { self.key = key }

	/// The value stored under the key, or `nil` when no value is stored.
	///
	/// - Complexity: O(1) on a cache hit.
	public var wrappedValue: Value? { Parent.value(forKey: key) }
}

// MARK: - Type - DataManageable

/// A typed, cached store that persists `Codable` values under the cases of an enum.
///
/// Conform an enum to `DataManageable` and choose a ``Storage``: `FileManager` for files in the App Group container,
/// `UserDefaults` for preferences, ``StateStorage`` for memory-only state, or ``Keychain`` for secrets.
/// Every value is kept in an in-memory cache, so a value you set is readable at once and every bound closure is
/// notified right away. The write to the Storage follows the key's policy: throttled, queued in the background, or
/// synchronous. Use it instead of a raw ``DataStorageable`` when you want typed keys, live bindings and one place to
/// define persistence rules. Writes to the same key replace each other, so reads always return the latest value.
///
/// ```text
/// set(_:forKey:)
///   |
///   +--> InMemoryCache ------------------------> notify bindings (send)
///   |
///   +--> throttled key --> timer --> StoragePersistence --> Storage
///   +--> async key -----> queue ---> StoragePersistence --> Storage
///   +--> sync key -------------------------------------------> Storage
///
/// value(forKey:) --> InMemoryCache --hit--> value
///                          |
///                        miss --> pending write or Storage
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
///         case theme
///     }
///
///     @Stored(AppStorage.self, key: .session)
///     static var session: Session?
///
///     static func signIn(token: String) {
///         set(Session(token: token), forKey: .session)
///     }
/// }
///
/// let observer = NSObject()
/// AppStorage.bind(key: .session, cancellable: observer) { (session: Session?) in
///     print(session?.token ?? "signed out")
/// }
///
/// AppStorage.signIn(token: "abc123")
/// AppStorage.flushPendingWrites()
/// ```
///
/// ## Behind the scenes
///
/// 1. Each key is namespaced as `<type name>.<raw value>`, with a `d-` prefix in debug builds, so keys of different
///    types never collide and debug and release builds keep separate data.
/// 2. ``set(_:forKey:)`` stores the value in ``InMemoryCache``, records the key in the key index of the Storage, and
///    schedules the write through ``StoragePersistence``: a per-key throttle timer, the background queue, or a direct write.
/// 3. ``set(_:forKey:)`` notifies the bound closures last.
/// 4. ``value(forKey:)`` returns the cached value. On a miss it reads the pending write first and then the Storage,
///    and caches the result when it is not `nil`.
/// 5. ``flushPendingWrites()`` cancels every throttle timer and writes all pending values.
///
/// ## Thread safety
///
/// The cache, the pending writes, the key index and the binding registry each sit behind a lock, so every method can
/// be called from any thread. Pending writes are queued in the order they are registered, and the last value wins.
/// Two threads that miss the cache for the same key can both read the Storage, and the cache keeps one result. With
/// `FileManager`, threads that read the same file content share one decode while it runs.
/// Bound closures for typed values run on the main queue. Stream bindings are yielded on the thread that calls
/// ``set(_:forKey:)``. ``flushPendingWrites()`` blocks the calling thread until the background queue drains, so avoid
/// calling it on the main thread while an animation or a scroll is running.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - `InMemoryCache.getOrSet` over 100 keys, mostly hits: 74 ns / 73 ns.
/// - `set` followed by a read on ``StateStorage`` (`testStateStorageSetAndRead`): 2.9 µs / 2.8 µs.
/// - `set` on `FileManager` (`testFileStorageWrites`): 3.2 µs / 3.4 µs. It returns after queuing, and the file is
///   written later on the background queue.
/// - Read of a present `FileManager` key after a cache flush (`testPresentKeyColdReads`): 16.7 µs / 38.5 µs.
/// - Read of an absent `FileManager` key (`testAbsentKeyReads`): 2.9 µs / 8.6 µs.
/// - Idle ``flushPendingWrites()`` (`testFlushPendingWritesWhenIdle`): 134 ns / 197 ns.
/// - Flush of 50 pending `FileManager` writes (`testFlushPendingWritesWith50TrackedFileKeys`): 11.5 ms / 16.4 ms.
///
/// A cache hit costs one lock and one dictionary lookup, with no I/O. A cache miss reaches the disk, the UserDefaults
/// plist or the Keychain. `UserDefaults` and ``Keychain`` keys default to synchronous writes, so their I/O runs on the
/// calling thread.
///
/// - Complexity: O(1) on average for ``value(forKey:)`` and ``set(_:forKey:)``, plus the cost of the Storage operation
///   when it runs on the calling thread. ``keys(prefix:)`` is O(*n*), where n is the number of keys tracked by the Storage.
/// - Important: Writes that are still pending (throttled or queued) are lost if the process crashes before they are
///   saved. Synchronous writes are complete when ``set(_:forKey:)`` returns. The automatic flush on app lifecycle
///   events differs by platform, see ``persistsAsynchronously(forKey:)``.
/// - Important: Renaming a conforming type changes the names of its stored keys, so its existing data becomes unreachable.
/// - SeeAlso: ``Stored``, ``StoredReadOnly``, ``DataBindable``, ``StoragePersistence``, ``InMemoryCache``, ``DataStorageable``
public protocol DataManageable : DataBindable {
	/// The backend that persists the values of this type, such as `FileManager`, `UserDefaults`, ``Keychain`` or ``StateStorage``.
	associatedtype Storage : DataStorageable

	/// Returns the throttle interval for a specific key. Implement this method to provide per-key throttle behavior.
	///
	/// When the interval is greater than 0, writes to the Storage for this key are delayed. The first write starts a timer
	/// for the interval. Writes that arrive before it fires replace the pending value, and when it fires the latest value
	/// is written once. Later writes do not restart the timer. Reads reflect the new value immediately, and all
	/// DataBindable notifications run as usual. The throttle only affects the I/O on the actual Storage.
	///
	/// - Parameter key: The key to check for a specific throttle interval.
	/// - Returns: The throttle interval in seconds for the given key. Default is `0` (no throttling).
	/// - Important: A throttled key always writes asynchronously, regardless of ``persistsAsynchronously(forKey:)``.
	///   Removals are not throttled: ``remove(keys:bindType:)`` cancels the pending write and applies the removal at once.
	static func throttleInterval(forKey key: Key) -> TimeInterval
	
	/// Returns whether writes for a specific key are saved to `Storage` on a background queue.
	///
	/// When `true`, `set` and `remove` update the in-memory cache and return without waiting for the I/O.
	/// Every read through this type returns the latest value right away, including pending writes, and all
	/// DataBindable notifications are delivered as usual. No subscription is needed to read your own writes.
	///
	/// Pending writes are saved in order, and only the latest pending value of each key reaches the storage.
	/// On iOS, tvOS and visionOS they are also saved when the app resigns active, enters the background or terminates.
	/// On macOS they are saved when the app resigns active or terminates. On watchOS, call ``flushPendingWrites()``
	/// when the app moves to the background.
	///
	/// Things to consider before keeping the default:
	/// - Readers outside this type, such as app extensions, widgets or direct `FileManager` access to the same files,
	///   can see the previous value until the pending write is saved. Call ``flushPendingWrites()`` before handing over.
	/// - Writes still pending when the process crashes are lost. Return `false` for keys that must survive a crash.
	///
	/// - Parameter key: The key being written or removed.
	/// - Returns: `true` by default for `FileManager` and custom storages. `false` for `StateStorage`, `Keychain` and `UserDefaults`.
	static func persistsAsynchronously(forKey key: Key) -> Bool

	/// Returns whether `set` skips the write and the notifications when the new value equals the value already cached.
	///
	/// When `true` and a value is cached, `set` returns early if the new value equals it, so no I/O runs and no bound
	/// closure is called. If nothing is cached, `set` writes, except when the new value is `nil` and the key is not stored.
	/// Only `Equatable` values can match, so other types always write. The default is `false`.
	///
	/// - Parameter key: The key being written.
	/// - Returns: `true` to skip unchanged writes and their notifications.
	static func notifiesOnlyOnChange(forKey key: Key) -> Bool
}

// MARK: - Extension - DataManageable

public extension DataManageable {
	
// MARK: - Exposed Methods
	
	/// The default throttle interval, applied when a conforming type does not implement `throttleInterval(forKey:)`.
	///
	/// - Parameter key: The key to check for a specific throttle interval.
	/// - Returns: `0`, meaning no throttling.
	static func throttleInterval(forKey key: Key) -> TimeInterval { 0 }
	
	/// The default asynchronous persistence, applied when a conforming type does not implement `persistsAsynchronously(forKey:)`.
	///
	/// - Parameter key: The key being written or removed.
	/// - Returns: `false` for `StateStorage`, `Keychain` and `UserDefaults`, which are already fast or shared across processes. `true` otherwise.
	static func persistsAsynchronously(forKey key: Key) -> Bool {
		let storage = Storage.shared
		return !(storage is StateStorage || storage is Keychain || storage is UserDefaults)
	}
	
	/// The default notification policy, which writes and notifies on every `set`.
	///
	/// - Parameter key: The key being written.
	/// - Returns: `false`, meaning every `set` writes and notifies.
	static func notifiesOnlyOnChange(forKey key: Key) -> Bool { false }
	
	/// Saves every pending asynchronous or throttled write before returning, for every `DataManageable` type and every storage.
	///
	/// Call it before another process reads the same storage, for example right before reloading a widget timeline.
	///
	/// - Complexity: O(*p*), where p is the number of keys with a pending write, plus the I/O of those writes.
	/// - Important: Blocks the calling thread until the writes finish.
	static func flushPendingWrites() {
		StoragePersistence.flushPendingWrites()
	}
	
	/// Returns the keys of this type that currently hold a value in its `Storage`, including dynamic keys
	/// that are not part of `allCases`. The order is not guaranteed.
	///
	/// Keys are rebuilt with `Key(rawValue:)`, so a stored key is returned only when `Key` accepts its raw value.
	/// For a `CaseIterable` enum, that means its declared cases only.
	///
	/// - Complexity: O(*n*), where n is the number of keys tracked by the underlying `Storage`.
	/// - Parameter prefix: Filters the keys whose raw value starts with the prefix. By default, all keys of this type are returned.
	/// - Returns: The matching keys.
	static func keys(prefix: String = "") -> [Key] {
		let base = "\(Self.prefix)."
		return Storage.shared.keys(prefix: base + prefix).compactMap { (String($0.dropFirst(base.count)) as? Key.RawValue).flatMap(Key.init(rawValue:)) }
	}
	
	/// Retrieves the value associated with a given key.
	///
	/// Returns the cached value when present. On a cache miss it returns the pending write of the key if one exists,
	/// and otherwise loads the value from the `Storage`. A non-`nil` result is cached. An absent value is not cached,
	/// so every read of a missing key reaches the `Storage`. A stored value that does not decode as `T` reads as `nil`.
	///
	/// - Parameter key: The key associated with the value.
	/// - Returns: The value if it exists, or `nil`.
	/// - Complexity: O(1) on a cache hit. On a miss, the cost of reading the `Storage`.
	static func value<T : Decodable>(forKey key: Key) -> T? {
		let namespace = namespace(key)
		return InMemoryCache.getOrLoad(key: namespace) { () -> T? in
			let pending = StoragePersistence.pendingValue(forKey: namespace)
			guard pending.found else { return Storage.shared.value(forKey: namespace) }
			return pending.value as? T
		}
	}
	
	/// Stores a value under a given key, replacing any previous value.
	///
	/// A value is cached first, so reads see it at once, and `nil` clears the cached value after the write. The write to
	/// the `Storage` follows the key's policy: throttled, queued in the background, or direct. Every bound closure of the key runs last, including for `nil`,
	/// which removes the value. With `notifiesOnlyOnChange(forKey:)` enabled, an unchanged value returns early.
	///
	/// - Parameters:
	///   - value: The new value to be stored and associated with the key, or `nil` to remove it.
	///   - key: The unique key that represents the value.
	/// - Complexity: O(*s*), where s is the number of closures bound to the key, plus the cost of the write when it runs on
	///   the calling thread.
	static func set<T : Encodable>(_ value: T?, forKey key: Key) {
		let namespace = namespace(key)
		
		if notifiesOnlyOnChange(forKey: key) {
			let previous = InMemoryCache.getRaw(key: namespace)
			if previous != nil || !Storage.shared.isTracked(key: namespace), isSameValue(value, previous) { return }
		}
		
		if value != nil { InMemoryCache.set(key: namespace, newValue: value) }
		Storage.shared.track(key: namespace, isStored: value != nil)
		let interval = throttleInterval(forKey: key)
		let write = { Storage.shared.set(value, forKey: namespace) }
		
		if interval > 0 {
			StoragePersistence.throttle(key: namespace, value: value, interval: interval, write: write)
		} else if persistsAsynchronously(forKey: key) {
			StoragePersistence.enqueue(key: namespace, value: value, write: write)
		} else {
			write()
		}
		if value == nil { InMemoryCache.flush(key: namespace) }
		send(forKey: key, value: value)
	}
	
	/// Removes the values associated with a set of keys.
	///
	/// Pending writes of those keys are cancelled, and the removal is applied through the key's persistence policy.
	/// Every bound closure runs with `nil`, but typed closures run only when `bindType` matches their value type, so
	/// pass the type that the closures bind to when they must be notified of the removal.
	///
	/// - Parameters:
	///   - keys: The keys to be deleted.
	///   - bindType: The value type shared by the bound closures that should receive the `nil` notification. By default its value is `Any.self`.
	/// - Complexity: O(*k*), where k is the number of keys, plus the cost of notifying their bindings.
	static func remove<T>(keys: [Key], bindType: T.Type? = Any.self) {
		keys.forEach {
			let namespace = namespace($0)
			StoragePersistence.cancel(key: namespace)
			if persistsAsynchronously(forKey: $0) {
				StoragePersistence.enqueue(key: namespace, value: nil) { Storage.shared.removeObject(forKey: namespace) }
			} else {
				Storage.shared.removeObject(forKey: namespace)
			}
			Storage.shared.track(key: namespace, isStored: false)
			InMemoryCache.flush(key: namespace)
			send(forKey: $0, value: nil as T?)
		}
	}
	
	/// Creates a response handler that persists the success value of a response under a key.
	///
	/// The returned closure stores the success value with ``set(_:forKey:)``, which triggers the bindings of the key.
	/// A failure stores nothing when `nonDestructive` is `true`, which keeps the old value. When it is `false`, the failure
	/// stores `nil`, which removes the value. The `completion` is then delivered on the main queue.
	///
	/// ```swift
	/// let handler: Response<Session> = AppStorage.map(.session)
	/// ```
	///
	/// - Parameters:
	///   - key: The key associated with the data.
	///   - nonDestructive: Indicates if the old value should be kept in case the new value is `nil`. By default is `true`, keeping old values.
	///   - completion: The response closure to be received.
	/// - Returns: A new response closure encapsulating the logic. It runs on the thread that delivers the response.
	/// - Complexity: O(1), plus the cost of ``set(_:forKey:)``.
	static func map<T : Codable>(_ key: Key, nonDestructive: Bool = true, to completion: Response<T>? = nil) -> Response<T> {
		return { result, response in
			let value = try? result.get()
			
			if !nonDestructive || value != nil {
				set(value, forKey: key)
			}
			
			asyncResponse(completion)(result, response)
		}
	}
	
	/// Runs an asynchronous operation and persists its result under the key. It's the async counterpart of ``map(_:nonDestructive:to:)``.
	///
	/// When the operation throws, the stored value is kept, unless `nonDestructive` is `false`, in which case it's cleared
	/// by storing `nil`. The bindings of the key are triggered on success.
	///
	/// ```swift
	/// let session = try await AppStorage.store(.session) {
	///     try await loadSession()
	/// }
	/// ```
	///
	/// - Parameters:
	///   - key: The key associated with the data.
	///   - nonDestructive: Indicates if the old value should be kept in case the operation fails. By default is `true`, keeping old values.
	///   - operation: The asynchronous operation producing the value.
	/// - Returns: The value produced by the operation.
	/// - Throws: The error thrown by the operation.
	/// - Complexity: O(1), plus the cost of the operation and of ``set(_:forKey:)``.
	@discardableResult
	static func store<T : Codable>(_ key: Key, nonDestructive: Bool = true, _ operation: () async throws -> T) async throws -> T {
		do {
			let value = try await operation()
			set(value, forKey: key)
			return value
		} catch {
			if !nonDestructive {
				set(nil as T?, forKey: key)
			}
			throw error
		}
	}
}

// MARK: - Extension - DataManageable & CaseIterable

public extension DataManageable where Key : CaseIterable & Hashable {
	
	/// Removes every case of `Key` and every stored key of this type, except the keys listed in `except`.
	///
	/// Each removal notifies the bound closures with `nil` and follows the persistence policy of ``remove(keys:bindType:)``.
	///
	/// - Parameter except: The keys to keep.
	/// - Complexity: O(*n*), where n is the number of cases of `Key` plus the number of stored keys of this type.
	static func removeAllKeys(except: [Key] = []) {
		guard let all = Key.allCases as? [Key] else { return }
		let filteredKeys = Set(all).union(keys()).subtracting(Set(except))
		remove(keys: Array(filteredKeys))
	}
}
