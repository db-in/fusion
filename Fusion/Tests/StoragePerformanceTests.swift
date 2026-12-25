//
//  Created by Diney Bomfim on 8/7/26.
//

import XCTest
import os
@testable import Fusion

// MARK: - Definitions -

@propertyWrapper
final class LockedAtomic<Value> {
	private let lock = NSLock()
	private var value: Value

	init(wrappedValue: Value) {
		self.value = wrappedValue
	}

	var wrappedValue: Value {
		get {
			lock.lock()
			defer { lock.unlock() }
			return value
		}
		set {
			lock.lock()
			defer { lock.unlock() }
			value = newValue
		}
	}

	func mutate(_ transform: (inout Value) -> Void) {
		lock.lock()
		defer { lock.unlock() }
		transform(&value)
	}
}

@propertyWrapper
final class RecursiveLockedAtomic<Value> {
	private let lock = NSRecursiveLock()
	private var value: Value

	init(wrappedValue: Value) {
		self.value = wrappedValue
	}

	var wrappedValue: Value {
		get {
			lock.lock()
			defer { lock.unlock() }
			return value
		}
		set {
			lock.lock()
			defer { lock.unlock() }
			value = newValue
		}
	}

	func mutate(_ transform: (inout Value) -> Void) {
		lock.lock()
		defer { lock.unlock() }
		transform(&value)
	}
}

@propertyWrapper
final class GCDAtomic<Value> {
	private let queue = DispatchQueue(
		label: "com.fusion.gcd-atomic",
		attributes: .concurrent
	)
	private var value: Value

	init(wrappedValue: Value) {
		self.value = wrappedValue
	}

	var wrappedValue: Value {
		get {
			queue.sync { value }
		}
		set {
			queue.async(flags: .barrier) { self.value = newValue }
		}
	}

	func mutate(_ transform: @escaping (inout Value) -> Void) {
		queue.sync(flags: .barrier) {
			transform(&self.value)
		}
	}
}

@available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *)
@propertyWrapper
struct UnfairLockAtomic<Value>: @unchecked Sendable {
	private let storage: OSAllocatedUnfairLock<Value>

	init(wrappedValue: Value) {
		self.storage = OSAllocatedUnfairLock(uncheckedState: wrappedValue)
	}

	var wrappedValue: Value {
		get { storage.withLockUnchecked { $0 } }
		nonmutating set { storage.withLockUnchecked { $0 = newValue } }
	}

	func mutate<Result>(_ transform: (inout Value) -> Result) -> Result {
		storage.withLockUnchecked(transform)
	}
}

actor AtomicStorage<Value> {
	private var value: Value

	init(_ value: Value) {
		self.value = value
	}

	var current: Value {
		value
	}

	func set(_ newValue: Value) {
		value = newValue
	}

	func mutate<Result>(_ transform: (inout Value) -> Result) -> Result {
		transform(&value)
	}
}

@propertyWrapper
struct ActorAtomic<Value>: Sendable where Value: Sendable {
	private let storage: AtomicStorage<Value>

	init(_ value: Value) {
		self.storage = AtomicStorage(value)
	}

	var wrappedValue: AtomicStorage<Value> {
		storage
	}

	var projectedValue: AtomicStorage<Value> {
		storage
	}
}

struct TestStorage: DataManageable {

	typealias Storage = StateStorage

	enum Key: String, CaseIterable {
		case counterKey
		case bindKey
	}

	@Stored(TestStorage.self, key: .counterKey)
	static var counter: Int?
}

struct IndexedKey : Hashable, RawRepresentable, CaseIterable {
	var rawValue: String
	static var allCases: [IndexedKey] { [] }
}

struct IndexedStateStorage : DataManageable {
	typealias Storage = StateStorage
	typealias Key = IndexedKey
}

struct IndexedFileStorage : DataManageable {
	typealias Storage = FileManager
	typealias Key = IndexedKey
}

private final class BenchmarkOwner {
	var signals = 0
}

// MARK: - Type -

class StoragePerformanceTests: PerformanceTestCase {

// MARK: - Properties

	private let taskCount = 8
	private let opsPerTask = 50_000

// MARK: - Protected Methods

	private func elapsedSeconds(since start: DispatchTime) -> Double {
		Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000
	}

	private func report(_ name: String, _ seconds: Double, count: Int) {
		let paddedName = name.padding(toLength: 28, withPad: " ", startingAt: 0)
		print(paddedName + String(format: "%8.4f s", seconds) + "  (final count: \(count))")
	}

	private func benchmarkThreads(_ name: String, increment: () -> Void, finalCount: () -> Int) -> Int {
		let start = DispatchTime.now()
		DispatchQueue.concurrentPerform(iterations: taskCount) { _ in
			for _ in 0..<opsPerTask {
				increment()
			}
		}
		let count = finalCount()
		report(name, elapsedSeconds(since: start), count: count)
		return count
	}

	private func nanoseconds(_ seconds: Double, over operations: Int) -> Double {
		seconds / Double(operations) * 1_000_000_000
	}

	private func streamSubscriber(_ owner: BenchmarkOwner) -> Task<Void, Never> {
		let stream: AsyncStream<Void> = TestStorage.stream(key: .bindKey, bufferingPolicy: .bufferingNewest(1))
		return Task { @MainActor [weak owner] in
			for await _ in stream { owner?.signals += 1 }
		}
	}

	private func sendAndWait(_ value: Int, for owners: [BenchmarkOwner]) {
		let expected = owners[0].signals + 1
		TestStorage.send(forKey: .bindKey, value: value)
		while owners.contains(where: { $0.signals < expected }) {
			RunLoop.main.run(mode: .default, before: .distantFuture)
		}
	}

	private func benchmarkBindScaling(subscribers: Int, deliveries: Int) {
		let key = TestStorage.Key.bindKey
		let sends = max(1, deliveries / subscribers)
		let received = LockedAtomic(wrappedValue: 0)
		var cancellables: [NSObject] = []
		cancellables.reserveCapacity(subscribers)

		let bindStart = DispatchTime.now()
		for _ in 0..<subscribers {
			let cancellable = NSObject()
			TestStorage.bind(key: key, cancellable: cancellable) { (_: Int?) in
				received.mutate { $0 += 1 }
			}
			cancellables.append(cancellable)
		}
		let bindSeconds = elapsedSeconds(since: bindStart)

		let sendStart = DispatchTime.now()
		for index in 0..<sends {
			TestStorage.send(forKey: key, value: index)
		}
		let sendSeconds = elapsedSeconds(since: sendStart)

		let unbindStart = DispatchTime.now()
		cancellables.forEach { TestStorage.unbind(key: key, cancellable: $0) }
		let unbindSeconds = elapsedSeconds(since: unbindStart)

		let column = "\(subscribers)".padding(toLength: 14, withPad: " ", startingAt: 0)
		print(column + String(format: "%12.0f %14.0f %14.0f %18.0f",
							  nanoseconds(bindSeconds, over: subscribers),
							  nanoseconds(unbindSeconds, over: subscribers),
							  nanoseconds(sendSeconds, over: sends),
							  nanoseconds(sendSeconds, over: sends * subscribers)))

		cancellables.removeAll()
		drainMainQueue()
		XCTAssertEqual(received.wrappedValue, sends * subscribers)
	}

	private func benchmarkActor(_ name: String) async -> Int {
		@ActorAtomic(0) var counter
		let storage = $counter
		let start = DispatchTime.now()
		await withTaskGroup(of: Void.self) { group in
			for _ in 0..<taskCount {
				group.addTask {
					for _ in 0..<self.opsPerTask {
						await storage.mutate { $0 += 1 }
					}
				}
			}
		}
		let count = await storage.current
		report(name, elapsedSeconds(since: start), count: count)
		return count
	}

// MARK: - Exposed Methods

	func testConcurrentAtomicCandidates_ShouldMeasureAndCompareAgainstStorage() async {
		let expected = taskCount * opsPerTask
		print("Simulating \(taskCount) concurrent tasks × \(opsPerTask) increments each (\(expected) total per candidate)")
		print("1–6 use atomic mutate; 7 uses @Stored get+set (not atomic under contention)\n")

		let nsLock = LockedAtomic(wrappedValue: 0)
		XCTAssertEqual(benchmarkThreads("1. NSLock") {
			nsLock.mutate { $0 += 1 }
		} finalCount: {
			nsLock.wrappedValue
		}, expected)

		let recursiveLock = RecursiveLockedAtomic(wrappedValue: 0)
		XCTAssertEqual(benchmarkThreads("2. NSRecursiveLock") {
			recursiveLock.mutate { $0 += 1 }
		} finalCount: {
			recursiveLock.wrappedValue
		}, expected)

		let gcd = GCDAtomic(wrappedValue: 0)
		XCTAssertEqual(benchmarkThreads("3. GCD barrier") {
			gcd.mutate { $0 += 1 }
		} finalCount: {
			gcd.wrappedValue
		}, expected)

		if #available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *) {
			let unfairLock = UnfairLockAtomic(wrappedValue: 0)
			XCTAssertEqual(benchmarkThreads("4. OSAllocatedUnfairLock") {
				unfairLock.mutate { $0 += 1 }
			} finalCount: {
				unfairLock.wrappedValue
			}, expected)
		}

		let actorCount = await benchmarkActor("5. Actor")
		XCTAssertEqual(actorCount, expected)

		let threadSafe = ThreadSafe(wrappedValue: 0)
		XCTAssertEqual(benchmarkThreads("6. Fusion ThreadSafe") {
			threadSafe.mutate { $0 += 1 }
		} finalCount: {
			threadSafe.wrappedValue
		}, expected)

		TestStorage.counter = 0
		_ = benchmarkThreads("7. Fusion Storage") {
			TestStorage.counter = (TestStorage.counter ?? 0) + 1
		} finalCount: {
			TestStorage.counter ?? 0
		}
		TestStorage.remove(keys: [.counterKey])
	}

	func testBindScaling_ShouldMeasureBindSendAndUnbindAgainstSubscriberCount() {
		let namespaceOps = 100_000
		let namespaceStart = DispatchTime.now()
		for _ in 0..<namespaceOps {
			_ = TestStorage.namespace(TestStorage.Key.bindKey)
		}
		let namespaceSeconds = elapsedSeconds(since: namespaceStart)

		print(String(format: "namespace() costs %.0f ns and is paid once by every bind, unbind and send\n",
					 nanoseconds(namespaceSeconds, over: namespaceOps)))
		print("Measuring against a growing number of cancellables bound to a single key")
		print("subscribers      bind (ns)    unbind (ns)      send (ns)   send per sub (ns)")

		[1, 10, 100, 1_000].forEach { benchmarkBindScaling(subscribers: $0, deliveries: 10_000) }
	}

	func testSendToTenOwners() {
		let owners = (0..<10).map { _ in BenchmarkOwner() }
		owners.forEach { TestStorage.bind(key: .bindKey, to: $0) { $0.signals += 1 } }
		measureLoop { TestStorage.send(forKey: .bindKey, value: $0) }
		owners.forEach { TestStorage.unbind(key: .bindKey, cancellable: $0) }
		drainMainQueue()
	}

	func testSendAndDeliverToTenOwners() {
		let owners = (0..<10).map { _ in BenchmarkOwner() }
		owners.forEach { TestStorage.bind(key: .bindKey, to: $0) { $0.signals += 1 } }
		measureLoop { sendAndWait($0, for: owners) }
		owners.forEach { TestStorage.unbind(key: .bindKey, cancellable: $0) }
	}

	func testSendToTenStreams() {
		let owners = (0..<10).map { _ in BenchmarkOwner() }
		let tasks = owners.map { streamSubscriber($0) }
		drainMainQueue()
		measureLoop { TestStorage.send(forKey: .bindKey, value: $0) }
		tasks.forEach { $0.cancel() }
		drainMainQueue()
	}

	func testSendAndDeliverToTenStreams() {
		let owners = (0..<10).map { _ in BenchmarkOwner() }
		let tasks = owners.map { streamSubscriber($0) }
		drainMainQueue()
		measureLoop { sendAndWait($0, for: owners) }
		tasks.forEach { $0.cancel() }
		drainMainQueue()
	}

	func testOwnerBindingLifecycle() {
		measureLoop { _ in
			let owner = BenchmarkOwner()
			TestStorage.bind(key: .bindKey, to: owner) { $0.signals += 1 }
		}
		drainMainQueue()
	}

	func testStreamSubscriptionLifecycle() {
		measureLoop { _ in
			let owner = BenchmarkOwner()
			streamSubscriber(owner).cancel()
		}
		drainMainQueue()
	}

	private func benchmarkKeyIndex<S : DataManageable>(_ name: String, _ type: S.Type, newKeys: Int, updates: Int) where S.Key == IndexedKey {
		let newStart = DispatchTime.now()
		for index in 0..<newKeys {
			type.set(index, forKey: IndexedKey(rawValue: "item.\(index)"))
		}
		let newSeconds = elapsedSeconds(since: newStart)

		let updateStart = DispatchTime.now()
		for index in 0..<updates {
			type.set(index, forKey: IndexedKey(rawValue: "item.0"))
		}
		let updateSeconds = elapsedSeconds(since: updateStart)

		let listStart = DispatchTime.now()
		let count = type.keys(prefix: "item.").count
		let listSeconds = elapsedSeconds(since: listStart)

		let removeStart = DispatchTime.now()
		type.removeAllKeys()
		type.flushPendingWrites()
		let removeSeconds = elapsedSeconds(since: removeStart)

		let column = name.padding(toLength: 14, withPad: " ", startingAt: 0)
		print(column + String(format: "%14.0f %14.0f %14.0f %16.0f",
							  nanoseconds(newSeconds, over: newKeys),
							  nanoseconds(updateSeconds, over: updates),
							  nanoseconds(listSeconds, over: 1),
							  nanoseconds(removeSeconds, over: newKeys)))

		XCTAssertEqual(count, newKeys)
		XCTAssertTrue(type.keys().isEmpty)
	}

	func testKeyIndex_ShouldMeasureNewKeysUpdatesListingAndRemoval() {
		print("storage        new key (ns)    update (ns)     keys() (ns)   remove all (ns/key)")
		benchmarkKeyIndex("StateStorage", IndexedStateStorage.self, newKeys: 10_000, updates: 100_000)
		benchmarkKeyIndex("FileManager", IndexedFileStorage.self, newKeys: 1_000, updates: 1_000)
	}
}
