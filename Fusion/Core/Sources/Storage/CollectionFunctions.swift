//
//  Created by Diney Bomfim on 8/2/23.
//

import Foundation

// MARK: - Extension - Collection

/// Helpers for any collection, such as counting and mapping the first match.
public extension Collection {
	
/// Returns `true` when the collection holds more than one element.
	///
	/// Use it to choose between singular and plural wording without comparing `count` at each call site.
	///
	/// - Returns: `true` if `count` is greater than 1, otherwise `false`.
	/// - Complexity: O(1) for collections that store their count, such as `Array`. O(n) for other collections, where n is the number of elements.
	var isMoreThanOne: Bool { count > 1 }

	/// Returns the first non-nil result by applying the provided closure to each element.
	///
	/// Use it to search and transform in one pass. Iteration stops at the first non-nil result, so the closure is not called for later elements. The result is `nil` when every call returns `nil`.
	///
	/// ```swift
	/// let numbers = [1, 2, 3, 4, 5]
	/// if let even = numbers.firstMap({ $0 % 2 == 0 ? "Even" : nil }) {
	///     print(even)
	/// }
	/// ```
	///
	/// - Parameter transform: A closure that maps an element to an optional value.
	/// - Returns: The first non-nil result obtained by applying the closure, or `nil` if no result is found.
	/// - Complexity: O(n), where n is the number of elements in the collection.
	func firstMap<T>(_ transform: (Element) -> T?) -> T? {
		for element in self {
			guard let mapped = transform(element) else { continue }
			return mapped
		}
		return nil
	}
}

// MARK: - Extension - Sequence

/// Order-preserving deduplication and summing for sequences of hashable elements.
public extension Sequence where Element : Hashable {
	
	/// Returns the unique elements of the sequence, in the order of their first appearance.
	///
	/// Use it to deduplicate a list while keeping its order. Pass `keepLast: true` to keep the last occurrence of each element instead. The result is then ordered by the positions of those last occurrences. The baseline `testUniqueOf1000` measures 103,665 ns per call on macOS for 1,000 elements.
	///
	/// - Parameter keepLast: Whether to keep the last occurrence of each element. The default value is `false`, which keeps the first occurrence.
	/// - Returns: A new array that contains each distinct element once.
	/// - Complexity: O(n) on average, where `n` is the length of the sequence, because each element is hashed once.
	func unique(keepLast: Bool = false) -> [Element] {
		guard !keepLast else { return reversed().unique(keepLast: false).reversed() }
		var seen = Set<Element>()
		return filter { seen.insert($0).inserted }
	}
	
	/// Returns the sum of the values produced by applying the given transform to each element of the sequence.
	///
	/// Use it to total a computed value, such as a price or a size, without building an intermediate array.
	///
	/// - Parameter transform: A closure that maps each element to a value conforming to `AdditiveArithmetic`.
	/// - Returns: The sum of all transformed values. Returns `.zero` if the sequence is empty.
	/// - Complexity: O(n), where `n` is the length of the sequence.
	func sum<T: AdditiveArithmetic>(_ transform: (Element) -> T) -> T {
		reduce(.zero) { $0 + transform($1) }
	}
	
	/// Returns the sum of the values at the given key path for each element of the sequence, ignoring `nil` values.
	///
	/// - Parameter keyPath: A key path from an element to an optional value conforming to `AdditiveArithmetic`.
	/// - Returns: The sum of all non-`nil` values at the specified key path. Returns `.zero` if all values are `nil` or the sequence is empty.
	/// - Complexity: O(n), where `n` is the length of the sequence.
	func sum<T: AdditiveArithmetic>(_ keyPath: KeyPath<Element, T?>) -> T {
		reduce(.zero) { $0 + ($1[keyPath: keyPath] ?? .zero) }
	}
}

// MARK: - Extension - Array

/// Safe indexing, text filtering, recursive search, and insertion helpers for `Array`.
public extension Array {
	
	/// Accesses the element at the specified position safely, returning `nil` if the index is out of bounds.
	///
	/// Use it when an index may be out of range, such as an index from user input, instead of checking `indices` at each call site. This subscript is read-only.
	///
	/// - Parameter index: The position of the element.
	/// - Returns: The element at `index`, or `nil` if `index` is not a valid position.
	/// - Complexity: O(1).
	@inlinable subscript(safe index: Int) -> Element?{ indices.contains(index) ? self[index] : nil }
	
	/// Returns the elements whose fields contain the given characters, in the same order, as a subsequence.
	///
	/// The fields are joined in the order given, with no separator, so a match can span two fields. Each character of `text` must appear in order, but not next to each other. Letter case and diacritics are ignored unless `isCaseSensitive` is `true`. Use `Array.matched(by:fields:isCaseSensitive:)` when you need an exact substring. The baseline `testFilteredByTextOf1000` measures 4,397,196 ns per call over 1,000 rows on macOS and 5,269,592 ns on iOS.
	///
	/// - Parameters:
	///   - text: The characters to search for, matched in order.
	///   - fields: The key paths of the strings to search. Their order sets the joined text.
	///   - isCaseSensitive: Whether letter case must match. The default is `false`.
	/// - Returns: The matching elements, in their original order.
	/// - Complexity: O(n · L · k) in the worst case, where n is the number of elements, L is the length of the joined fields of each element, and k is the length of `text`.
	func filtered(by text: String, fields: [KeyPath<Element, String>], isCaseSensitive: Bool = false) -> Self {
		filter { item in fields.reduce("", { $0 + item[keyPath: $1] }).containsCharacters(text, isCaseSensitive: isCaseSensitive) }
	}
	
	/// Returns the elements whose joined fields contain the given text as an exact substring.
	///
	/// The fields are joined in the order given, with no separator, so a match can span two fields. Letter case and diacritics are ignored unless `isCaseSensitive` is `true`. Use `Array.filtered(by:fields:isCaseSensitive:)` for a looser, subsequence match.
	///
	/// - Parameters:
	///   - text: The exact text to search for.
	///   - fields: The key paths of the strings to search. Their order sets the joined text.
	///   - isCaseSensitive: Whether letter case must match. The default is `false`.
	/// - Returns: The matching elements, in their original order.
	/// - Complexity: O(n · L · k) in the worst case, where n is the number of elements, L is the length of the joined fields of each element, and k is the length of `text`.
	func matched(by text: String, fields: [KeyPath<Element, String>], isCaseSensitive: Bool = false) -> Self {
		filter { item in fields.reduce("", { $0 + item[keyPath: $1] }).containsSequence(text, isCaseSensitive: isCaseSensitive) }
	}
	
	/// Recursively searches for the first element in the array or its subarrays that satisfies the given predicate.
	///
	/// The search is depth-first and follows the order of the elements. Each element is tested before its own subarray is searched, and the search stops at the first match. Use it for tree-shaped data such as menus or folders.
	///
	/// - Parameters:
	///   - keyPath: The key path used to access the optional subarray within each element.
	///   - predicate: The predicate used to test elements for a condition.
	/// - Returns: The first element that satisfies the predicate, or `nil` if no such element is found.
	/// - Throws: Any error thrown by `predicate`.
	/// - Complexity: O(N), where N is the number of elements visited. Each element is visited at most once, so N is at most the total number of elements in the tree.
	func firstRecursively(_ keyPath: KeyPath<Element, [Element]?>, where predicate: (Element) throws -> Bool) rethrows -> Element? {
		for element in self {
			guard try predicate(element) else {
				guard let subLevel = try element[keyPath: keyPath]?.firstRecursively(keyPath, where: predicate) else { continue }
				return subLevel
			}
			return element
		}
		return nil
	}
	
	/// Same as ``firstRecursively(_:where:)`` but for non-optional arrays.
	///
	/// Use it when every element has a subarray, even an empty one. The search order and the stop-at-first-match behavior are the same.
	///
	/// - Parameters:
	///   - keyPath: The key path used to access the subarray within each element.
	///   - predicate: The predicate used to test elements for a condition.
	/// - Returns: The first element that satisfies the predicate, or `nil` if no such element is found.
	/// - Throws: Any error thrown by `predicate`.
	/// - Complexity: O(N), where N is the number of elements visited. Each element is visited at most once, so N is at most the total number of elements in the tree.
	func firstRecursively(_ keyPath: KeyPath<Element, [Element]>, where predicate: (Element) throws -> Bool) rethrows -> Element? {
		for element in self {
			guard try predicate(element) else {
				guard let subLevel = try element[keyPath: keyPath].firstRecursively(keyPath, where: predicate) else { continue }
				return subLevel
			}
			return element
		}
		return nil
	}
	
	/// Inserts a new element into the array at the specified index, ensuring safe insertion even if the index is out of bounds.
	///
	/// If the specified index is greater than the array's count, the new element will be appended to the end of the array.
	/// If the specified index is less than zero, the new element will be inserted at the beginning of the array.
	///
	/// - Parameters:
	///   - newElement: The element to insert into the array.
	///   - index: The index at which to insert the new element.
	///
	/// - Complexity: O(*n*), where *n* is the length of the array.
	mutating func insertSafely(_ newElement: Element, at index: Int) {
		let insertionIndex = Swift.min(index, count)
		insert(newElement, at: Swift.max(0, insertionIndex))
	}
}

// MARK: - Extension - Array Hashable

/// Insertion helpers that skip values already in the array.
public extension Array where Element : Equatable {
	
	/// Appends the element only if an equal element is not already in the array.
	///
	/// Equality is checked with `==`, so the cost grows with the length of the array.
	///
	/// - Parameter element: A new item to be added.
	/// - Complexity: O(n), where n is the number of elements in the array.
	mutating func appendOnce(_ element: Element) {
		guard !contains(element) else { return }
		append(element)
	}
	
	/// Removes every equal element, then inserts the element once at the given position.
	///
	/// The index is applied after the removals, using ``insertSafely(_:at:)``, so it refers to the array as it is after the removals. Use it to move an element to a known position.
	///
	/// - Parameters:
	///   - element: The item to be inserted.
	///   - index: The index at which to insert the item, measured after the removals.
	/// - Complexity: O(n), where n is the number of elements in the array.
	mutating func insertOnce(_ element: Element, at index: Int) {
		removeAll { $0 == element }
		insertSafely(element, at: index)
	}
}

// MARK: - Extension - Dictionary

/// Key mapping, membership, and merging helpers for `Dictionary`.
public extension Dictionary {
	
	/// Maps the current dictionary into a new dictionary with new keys while keeping the same values.
	///
	/// Use it to rename keys, for example to convert server keys into local names. If two keys map to the same new key, one of their values is kept, and which one is unspecified.
	///
	/// - Parameter transform: A throwing closure that converts each key into its new key.
	/// - Returns: The new dictionary. Any error thrown by `transform` is rethrown.
	/// - Complexity: O(n), where `n` is the length of the sequence.
	func mapKeys<T>(_ transform: (Key) throws -> T) rethrows -> [T : Value] {
		var result = [T : Value]()
		try forEach { key, value in result[try transform(key)] = value }
		return result
	}
	
	/// Checks if a given dictionary is fully contained inside the current one.
	///
	/// Every key of `other` must exist in the receiver, and its value must equal the receiver's value after casting that value to `T`. A value whose type does not match `T` counts as not equal. Extra keys in the receiver are ignored.
	///
	/// - Parameter other: The other dictionary. Its values must be `Equatable`.
	/// - Returns: `true` if the given dictionary is fully contained, otherwise `false`.
	/// - Complexity: O(n), where `n` is the sum of elements in both dictionaries.
	func contains<T: Equatable>(_ other: [Key : T]) -> Bool {
		let keysSet = Set(keys)
		let newKeysSet = Set(other.keys)
		guard newKeysSet.isSubset(of: keysSet), !other.contains(where: { self[$0] as? T != $1 }) else { return false }
		return true
	}
	
	/// Merge two dictionaries together, where the right one can override elements in the original (left).
	///
	/// - Parameters:
	///   - lhs: Original dictionary (left), its keys can be overriden.
	///   - rhs: New dictionary (right), its keys will remain in the result.
	/// - Returns: The resulting new dictionary. Values from `rhs` win for shared keys.
	/// - Complexity: O(n + m), where n and m are the number of entries in `lhs` and `rhs`.
	@inlinable static func + (lhs: Self, rhs: Self) -> Self { lhs.merging(rhs) { _, new in new} }
}

// MARK: - Extension - Optional Collection

/// Emptiness checks for optional collections.
public extension Optional where Wrapped: Collection {
	
	/// Returns `true` if the value is `nil` or an empty collection, and `false` for a non-empty collection.
	///
	/// Use it to guard optional lists and strings in one check, without unwrapping them first.
	///
	/// - Returns: `true` when the optional is `nil` or its collection has no elements, otherwise `false`.
	/// - Complexity: O(1).
	var isNilOrEmpty: Bool { self?.isEmpty ?? true }
}
