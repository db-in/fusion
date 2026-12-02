//
//  Created by Diney Bomfim on 5/7/23.
//

import Foundation

// MARK: - Definitions -

private let keysQueue = DispatchQueue(label: "Fusion.DataStorageable.keys", qos: .utility)

enum DataStorageableKeyTracking {
	
	static func flush() {
		keysQueue.sync { }
	}
}

/// A raw key-value backend that stores `Codable` values under string keys.
///
/// Conform a type to `DataStorageable` to let ``DataManageable`` persist its values there. Fusion provides four
/// backends: `FileManager` writes one file per key in the App Group container, `UserDefaults` writes to the App
/// Group suite, ``Keychain`` stores secrets, and ``StateStorage`` keeps values in memory only. Use the protocol directly
/// only when the backend is chosen at runtime. Prefer ``DataManageable`` for typed keys, the cache and bindings.
///
/// ```text
/// DataManageable --> DataStorageable  (value / set / removeObject)
///                       |-- FileManager   one file per key, App Group container
///                       |-- UserDefaults  App Group suite
///                       |-- Keychain      secrets, available after first unlock
///                       |-- StateStorage  process memory only
/// ```
///
/// ## Usage
///
/// ```swift
/// let storage: DataStorageable = FileManager.shared
/// storage.set("dark", forKey: "theme")
/// let theme: String? = storage.value(forKey: "theme")
/// storage.removeObject(forKey: "theme")
/// ```
///
/// ## Behind the scenes
///
/// 1. Each storage keeps an index of the keys it holds. The index is saved in the storage itself, under a side key named
///    after the storage type, so it is available on a cold launch.
/// 2. A change updates the index in memory at once. The index save is queued on a background serial queue, and changes
///    made while that save is queued are included in it.
/// 3. Encoding depends on the backend. `FileManager` and ``Keychain`` write JSON, and `FileManager` base64-encodes it.
///    `UserDefaults` stores the value as given. ``StateStorage`` stores the Swift value without encoding.
///
/// ## Thread safety
///
/// The protocol does not define locking. Each backend is safe to call from any thread: `UserDefaults` and
/// `FileManager` use system APIs, ``StateStorage`` takes a lock per call, and ``Keychain`` calls the Security framework.
/// The key index is updated under a lock and saved on its own serial queue. Two calls that write the same key from
/// different threads race at the backend, so route writes through ``DataManageable`` when their order matters.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - ``Keychain`` subscript write followed by a read (`testKeychainWriteAndRead`): 10.2 ms / 2.3 ms.
/// - ``StateStorage`` set and read through ``DataManageable`` (`testStateStorageSetAndRead`): 2.9 µs / 2.8 µs.
///
/// A ``StateStorage`` call takes one lock, which costs 6–7 ns (see ``ThreadSafe``), so most of the set and read time is
/// spent in the ``DataManageable`` layer above it. Each ``Keychain`` call is a Security framework request on the calling thread.
///
/// - Complexity: Depends on the backend. The measured costs are listed above.
/// - Important: On `FileManager` and ``Keychain``, storing `nil` removes the key. A value that does not decode as the
///   requested type reads as `nil`.
/// - SeeAlso: ``DataManageable``, `FileManager`, `UserDefaults`, ``Keychain``, ``StateStorage``
public protocol DataStorageable {
	
	/// The shared instance of this backend, which ``DataManageable`` uses to read and write values.
	static var shared: DataStorageable { get }

	/// Returns the value stored under a key, decoded as `T`.
	///
	/// - Parameter key: The key of the value.
	/// - Returns: The decoded value, or `nil` when no value is stored or it does not decode as `T`.
	func value<T : Decodable>(forKey key: String) -> T?

	/// Stores a value under a key. On `FileManager` and ``Keychain``, passing `nil` removes the key.
	///
	/// - Parameters:
	///   - value: The value to store, or `nil`.
	///   - key: The key under which the value is stored.
	func set<T : Encodable>(_ value: T?, forKey key: String)

	/// Removes the value stored under a key.
	///
	/// - Parameter forKey: The key whose value is removed.
	func removeObject(forKey: String)
}

// MARK: - Extension - DataStorageable Key Tracking

extension DataStorageable {
	
	private var keysName: String { "\(type(of: self)).keys" }
	
	private func withKeys<Result>(_ transform: (inout [String : Bool]) -> Result) -> Result {
		InMemoryCache.mutate(key: keysName, default: value(forKey: keysName) ?? [:], transform)
	}
	
	/// Tracks whether a key holds a value in this storage. The tracking is updated immediately in memory and saved
	/// in the background to this same storage under a side key, which is the source of truth for cold launches.
	/// Changes that happen while a save is still queued are coalesced into that save.
	///
	/// - Complexity: O(1) in the calling thread.
	/// - Parameters:
	///   - key: The full storage key being written or removed.
	///   - isStored: `true` when the key holds a value, `false` when it was removed.
	func track(key: String, isStored: Bool) {
		let pendingName = keysName + ".pending"
		guard
			withKeys({ isStored ? $0.updateValue(true, forKey: key) == nil : $0.removeValue(forKey: key) != nil }),
			InMemoryCache.mutate(key: pendingName, default: false, { (isPending: inout Bool) in defer { isPending = true }; return !isPending })
		else { return }
		keysQueue.async {
			InMemoryCache.set(key: pendingName, newValue: false)
			set(withKeys { $0 }, forKey: keysName)
		}
	}
	
	/// Returns the tracked keys of this storage. The order is not guaranteed.
	///
	/// - Complexity: O(*n*), where n is the number of keys tracked by this storage.
	/// - Parameter prefix: Filters the keys that start with the prefix. By default, all tracked keys are returned.
	/// - Returns: The matching keys.
	func keys(prefix: String = "") -> [String] {
		withKeys { $0.keys.filter { $0.hasPrefix(prefix) } }
	}
	
	func isTracked(key: String) -> Bool {
		withKeys { $0[key] == true }
	}
}

// MARK: - Extension - UserDefaults DataStorageable

extension UserDefaults : DataStorageable {
	
	/// The App Group suite named by `Bundle.appGroup`, or `UserDefaults.standard` when that suite can't be opened.
	///
	/// The instance is created on first access, so set `Bundle.appGroup` before reading it.
	public static let appGroup: UserDefaults = UserDefaults(suiteName: Bundle.appGroup) ?? UserDefaults.standard

	/// The shared instance for ``DataManageable`` types whose `Storage` is `UserDefaults`. It is `appGroup`.
	public static var shared: DataStorageable { appGroup }

	/// Returns the preference stored under a key, cast to `T`.
	///
	/// - Parameter key: The key of the preference.
	/// - Returns: The value, or `nil` when it is absent or not of type `T`.
	public func value<T : Decodable>(forKey key: String) -> T? { value(forKey: key) as? T }

	/// Stores a value under a key in the suite.
	///
	/// The value is handed to `UserDefaults` as given, so use property-list types such as `String`, `Int`, `Bool`,
	/// `Date`, `Data`, arrays and dictionaries.
	///
	/// - Parameters:
	///   - value: The value to store, or `nil`.
	///   - key: The key under which the value is stored.
	public func set<T : Encodable>(_ value: T?, forKey key: String) { set(value as Any, forKey: key) }

	/// Removes every key in the suite, including keys that Fusion did not write.
	///
	/// The key index used by ``DataManageable/keys(prefix:)`` is not updated by this call, and no bound closure is notified.
	/// - Important: Other code that uses the same App Group suite loses its values too.
	public func removeAllKeys() { dictionaryRepresentation().keys.forEach(removeObject(forKey:)) }
}

// MARK: - Extension - FileManager DataStorageable

extension FileManager : DataStorageable {
	
	/// The shared instance for ``DataManageable`` types whose `Storage` is `FileManager`. It is `FileManager.default`.
	public static let shared: DataStorageable = FileManager.default
	
	/// Reads and decodes the file stored for a key in the App Group container.
	///
	/// The file name is derived from the key. Returns `nil` when the file is missing or cannot be decoded as `T`, and a
	/// decoding error is logged through `Logger.global`.
	///
	/// - Parameter key: The key of the value.
	/// - Returns: The decoded value, or `nil`.
	public func value<T : Decodable>(forKey key: String) -> T? { return T.loadFile(key: key) }

	/// Writes the encoded value to the file for a key, atomically and without file protection.
	///
	/// Passing `nil` deletes the file.
	///
	/// - Parameters:
	///   - value: The value to store, or `nil`.
	///   - key: The key under which the value is stored.
	public func set<T : Encodable>(_ value: T?, forKey key: String) {
		guard let newValue = value else {
			removeObject(forKey: key)
			return
		}
		newValue.writeFile(key: key)
	}
	/// Deletes the file stored for a key. A missing file is ignored.
	///
	/// - Parameter forKey: The key whose file is deleted.
	public func removeObject(forKey: String) { String.removeFile(key: forKey) }
}

// MARK: - Type - StateStorage

/// A process-wide, in-memory key-value store that keeps values only while the app runs.
///
/// Use `StateStorage` for transient state that must be shared across ``DataManageable`` types but must not survive a
/// relaunch, such as a wizard's progress or a flag for the current session. Values are kept as Swift values, so they are
/// never encoded and no file or Keychain item is touched. Choose `FileManager` or `UserDefaults` when the value must
/// survive a relaunch.
///
/// ```text
/// set(value, forKey:) --> ThreadSafe<[String : Any]> dictionary (RAM)
/// value(forKey:)      <-- cast to T  (no decoding)
/// ```
///
/// ## Usage
///
/// ```swift
/// import Fusion
///
/// enum SessionState: DataManageable {
///     typealias Storage = StateStorage
///
///     enum Key: String, CaseIterable {
///         case onboardingStep
///     }
///
///     @Stored(SessionState.self, key: .onboardingStep)
///     static var onboardingStep: Int?
/// }
///
/// SessionState.onboardingStep = 2
/// ```
///
/// ## Behind the scenes
///
/// 1. All values live in one private dictionary of type `[String : Any]`, held by a `ThreadSafe` property wrapper.
/// 2. ``value(forKey:)`` looks up the key and casts the result to `T`. Nothing is decoded.
/// 3. ``set(_:forKey:)`` stores the value as is, and ``removeObject(forKey:)`` sets the key to `nil`.
/// 4. Every instance reads and writes the same dictionary, so ``shared`` is the instance that ``DataManageable`` uses.
///
/// ## Thread safety
///
/// Each call takes the `ThreadSafe` lock once, so every read and write is atomic. Calls from any thread are safe.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - Set and read through ``DataManageable`` (`testStateStorageSetAndRead`, 50 keys): 2.9 µs / 2.8 µs per pair.
///
/// The store does no I/O and no encoding, so the dominant cost is the ``ThreadSafe`` lock, which takes 6–7 ns per call.
///
/// - Complexity: O(1) on average for ``set(_:forKey:)``, ``value(forKey:)`` and ``removeObject(forKey:)``, independent of
///   the number of stored keys.
/// - Important: Values are lost when the process exits. The store is not encrypted and is not shared with other processes
///   or app extensions.
/// - SeeAlso: ``DataManageable``, ``DataStorageable``, `FileManager`, `UserDefaults`, ``Keychain``
public struct StateStorage : DataStorageable {
	
	@ThreadSafe
	private static var objects: [String : Any] = [:]
	/// The shared in-memory store. Every instance reads and writes the same process-wide dictionary.
	public static let shared: DataStorageable = StateStorage()
	
	/// Returns the value stored under a key, cast to `T`.
	///
	/// Nothing is decoded. The read succeeds only when the stored value has type `T`.
	///
	/// - Parameter key: The key of the value.
	/// - Returns: The value, or `nil` when the key is absent or the stored value is not of type `T`.
	/// - Complexity: O(1) on average.
	public func value<T : Decodable>(forKey key: String) -> T? { StateStorage.objects[key] as? T }

	/// Stores a value under a key without encoding it.
	///
	/// Passing `nil` removes the key.
	///
	/// - Parameters:
	///   - value: The value to store, or `nil`.
	///   - key: The key under which the value is stored.
	/// - Complexity: O(1) on average, plus one lock.
	public func set<T : Encodable>(_ value: T?, forKey key: String) {
		StateStorage._objects.mutate { $0[key] = value }
	}

	/// Removes the value stored under a key.
	///
	/// - Parameter forKey: The key whose value is removed.
	/// - Complexity: O(1) on average, plus one lock.
	public func removeObject(forKey: String) {
		StateStorage._objects.mutate { $0[forKey] = nil }
	}
}

// MARK: - Extension - KeychainStorage

/// Makes ``Keychain`` a ``DataStorageable`` backend, so ``DataManageable`` types can keep secrets in the Keychain.
///
/// Values are JSON encoded and stored with `kSecAttrAccessibleAfterFirstUnlock`, and they are not synchronized through
/// iCloud Keychain. Each item is scoped to the bundle identifier of the process that writes it.
///
/// Measured on Apple M4 Pro in Release, a write followed by a read (`testKeychainWriteAndRead`) takes 10.2 ms on macOS
/// and 2.3 ms on iOS per pair.
extension Keychain : DataStorageable {

	/// The shared Keychain instance, scoped to the bundle identifier of the process.
	public static let shared: DataStorageable = Keychain()

	/// Reads the secret stored under a key and decodes it as `T`.
	///
	/// An absent key is decoded from empty data, which logs a decoding error through `Logger.global` and returns `nil`.
	///
	/// - Parameter key: The key of the secret.
	/// - Returns: The decoded value, or `nil` when the key is absent or the data does not decode as `T`.
	public func value<T : Decodable>(forKey key: String) -> T? { T.load(data: self[key] ?? Data()) }

	/// Encodes a value and stores it under a key, replacing any previous secret.
	///
	/// Passing `nil`, or a value that cannot be encoded, removes the key.
	///
	/// - Parameters:
	///   - value: The value to store, or `nil`.
	///   - key: The key under which the secret is stored.
	public func set<T : Encodable>(_ value: T?, forKey key: String) { self[key] = value?.data }

	/// Removes the secret stored under a key.
	///
	/// - Parameter forKey: The key whose secret is removed.
	public func removeObject(forKey: String) { self[forKey] = nil }
}
