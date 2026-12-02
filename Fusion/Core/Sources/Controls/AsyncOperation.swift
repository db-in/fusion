//
//  Created by Diney Bomfim on 11/11/24.
//

import Foundation

// MARK: - Definitions -

/// A closure that performs the work of an ``AsyncOperation``.
///
/// The closure receives the operation that runs it. It must call ``AsyncOperation/complete()`` when the work is done.
/// Until then the operation stays executing, and its slot in an ``AsyncOperationQueue`` stays occupied.
///
/// ```swift
/// let task: AsyncTask = { running in
///     DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
///         running.complete()
///     }
/// }
/// ```
///
/// - SeeAlso: ``AsyncOperationQueue/addTask(_:)``, ``AsyncOperation``
public typealias AsyncTask = (AsyncOperation) -> Void

/// Runs ``AsyncOperation`` tasks on an `OperationQueue` and limits how many of them execute at the same time.
///
/// Use it when many asynchronous jobs, such as downloads, parsing, or API calls, must not all start at once.
/// Each task is wrapped in an ``AsyncOperation``, so the queue starts the next task only after a running one calls
/// ``AsyncOperation/complete()`` or is cancelled. For synchronous work that doesn't need a limit, a plain `OperationQueue` is enough.
///
/// ```text
/// addTask(_:) ──► OperationQueue (at most maxConcurrentTasks running)
///                   ├── AsyncOperation #1 ──► task(self) ──► complete()
///                   ├── AsyncOperation #2 ──► task(self) ──► complete()
///                   └── waiting until a slot is free
/// ```
///
/// ## Usage
///
/// ```swift
/// let queue = AsyncOperationQueue(maxConcurrentTasks: 2)
/// let urls = [
///     URL(string: "https://example.com/1.json")!,
///     URL(string: "https://example.com/2.json")!,
///     URL(string: "https://example.com/3.json")!
/// ]
///
/// urls.forEach { url in
///     queue.addTask { running in
///         URLSession.shared.dataTask(with: url) { _, _, _ in
///             running.complete()
///         }.resume()
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. ``addTask(_:)`` wraps the closure in an ``AsyncOperation`` and adds it to an `OperationQueue`.
/// 2. The `OperationQueue` starts an operation when a concurrency slot is free, which calls ``AsyncOperation/start()``.
/// 3. The operation moves to the executing state and passes itself to the task closure.
/// 4. ``AsyncOperation/complete()`` or ``AsyncOperation/cancel()`` moves the operation to a finished state, which frees the slot.
///
/// ## Thread safety
///
/// The queue forwards to `OperationQueue`, which accepts calls from any thread. ``addTask(_:)``, ``cancelAll()``,
/// and ``maxConcurrentTasks`` can be called from any thread. Task closures run on the queue's threads,
/// never on the thread that called ``addTask(_:)``.
///
/// ## Performance
///
/// No baseline benchmark covers this type. Each task costs one ``AsyncOperation`` allocation plus the scheduling
/// done by `OperationQueue`. Scheduling is the dominant cost for very small tasks, so group small units of work into one task.
///
/// - Complexity: One operation is allocated per ``addTask(_:)`` call. Scheduling cost belongs to `OperationQueue`.
/// - Important: ``cancelAll()`` does not stop running closures. A task that never calls ``AsyncOperation/complete()`` keeps its slot forever.
/// - SeeAlso: ``AsyncOperation``, ``AsyncTask``
public class AsyncOperationQueue {
	
	private let queue: OperationQueue
	
	/// The maximum number of tasks that can run at the same time.
	///
	/// The value is passed to the `maxConcurrentOperationCount` of the underlying `OperationQueue`. Use `1` for one task at a time.
	/// Lowering it does not stop tasks that are already running; it applies to the tasks that start next.
	public var maxConcurrentTasks: Int {
		get { queue.maxConcurrentOperationCount }
		set { queue.maxConcurrentOperationCount = newValue }
	}
	
	/// Creates a queue that runs at most `maxConcurrentTasks` tasks at the same time.
	///
	/// - Parameter maxConcurrentTasks: The maximum number of tasks that can run at the same time.
	public init(maxConcurrentTasks: Int) {
		queue = OperationQueue()
		self.maxConcurrentTasks = maxConcurrentTasks
	}
	
	/// Adds a task to the queue. The task starts when a concurrency slot is free.
	///
	/// The task must call ``AsyncOperation/complete()`` when its asynchronous work finishes, which frees the slot for the next task.
	///
	/// - Parameter task: A closure that performs the asynchronous work. It receives the operation that runs it.
	/// - Complexity: One ``AsyncOperation`` is allocated and handed to the `OperationQueue`.
	public func addTask(_ task: @escaping AsyncTask) {
		queue.addOperation(AsyncOperation(task: task))
	}
	
	/// Cancels every operation in the queue.
	///
	/// Tasks that have not started never run. Running tasks are not interrupted, but they are reported as finished at once,
	/// so the queue can start other tasks while they still execute.
	///
	/// - Complexity: O(*n*), where *n* is the number of operations in the queue.
	public func cancelAll() {
		queue.cancelAllOperations()
	}
}

// MARK: - AsyncOperation Class -

/// An `Operation` subclass that runs an ``AsyncTask`` and stays executing until the task calls ``complete()``.
///
/// Use it for work that finishes later, such as network callbacks or delegate methods. A plain `Operation` finishes
/// as soon as its `main()` returns, which is too early for that work. To limit how many run at once, add them to an ``AsyncOperationQueue``.
///
/// ```text
/// ready ──start()──► executing ──complete()──► finished
///   │                    │
///   └───── cancel() ─────┴──► cancelled (also reported as finished)
/// ```
///
/// ## Usage
///
/// ```swift
/// let url = URL(string: "https://example.com/profile.json")!
/// let queue = OperationQueue()
///
/// let operation = AsyncOperation { running in
///     URLSession.shared.dataTask(with: url) { data, _, _ in
///         print(data?.count ?? 0)
///         running.complete()
///     }.resume()
/// }
///
/// queue.addOperation(operation)
/// ```
///
/// ## Behind the scenes
///
/// 1. ``start()`` returns early and finishes the operation when it was cancelled before it started. The task never runs in that case.
/// 2. Otherwise ``start()`` moves the state to ``State/executing`` and calls the task with the operation itself.
/// 3. Each state change is stored under an `NSLock`, then KVO notifications are sent for the `Operation` key paths of the old and new states.
/// 4. ``isFinished`` is `true` for both ``State/finished`` and ``State/cancelled``, which is how the queue frees the slot.
///
/// ## Thread safety
///
/// Reads and writes of ``state`` take an `NSLock`, so the state can be read or completed from any thread.
/// Checking whether a change is needed and writing the new value are two separate lock acquisitions, so two threads
/// that change the state at the same moment can both send notifications. The class is marked `@unchecked Sendable`,
/// so the task closure must be safe to run on the queue's thread.
///
/// ## Performance
///
/// No baseline benchmark covers this type. Every state read takes the lock. The lock reads in ``ThreadSafe`` measure
/// 6–7 ns in the README table, which is the scale to expect for these checks.
///
/// - Complexity: O(1) per state change.
/// - Important: Call ``complete()`` on every path, including failures. A task that never completes keeps its queue slot.
/// - Important: ``cancel()`` does not stop the task. It reports the operation as finished at once, so an ``AsyncOperationQueue`` can start another task while this one still runs.
/// - Important: Let the queue call ``start()``. Calling it yourself bypasses the queue's concurrency limit.
/// - SeeAlso: ``AsyncOperationQueue``, ``AsyncTask``
public class AsyncOperation: Operation, @unchecked Sendable {
	
	/// The lifecycle state of an ``AsyncOperation``. The raw value is the case name.
	public enum State: String {
		
		/// The operation is waiting to start. The queue has not started it yet.
		case ready
		
		/// The task is running and has not called ``AsyncOperation/complete()`` yet.
		case executing
		
		/// The task called ``AsyncOperation/complete()``. The operation is done.
		case finished
		
		/// The operation was cancelled. ``AsyncOperation/isFinished`` also returns `true` in this state.
		case cancelled
		
		fileprivate var keyPaths: [String] {
			switch self {
			case .ready:
				return ["isReady"]
			case .executing:
				return ["isExecuting"]
			case .finished:
				return ["isFinished"]
			case .cancelled:
				return ["isCancelled", "isFinished"]
			}
		}
	}
	
	private let task: AsyncTask
	private let lock = NSLock()
	private var storedState: State = .ready
	
	/// The current state of the operation.
	///
	/// Reads and writes are protected by a lock. Writing a different state sends KVO notifications for the `Operation`
	/// key paths of the old and new states, which is how `OperationQueue` learns about the change. Writing the current state does nothing.
	///
	/// - Important: A cancelled operation is also reported as finished, so an ``AsyncOperationQueue`` releases its slot.
	/// - Complexity: O(1).
	public var state: State {
		get { lock.withLock { storedState } }
		set {
			let oldValue = state
			guard oldValue != newValue else { return }
			let keyPaths = Array(Set(oldValue.keyPaths + newValue.keyPaths))
			keyPaths.forEach { willChangeValue(forKey: $0) }
			lock.withLock { storedState = newValue }
			keyPaths.forEach { didChangeValue(forKey: $0) }
		}
	}
	
	/// Always `true`. The queue waits for ``complete()`` instead of finishing the operation when ``start()`` returns.
	public override var isAsynchronous: Bool { true }
	
	/// `true` while the state is ``State/ready``.
	public override var isReady: Bool { state == .ready }
	
	/// `true` while the state is ``State/executing``.
	public override var isExecuting: Bool { state == .executing }
	
	/// `true` when the state is ``State/finished`` or ``State/cancelled``.
	public override var isFinished: Bool { state == .finished || state == .cancelled }
	
	/// `true` when the state is ``State/cancelled``.
	public override var isCancelled: Bool { state == .cancelled }
	
// MARK: - Constructors
	
	/// Creates an operation in the ``State/ready`` state. It runs `task` when it is started.
	///
	/// - Parameter task: The work to run. It receives the operation and must call ``complete()`` when the work is done.
	public init(task: @escaping AsyncTask) {
		self.task = task
		super.init()
	}
	
// MARK: - Exposed Methods
	
	/// Marks the operation as finished. Call it once from the task when the asynchronous work is done.
	///
	/// Calling it again after the operation has finished has no effect.
	///
	/// - Important: Call it on every path, including failures. Otherwise the queue slot is never released.
	/// - Complexity: O(1).
	public func complete() {
		state = .finished
	}
	
// MARK: - Overridden Methods
	
	/// Cancels the operation by setting its state to ``State/cancelled``. A finished operation is not affected.
	///
	/// A running task is not interrupted. The operation is reported as finished at once, so the queue can reuse its slot.
	///
	/// - Complexity: O(1).
	public override func cancel() {
		guard state != .finished else { return }
		state = .cancelled
	}
	
	/// Starts the operation. Called by an `OperationQueue`, not by your code.
	///
	/// If the operation was cancelled, it finishes without running the task. Otherwise it moves to ``State/executing``
	/// and runs the task with the operation as its argument.
	///
	/// - Complexity: O(1), plus the cost of the task itself, which runs inside this call.
	public override func start() {
		guard !isCancelled else {
			state = .finished
			return
		}
		
		state = .executing
		task(self)
	}
}
