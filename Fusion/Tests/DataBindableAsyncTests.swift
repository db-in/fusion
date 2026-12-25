//
//  Created by Diney Bomfim on 11/4/26.
//

import Foundation
import Testing
@testable import Fusion

// MARK: - Definitions -

struct AsyncMockStorage : DataManageable {
	
	typealias Storage = StateStorage
	
	enum Key : String, CaseIterable {
		case value
		case notification
		case stored
	}
}

@MainActor
private final class BindOwner {
	
	var runs = 0
	var value: Int?
	private let released: ThreadSafe<[Bool]>?
	
	init(released: ThreadSafe<[Bool]>? = nil) {
		self.released = released
	}
	
	deinit { released?.mutate { $0.append(Thread.isMainThread) } }
	
	func refresh(_ key: SpyKey) {
		runs += 1
		value = SpyStore.value(forKey: key)
	}
}

private final class UnbindOnDeinit {
	
	let key: SpyKey
	
	init(_ key: SpyKey) {
		self.key = key
	}
	
	deinit { SpyStore.unbind(key: key, cancellable: self) }
	
	func touch() { }
}

// MARK: - Type -

extension FusionSuite {
	
	@Suite
	struct DataBindableAsyncTests {
		
		init() {
			AsyncMockStorage.removeAllKeys()
		}
		
		@Test
		func waitForValue_WhenKeyIsUpdated_ShouldReturnTheNewValue() async {
			let task = Task { () -> String? in await AsyncMockStorage.waitForValue(key: .value) }
			try? await Task.sleep(nanoseconds: 50_000_000)
			AsyncMockStorage.set("updated", forKey: .value)
			#expect(await task.value == "updated")
		}
		
		@Test
		func waitForNotification_WhenKeyIsUpdated_ShouldResume() async {
			let task = Task { await AsyncMockStorage.waitForNotification(key: .notification) }
			try? await Task.sleep(nanoseconds: 50_000_000)
			AsyncMockStorage.set(1, forKey: .notification)
			#expect(await completes(within: 1) { await task.value })
		}
		
		@Test
		func waitForValue_WhenTaskIsCancelled_ShouldReturnNil() async {
			let task = Task { () -> String? in await AsyncMockStorage.waitForValue(key: .value) }
			try? await Task.sleep(nanoseconds: 50_000_000)
			task.cancel()
			let finished = await completes(within: 1) { _ = await task.value }
			#expect(finished)
		}
		
		@Test
		func waitForNotification_WhenTaskIsCancelled_ShouldResume() async {
			let task = Task { await AsyncMockStorage.waitForNotification(key: .notification) }
			try? await Task.sleep(nanoseconds: 50_000_000)
			task.cancel()
			let finished = await completes(within: 1) { await task.value }
			#expect(finished)
		}
		
		@Test
		func stream_WhenKeyIsUpdated_ShouldYieldEveryValueIncludingRemoval() async {
			let task = Task { () -> [String?] in
				var values: [String?] = []
				for await value: String? in AsyncMockStorage.stream(key: .value) {
					values.append(value)
					if values.count == 3 { break }
				}
				return values
			}
			try? await Task.sleep(nanoseconds: 50_000_000)
			AsyncMockStorage.set("first", forKey: .value)
			try? await Task.sleep(nanoseconds: 20_000_000)
			AsyncMockStorage.set("second", forKey: .value)
			try? await Task.sleep(nanoseconds: 20_000_000)
			AsyncMockStorage.remove(keys: [.value], bindType: String.self)
			#expect(await task.value == ["first", "second", nil])
		}
		
		@Test
		func stream_WhenKeyIsUpdated_ShouldYieldVoidNotifications() async {
			let task = Task { () -> Int in
				var count = 0
				for await _ in AsyncMockStorage.stream(key: .notification) as AsyncStream<Void> {
					count += 1
					if count == 2 { break }
				}
				return count
			}
			try? await Task.sleep(nanoseconds: 50_000_000)
			AsyncMockStorage.set(1, forKey: .notification)
			try? await Task.sleep(nanoseconds: 20_000_000)
			AsyncMockStorage.set(2, forKey: .notification)
			#expect(await task.value == 2)
		}
		
		@Test
		func stream_WhenIteratingTaskIsCancelled_ShouldTerminate() async {
			let task = Task {
				for await _ in AsyncMockStorage.stream(key: .value) as AsyncStream<String?> { }
			}
			try? await Task.sleep(nanoseconds: 50_000_000)
			task.cancel()
			#expect(await completes(within: 1) { await task.value })
		}
		
		@Test
		func store_WithSuccessfulOperation_ShouldPersistAndReturnTheValue() async throws {
			let value = try await AsyncMockStorage.store(.stored) { "fresh" }
			let stored: String? = AsyncMockStorage.value(forKey: .stored)
			#expect(value == "fresh")
			#expect(stored == "fresh")
		}
		
		@Test
		func store_WithFailingOperation_ShouldKeepTheExistingValue() async {
			AsyncMockStorage.set("existing", forKey: .stored)
			await #expect(throws: RESTError.self) {
				try await AsyncMockStorage.store(.stored) { () async throws -> String in throw RESTError.unkown(nil) }
			}
			let stored: String? = AsyncMockStorage.value(forKey: .stored)
			#expect(stored == "existing")
		}
		
		@Test
		func store_WithFailingOperationAndDestructiveMode_ShouldRemoveTheExistingValue() async {
			AsyncMockStorage.set("existing", forKey: .stored)
			await #expect(throws: RESTError.self) {
				try await AsyncMockStorage.store(.stored, nonDestructive: false) { () async throws -> String in throw RESTError.unkown(nil) }
			}
			let stored: String? = AsyncMockStorage.value(forKey: .stored)
			#expect(stored == nil)
		}
		
		@Test
		func store_WithSuccessfulOperation_ShouldNotifyTheBinds() async throws {
			let waiter = Task { () -> String? in await AsyncMockStorage.waitForValue(key: .stored) }
			try? await Task.sleep(nanoseconds: 50_000_000)
			try await AsyncMockStorage.store(.stored) { "notified" }
			#expect(await waiter.value == "notified")
		}
		
		@Test
		func waitForValue_WhenAlreadyCancelled_ShouldReturnImmediately() async {
			let task = Task { () -> String? in
				withUnsafeCurrentTask { $0?.cancel() }
				return await AsyncMockStorage.waitForValue(key: .value)
			}
			let finished = await completes(within: 1) { _ = await task.value }
			#expect(finished)
		}
	}
	
	@Suite
	@MainActor
	struct DataBindableOwnerTests {
		
		private let key = SpyKey.unique
		private let otherKey = SpyKey.unique
		
		private func boundOwners(_ key: SpyKey) -> Int {
			Wrapper.all[SpyStore.namespace(key)]?.owners.count ?? 0
		}
		
		private func drainMainQueue() async {
			await withCheckedContinuation { continuation in
				DispatchQueue.main.async { continuation.resume() }
			}
		}
		
		@Test
		func bindToOwner_WhenOwnerDeallocates_ShouldRemoveItsEntry() {
			var owner: BindOwner? = BindOwner()
			weak let reference = owner
			SpyStore.bind(key: key, otherKey, to: owner!) { $0.runs += 1 }
			#expect(boundOwners(key) == 1)
			#expect(boundOwners(otherKey) == 1)
			
			owner = nil
			
			#expect(reference == nil)
			#expect(boundOwners(key) == 0)
			#expect(boundOwners(otherKey) == 0)
		}
		
		@Test
		func bindToOwner_WhenBoundAgain_ShouldReplaceTheEarlierBinding() async {
			let owner = BindOwner()
			var replacedRuns = 0
			SpyStore.bind(key: key, to: owner) { _ in replacedRuns += 1 }
			SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			await drainMainQueue()
			
			#expect(replacedRuns == 0)
			#expect(owner.runs == 1)
			#expect(boundOwners(key) == 1)
		}
		
		@Test
		func bindToOwner_WhenBoundAgainWithAQueuedRun_ShouldDropTheRun() async {
			let owner = BindOwner()
			var replacedRuns = 0
			SpyStore.bind(key: key, to: owner) { _ in replacedRuns += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
			await drainMainQueue()
			
			#expect(replacedRuns == 0)
			#expect(owner.runs == 0)
			
			SpyStore.send(forKey: key, value: 2)
			await drainMainQueue()
			#expect(owner.runs == 1)
		}
		
		@Test
		func bindToOwner_WhenUnboundWithAQueuedRun_ShouldDropTheRun() async {
			let owner = BindOwner()
			SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			SpyStore.unbind(key: key, cancellable: owner)
			await drainMainQueue()
			
			#expect(owner.runs == 0)
			#expect(boundOwners(key) == 0)
		}
		
		@Test
		func bindToOwner_WhenOwnerDeallocatesWithAQueuedRun_ShouldDropTheRun() async {
			var owner: BindOwner? = BindOwner()
			var runs = 0
			SpyStore.bind(key: key, to: owner!) { _ in runs += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			owner = nil
			await drainMainQueue()
			
			#expect(runs == 0)
		}
		
		@Test
		func bindToOwner_WithABurstOfWrites_ShouldRunOnceWithTheLatestValue() async {
			let key = key
			let owner = BindOwner()
			SpyStore.bind(key: key, to: owner) { $0.refresh(key) }
			
			(1...50).forEach { SpyStore.set($0, forKey: key) }
			await drainMainQueue()
			
			#expect(owner.runs == 1)
			#expect(owner.value == 50)
		}
		
		@Test
		func bindToOwner_WithAWriteDuringTheAction_ShouldRunAgain() async {
			let key = key
			let owner = BindOwner()
			SpyStore.bind(key: key, to: owner) {
				$0.refresh(key)
				if $0.runs == 1 { SpyStore.set(2, forKey: key) }
			}
			
			SpyStore.set(1, forKey: key)
			await drainMainQueue()
			await drainMainQueue()
			
			#expect(owner.runs == 2)
			#expect(owner.value == 2)
		}
		
		@Test
		func bindToOwner_WithSeveralKeys_ShouldShareOneRun() async {
			let owner = BindOwner()
			SpyStore.bind(key: key, otherKey, to: owner) { $0.runs += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			SpyStore.send(forKey: otherKey, value: 1)
			await drainMainQueue()
			#expect(owner.runs == 1)
			
			SpyStore.send(forKey: otherKey, value: 2)
			await drainMainQueue()
			#expect(owner.runs == 2)
		}
		
		@Test
		func unbind_WithOneOfSeveralKeys_ShouldKeepTheOthers() async {
			let owner = BindOwner()
			SpyStore.bind(key: key, otherKey, to: owner) { $0.runs += 1 }
			SpyStore.unbind(key: key, cancellable: owner)
			
			SpyStore.send(forKey: key, value: 1)
			await drainMainQueue()
			#expect(owner.runs == 0)
			
			SpyStore.send(forKey: otherKey, value: 1)
			await drainMainQueue()
			#expect(owner.runs == 1)
		}
		
		@Test
		func bindToOwner_WhenOneOfSeveralKeysIsBoundAgain_ShouldKeepTheOthers() async {
			let owner = BindOwner()
			var reboundRuns = 0
			SpyStore.bind(key: key, otherKey, to: owner) { $0.runs += 1 }
			SpyStore.bind(key: key, to: owner) { _ in reboundRuns += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			await drainMainQueue()
			#expect(owner.runs == 0)
			#expect(reboundRuns == 1)
			
			SpyStore.send(forKey: otherKey, value: 1)
			await drainMainQueue()
			#expect(owner.runs == 1)
			#expect(reboundRuns == 1)
		}
		
		@Test
		func bindToOwner_WhenBoundAgain_ShouldKeepTheCancellableCallbacks() async {
			let owner = BindOwner()
			var values: [Int?] = []
			var notifications = 0
			SpyStore.bind(key: key, cancellable: owner) { (value: Int?) in values.append(value) }
			SpyStore.bind(key: key, cancellable: owner) { notifications += 1 }
			SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
			SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
			
			SpyStore.send(forKey: key, value: 1)
			SpyStore.send(forKey: key, value: 2)
			await drainMainQueue()
			
			#expect(values == [1, 2])
			#expect(notifications == 2)
			#expect(owner.runs == 1)
			
			SpyStore.unbind(key: key, cancellable: owner)
			SpyStore.send(forKey: key, value: 3)
			await drainMainQueue()
			#expect(values == [1, 2])
			#expect(owner.runs == 1)
		}
		
		@Test
		func bindToOwner_WhenBoundRepeatedly_ShouldNotGrowTheDeinitHook() {
			let owner = BindOwner()
			
			for _ in 0..<100 {
				SpyStore.bind(key: key, otherKey, to: owner) { $0.runs += 1 }
				SpyStore.unbind(key: otherKey, cancellable: owner)
			}
			
			#expect(DeinitCallback.attached(to: owner).nameKeys.count == 2)
			#expect(boundOwners(key) == 1)
			#expect(boundOwners(otherKey) == 0)
		}
		
		@Test
		func bindToOwner_WithConcurrentWrites_ShouldEndWithTheLatestValue() async {
			let key = key
			let owner = BindOwner()
			SpyStore.bind(key: key, to: owner) { $0.refresh(key) }
			
			await withTaskGroup(of: Void.self) { group in
				for writer in 0..<8 {
					group.addTask { for index in 0..<500 { SpyStore.set(writer * 1_000 + index, forKey: key) } }
				}
			}
			await drainMainQueue()
			
			#expect((1...4_000).contains(owner.runs))
			#expect(owner.value != nil)
			#expect(owner.value == SpyStore.value(forKey: key))
		}
		
		@Test
		func bindToOwner_WithBackgroundWrites_ShouldNeverReleaseTheOwnerOffTheMainThread() async {
			let key = key
			let released = ThreadSafe<[Bool]>(wrappedValue: [])
			let writer = Task.detached {
				while !Task.isCancelled { SpyStore.send(forKey: key, value: 1) }
			}
			
			for index in 0..<2_000 {
				let owner = BindOwner(released: released)
				SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
				if index.isMultiple(of: 20) { await drainMainQueue() }
			}
			writer.cancel()
			await writer.value
			
			#expect(released.wrappedValue.count == 2_000)
			#expect(released.wrappedValue.allSatisfy { $0 })
			#expect(boundOwners(key) == 0)
		}
		
		@Test
		func bindToOwner_WhenACapturedObjectUnbindsOnDeinit_ShouldNotDeadlock() {
			let owner = BindOwner()
			var captured: UnbindOnDeinit? = UnbindOnDeinit(otherKey)
			weak var reference = captured
			
			SpyStore.bind(key: key, to: owner) { [captured] _ in captured?.touch() }
			captured = nil
			#expect(reference != nil)
			SpyStore.bind(key: key, to: owner) { $0.runs += 1 }
			#expect(reference == nil)
			
			captured = UnbindOnDeinit(otherKey)
			reference = captured
			SpyStore.bind(key: key, cancellable: owner) { [captured] in captured?.touch() }
			captured = nil
			#expect(reference != nil)
			SpyStore.unbind(key: key, cancellable: owner)
			#expect(reference == nil)
		}
	}
	
	@Suite
	struct DataAppendTests {
		
		init() {
			Data.dataToAppend = nil
		}
		
		@Test
		func appendDataIfNeeded_WithPendingData_ShouldMergeAndFlush() throws {
			Data.dataToAppend = ["extra": "value"]
			let data = try #require(["key": "value"].data)
			let merged = data.appendDataIfNeeded()
			let object = try #require(try JSONSerialization.jsonObject(with: merged) as? [String: String])
			#expect(object == ["key": "value", "extra": "value"])
			#expect(Data.dataToAppend == nil)
		}
		
		@Test
		func appendDataIfNeeded_WithNonJSONData_ShouldKeepThePendingData() {
			Data.dataToAppend = ["extra": "value"]
			let data = Data("plain".utf8)
			#expect(data.appendDataIfNeeded() == data)
			#expect(Data.dataToAppend != nil)
			Data.dataToAppend = nil
		}
		
		@Test
		func appendDataIfNeeded_WithConcurrentCalls_ShouldConsumeThePendingDataOnlyOnce() async throws {
			let data = try #require(["key": "value"].data)
			for _ in 0..<200 {
				Data.dataToAppend = ["extra": "value"]
				let merges = ThreadSafe(wrappedValue: 0)
				await withTaskGroup(of: Void.self) { group in
					for _ in 0..<8 {
						group.addTask {
							if data.appendDataIfNeeded() != data {
								merges.mutate { $0 += 1 }
							}
						}
					}
				}
				#expect(merges.wrappedValue == 1)
			}
		}
	}
}
