//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

// MARK: - Type -

/// A process-wide, in-memory key-value cache that sits in front of slower storage.
///
/// `InMemoryCache` keeps decoded values in a dictionary, so a repeated read does not reach the disk, the UserDefaults
/// plist or the Keychain. Choose it for values that are read often and are expensive to build, such as a formatter or a
/// decoded model. Use ``DataManageable`` when the value must survive a relaunch. The public members never load a value by
/// themselves: the caller supplies each value on a miss. Every member is static, and the cache is cleared when the process exits.
///
/// ```text
/// caller
///   |
///   v
/// get(key:reference:) --- hit ---> cached value
///   |
///   miss
///   v
/// newValue()        (autoclosure, runs on the caller)
///   |
///   v
/// set(key:reference:newValue:) --> data[key], references[key]
/// ```
///
/// ## Usage
///
/// ```swift
/// import Foundation
/// import Fusion
///
/// func makePriceFormatter(locale: Locale) -> NumberFormatter {
///     let formatter = NumberFormatter()
///     formatter.numberStyle = .currency
///     formatter.locale = locale
///     return formatter
/// }
///
/// let locale = Locale(identifier: "en_US")
/// let priceFormatter: NumberFormatter? = InMemoryCache.getOrSet(
///     key: "formatter.price",
///     reference: locale.identifier,
///     newValue: makePriceFormatter(locale: locale)
/// )
/// ```
///
/// ## Behind the scenes
///
/// 1. The whole cache is one `ThreadSafe` value that holds two dictionaries: `data` maps each key to a value of type
///    `Any`, and `references` maps each key to an optional reference string.
/// 2. ``get(key:reference:)`` copies the store under the lock, then compares the stored reference with the requested one
///    and casts the value to `T`. A reference mismatch counts as a miss.
/// 3. ``set(key:reference:newValue:)`` evaluates `newValue` first, then writes both dictionaries under one lock. A `nil`
///    value removes the entry, and a `nil` reference clears the stored reference.
/// 4. ``mutate(key:default:_:)`` removes the value from the dictionary, runs the transform on that local copy, and stores
///    it back. Because the dictionary no longer holds the value, a collection is changed in place without a copy.
/// 5. ``getOrSet(key:reference:newValue:)`` calls ``get(key:reference:)`` and, on a miss, ``set(key:reference:newValue:)``.
///    The two steps take the lock separately.
/// 6. ``flush(key:)`` and ``flushAll()`` remove entries, so the next read misses.
/// 7. Each flush raises the `removals` counter. A storage load compares it before caching, so a load that was already
///    running during a flush does not cache its outdated result.
///
/// ## Thread safety
///
/// Every member takes the same `ThreadSafe` lock, so each call is atomic. The lock is shared by all keys, so calls for
/// different keys still contend. ``getOrSet(key:reference:newValue:)`` is not atomic as a whole: two threads that miss at
/// the same time can both evaluate `newValue`, and the last store wins. Use ``mutate(key:default:_:)`` for an atomic
/// read-modify-write.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - ``getOrSet(key:reference:newValue:)`` over 100 keys, mostly hits (`testInMemoryCacheGetOrSet`): 74 ns / 73 ns.
///
/// A hit costs one lock, one copy of the store, two dictionary lookups and one cast. The lock alone costs 6–7 ns (see
/// ``ThreadSafe``). The cost of a miss is whatever `newValue` costs to build.
///
/// - Complexity: O(1) on average for each member, where n is the number of cached keys, except ``flushAll()``, which is
///   O(n).
/// - Important: Do not call another `InMemoryCache` member from inside a ``mutate(key:default:_:)`` transform. The
///   transform runs while the lock is held, and the lock is not reentrant, so the call deadlocks.
/// - Important: Keys are not namespaced, so two callers that use the same key share one value.
/// - SeeAlso: ``DataManageable``, ``ThreadSafe``
public struct InMemoryCache {

// MARK: - Properties

	private struct Store {
		var data: [String : Any] = [:]
		var references: [String : String] = [:]
		var removals = 0
	}

	@ThreadSafe
	private static var store = Store()

// MARK: - Constructors

// MARK: - Protected Methods

// MARK: - Exposed Methods
	
	/// Returns the cached value for a key, if one is stored under the same reference.
	///
	/// The read does not change the cache. A reference that differs from the stored one is treated as absent.
	///
	/// - Parameters:
	///   - key: The key of the cached value.
	///   - reference: An optional reference that the value was stored with. If it differs, the value is treated as absent.
	/// - Returns: The cached value cast to `T`, or `nil` when the key is absent, the reference differs, or the stored value is not of type `T`.
	/// - Complexity: O(1) on average, where n is the number of cached keys.
	public static func get<T>(key: String, reference: String? = nil) -> T? {
		let snapshot = store
		guard let cache = snapshot.data[key], snapshot.references[key] == reference else { return nil }
		return cache as? T
	}

	/// Stores a value for a key and returns it.
	///
	/// `newValue` is evaluated on every call, before the lock is taken, even when the key already holds a value. Use
	/// ``getOrSet(key:reference:newValue:)`` to skip building the value on a hit. Passing `nil` removes the key.
	///
	/// - Parameters:
	///   - key: The key under which the value is stored.
	///   - reference: An optional reference that the value is bound to. It replaces the previous reference, and `nil` clears it.
	///   - newValue: An autoclosure that produces the value to store.
	/// - Returns: The value that was stored, or `nil` when `newValue` is `nil`.
	/// - Complexity: O(1) on average, plus the cost of `newValue`.
	@discardableResult
	public static func set<T>(key: String, reference: String? = nil, newValue: @autoclosure () -> T?) -> T? {
		let value = newValue()
		_store.mutate {
			$0.data[key] = value
			$0.references[key] = reference
		}
		return value
	}

	/// Atomically mutates the cached value in place for a key and returns the transform's result.
	///
	/// The transform runs while the lock is held. While it runs, the cache doesn't hold its own reference to the value, so
	/// value types like collections are mutated without a copy. If no cached value of type `T` exists, `defaultValue`
	/// supplies the starting value. That default is usually evaluated before the lock is taken.
	///
	/// ```swift
	/// InMemoryCache.mutate(key: "recent.searches", default: [String]()) { searches in
	///     searches.insert("swift", at: 0)
	/// }
	/// ```
	///
	/// - Parameters:
	///   - key: The key of the cached value.
	///   - defaultValue: An autoclosure that produces the starting value when no cached value of type `T` exists.
	///   - transform: The closure that mutates the value in place and returns a result.
	/// - Returns: The result returned by the transform.
	/// - Complexity: O(1) on average, plus the cost of the transform.
	@discardableResult
	public static func mutate<T, Result>(key: String, default defaultValue: @autoclosure () -> T, _ transform: (inout T) -> Result) -> Result {
		let fallback: T? = store.data[key] is T ? nil : defaultValue()
		return _store.mutate { store in
			var value = store.data.removeValue(forKey: key) as? T ?? fallback ?? defaultValue()
			defer { store.data[key] = value }
			return transform(&value)
		}
	}

	/// Returns the cached value for a key, or stores `newValue` and returns it on a miss.
	///
	/// `newValue` is evaluated only on a miss. The lookup and the store take the lock separately, so two threads that miss
	/// at the same time can both evaluate `newValue`, and the last store wins.
	///
	/// - Parameters:
	///   - key: The key of the cached value.
	///   - reference: An optional reference that the value is bound to. A stored value with a different reference is a miss.
	///   - newValue: An autoclosure that produces the value to store on a miss.
	/// - Returns: The cached value on a hit, or the stored value on a miss.
	/// - Complexity: O(1) on average on a hit, plus the cost of `newValue` on a miss.
	@discardableResult
	public static func getOrSet<T>(key: String, reference: String? = nil, newValue: @autoclosure () -> T?) -> T? {
		guard let cache: T = get(key: key, reference: reference) else { return set(key: key, reference: reference, newValue: newValue()) }
		return cache
	}

	static func getRaw(key: String) -> Any? {
		_store.mutate { $0.references[key] == nil ? $0.data[key] : nil }
	}
	
	static func getOrLoad<T>(key: String, load: () -> T?) -> T? {
		if let value = getRaw(key: key) as? T { return value }
		return loadMissing(key: key, load: load)
	}
	
	@inline(never)
	private static func loadMissing<T>(key: String, load: () -> T?) -> T? {
		let removals = _store.mutate { $0.removals }
		guard let loaded = load() else { return nil }
		return _store.mutate {
			guard $0.removals == removals else { return $0.data[key] as? T ?? loaded }
			let current = $0.data.updateValue(loaded, forKey: key) as? T
			guard $0.references.removeValue(forKey: key) == nil, let current else { return loaded }
			$0.data[key] = current
			return current
		}
	}
	
	/// Removes the cached value and its reference for a key, so the next read misses.
	///
	/// - Parameter key: The key to remove.
	/// - Complexity: O(1) on average.
	public static func flush(key: String) {
		_store.mutate {
			$0.data[key] = nil
			$0.references[key] = nil
			$0.removals &+= 1
		}
	}

	/// Removes every cached value and reference.
	///
	/// - Complexity: O(n), where n is the number of cached keys.
	public static func flushAll() {
		_store.mutate {
			$0.data.removeAll()
			$0.references.removeAll()
			$0.removals &+= 1
		}
	}
}
