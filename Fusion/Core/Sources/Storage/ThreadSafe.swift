//
//  Created by Diney Bomfim on 7/14/23.
//

import Foundation
import os

// MARK: - Definitions -

// MARK: - Type -

/// A property wrapper that guards a value with an unfair lock, so it can be read and changed from any thread.
///
/// Use `ThreadSafe` for small shared state, such as a counter, a dictionary of cached values or a flag, when an actor or a
/// serial queue would add more cost or more hops than the state needs. Each access takes the lock for one operation, so
/// a single read or write is atomic. Use ``mutate(_:)`` when a read and a write must happen as one step. The property
/// wrapper form is `@ThreadSafe var count = 0`. Use the class directly when you need the ``mutate(_:)`` method, as in the
/// example below.
///
/// ```text
/// ThreadSafe<Value>  ──  OSAllocatedUnfairLock<Value>
///    |
///    +-- wrappedValue get / set   (lock, copy or store, unlock)
///    +-- mutate(_:)               (lock, transform in place, unlock)
/// ```
///
/// ## Usage
///
/// ```swift
/// import Fusion
///
/// final class DownloadCounter {
///
///     private let completed = ThreadSafe(wrappedValue: 0)
///
///     func recordCompletion() -> Int {
///         completed.mutate { count in
///             count += 1
///             return count
///         }
///     }
///
///     var total: Int { completed.wrappedValue }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. ``init(wrappedValue:)`` creates an `OSAllocatedUnfairLock` whose state is the initial value. The lock is created
///    unchecked, so the class can be marked `Sendable` without a compiler check.
/// 2. The getter takes the lock and returns a copy of the value. The setter takes the lock and replaces the value. A
///    collection copy is copy-on-write, so it shares storage until one side changes it. A reference type returns the same
///    object.
/// 3. ``mutate(_:)`` takes the lock and passes the stored value to the transform as `inout`, so the change happens in
///    place with no copy.
///
/// ## Thread safety
///
/// Every operation is atomic with respect to the others on the same instance. The lock does not guarantee the order in
/// which waiting threads get it. The transform in ``mutate(_:)`` runs while the lock is held, so keep it short and do not
/// call this instance from inside it. The lock is not reentrant, so that call deadlocks. Values that are reference types
/// are not made thread safe by this wrapper: only the reference itself is guarded.
///
/// ## Performance
///
/// Measured on Apple M4 Pro in Release, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (macOS / iOS):
/// - Read (`testThreadSafeRead`): 6 ns / 6 ns.
/// - Mutate (`testThreadSafeMutate`): 7 ns / 6 ns.
///
/// The cost is one uncontended lock acquire and release per call. Under contention, the cost rises with the number of
/// threads that wait for the same lock, so keep the critical section short.
///
/// - Complexity: O(1) per call, plus the cost of copying the value or running the transform.
/// - Important: The lock protects one value. Two `ThreadSafe` values that must change together need one lock around both,
///   such as a single `ThreadSafe` holding a struct.
/// - SeeAlso: ``InMemoryCache``, ``StateStorage``
@propertyWrapper
public final class ThreadSafe<Value> {
	
	private let storage: OSAllocatedUnfairLock<Value>

	/// Creates the wrapper with an initial value.
	///
	/// - Parameter wrappedValue: The value stored behind the lock.
	/// - Complexity: O(1).
	public init(wrappedValue: Value) {
		storage = OSAllocatedUnfairLock(uncheckedState: wrappedValue)
	}

	/// The stored value. Reading returns a copy made under the lock, and writing replaces the value under the lock.
	///
	/// - Complexity: O(1) plus the cost of copying the value.
	public var wrappedValue: Value {
		get { storage.withLockUnchecked { $0 } }
		set { storage.withLockUnchecked { $0 = newValue } }
	}

	/// Changes the stored value in place under the lock and returns the transform's result.
	///
	/// The transform receives the value as `inout`, so a collection is changed without a copy. It runs while the lock is
	/// held, so it must not call this instance again.
	///
	/// - Parameter transform: The closure that changes the value and returns a result.
	/// - Returns: The result returned by `transform`.
	/// - Complexity: O(1) plus the cost of `transform`.
	@discardableResult
	public func mutate<Result>(_ transform: (inout Value) -> Result) -> Result {
		storage.withLockUnchecked(transform)
	}
}

extension ThreadSafe : @unchecked Sendable {}
