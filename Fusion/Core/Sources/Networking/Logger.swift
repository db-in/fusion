//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

fileprivate extension Data {
	
	func appendToFile(key: String? = nil, newLine: Bool = true, maxSize: UInt64 = .max) {
		let validKey = key ?? "\(type(of: self))"
		let url = FileManager.default.appGroup.appendingPathComponent(validKey.hash.description)
		let newLineData = "\n".data(using: .utf8) ?? Data()
		let finalData = newLine ? self + newLineData : self
		
		if let fileHandle = try? FileHandle(forWritingTo: url) {
			defer { fileHandle.closeFile() }
			let size = fileHandle.seekToEndOfFile()
			fileHandle.write(finalData)
			guard size + UInt64(finalData.count) > maxSize else { return }
			Data.trimFile(at: url, keeping: Int(maxSize / 2))
		} else {
			try? finalData.write(to: url, options: .atomic)
		}
	}
	
	static func trimFile(at url: URL, keeping bytes: Int) {
		guard let data = try? Data(contentsOf: url), data.count > bytes else { return }
		let tail = data.suffix(bytes)
		let newLine = UInt8(ascii: "\n")
		let start = tail.firstIndex(of: newLine).map { tail.index(after: $0) } ?? tail.startIndex
		try? Data(tail[start...]).write(to: url, options: .atomic)
	}
	
	static func loadFile(key: String? = nil) -> Self? {
		let validKey = key ?? "\(self)"
		let url = FileManager.default.appGroup.appendingPathComponent(validKey.hash.description)
		return try? Data(contentsOf: url)
	}
}

fileprivate struct LogStorage : DataManageable {
	
	fileprivate typealias Storage = FileManager
	
	fileprivate enum Key : String, CaseIterable {
		case logs
	}
	
	static let queue = DispatchQueue(label: "Fusion.Logger", qos: .utility)
	
	@ThreadSafe static var maxFileSize: UInt64 = 15 * 1024 * 1024
	
	static func persistsAsynchronously(forKey key: Key) -> Bool { false }
	
// MARK: - Properties
	
	private static var rawLogs: [LogEntry] {
		let namespace = namespace(Key.logs)
		let rawData = Data.loadFile(key: namespace)
		guard let validData = rawData else { return [] }
		let string = String(data: validData, encoding: .utf8)
		let lines = string?.components(separatedBy: "\n")
		let entries = lines?.filter { !$0.isEmpty }.compactMap(LogEntry.load)
		return entries?.reversed() ?? []
	}
	
	fileprivate static var allLogs: [LogEntry] {
		queue.sync { InMemoryCache.getOrSet(key: namespace(Key.logs), newValue: rawLogs) ?? [] }
	}
	
	fileprivate static func append(entry: LogEntry) {
		let namespace = namespace(Key.logs)
		queue.async {
			entry.data?.appendToFile(key: namespace, newLine: true, maxSize: maxFileSize)
			InMemoryCache.flush(key: namespace)
		}
	}
	
	fileprivate static func flush() {
		queue.sync { removeAllKeys() }
	}
}

/// A closure that builds one log message, or returns `nil` to skip it.
///
/// The `basic` and `full` parameters of ``Logger/log(basic:full:save:)`` are autoclosures of this type. The expression is evaluated only when the level needs the message.
public typealias LogString = () -> String?

/// A single log record with an optional basic message, an optional full message, and the date it was created.
///
/// ``Logger`` creates one entry per call, prints the message that the level needs, and saves the entry when asked. Use
/// `LogEntry` directly when you build or print a message yourself. Saved entries come back through ``Logger/localCache``.
///
/// ```text
/// Logger.log(basic:full:save:)
///        │
///        ▼
/// LogEntry(date:basic:full:)
///        │
///        ├─ printing(level) ──► console (basic message, or the whole entry)
///        │
///        └─ save ──► one JSON line in the app group log file
/// ```
///
/// ## Usage
///
/// ```swift
/// let entry = LogEntry(basic: "Sync finished", full: "Synced 3 pages in 1.2 s").printing(.full)
/// let text = entry.description
/// ```
///
/// ## Behind the scenes
///
/// 1. ``description`` joins the non-nil ``basic`` and ``full`` messages with a newline.
/// 2. The type is `Codable`, so a saved entry is encoded as one JSON object, and each object is written on its own line of the log file.
/// 3. ``Logger/localCache`` splits the file into lines and decodes each line back into an entry, so every entry is a self-contained record.
///
/// ## Thread safety
///
/// An entry is an immutable value type with `let` properties, so it can be created on one thread and read on another without a lock.
///
/// ## Performance
///
/// Creating an entry is cheap. Printing is the expensive part, because `debugPrint` writes to the console on the calling thread.
/// Saving is asynchronous, so the caller doesn't wait for the file write. No benchmark covers `LogEntry` itself.
///
/// - Complexity: O(1) to create the entry, plus the size of its messages when it's encoded or printed.
/// - Important: ``date`` defaults to the moment the entry is created, not the moment it's saved.
/// - SeeAlso: ``Logger``, ``LogString``.
public struct LogEntry: Codable, Equatable, CustomStringConvertible {
	
	/// The date the log entry was created.
	public let date: Date
	
	/// The basic log message.
	public let basic: String?
	
	/// The full log message.
	public let full: String?
	
	/// The basic and full messages joined by a newline.
	///
	/// A `nil` message is skipped, so the description is empty when both messages are `nil`.
	public var description: String { [basic, full].compactMap({ $0 }).joined(separator: "\n") }
	
	/// Initializes a new `LogEntry` instance with optional basic and full log messages.
	///
	/// - Parameters:
	///   - date: The date of the log entry. Default is the current date.
	///   - basic: The basic log message. Default is `nil`.
	///   - full: The full log message. Default is `nil`.
	/// - Complexity: O(1).
	public init(date: Date = Date(), basic: String? = nil, full: String? = nil) {
		self.date = date
		self.basic = basic
		self.full = full
	}
	
	/// Prints the log entry to the debug console and returns the log entry instance.
	///
	/// - Parameter logLevel: The level that decides what is printed. `.basic` prints the basic message, `.full` prints the entry, and `.silent` or `.none` print nothing.
	/// - Returns: The log entry instance.
	/// - Complexity: O(1) plus the cost of printing the message.
	@discardableResult public func printing(_ logLevel: Logger) -> Self {
		switch logLevel {
		case .basic:
			if let basic = basic {
				debugPrint(basic)
			}
		case.full:
			debugPrint(self)
		default:
			break
		}
		
		return self
	}
}

// MARK: - Type -

/// The logging level that decides what a call prints and whether it saves the entry.
///
/// Use ``global`` for the app's default level, and call a level directly, such as `Logger.silent`, when one component needs a different level.
/// Choose `Logger` over `print` when messages should be silent in release builds, or kept on disk for a later review in ``localCache``.
///
/// ```text
/// Logger.log(basic:full:save:)
///        │
///        ├─ .none ──────────────────────────► return, no closure runs
///        │
///        ▼
/// LogEntry (only the messages the level needs)
///        │
///        ├─ printing(level) ──► console, on the calling thread
///        │
///        └─ save == true ──► utility serial queue ──► app group log file
/// ```
///
/// ## Usage
///
/// ```swift
/// Logger.global.log(basic: "Profile request started", full: "GET /profile", save: false)
///
/// Logger.global.logTimeProfile(basic: "Profile loaded", precision: 3, save: true) {
///     _ = [1, 2, 3].reduce(0, +)
/// }
///
/// let recent = Array(Logger.localCache.prefix(5))
/// ```
///
/// ## Behind the scenes
///
/// 1. ``log(basic:full:save:)`` returns at once for ``none``. For the other levels it builds a ``LogEntry`` with the messages it needs:
///    the basic message for every level except `silent` without saving, and the full message for `full` or when saving.
/// 2. The entry is printed on the calling thread. A saved entry is handed to a utility serial queue, which appends one JSON line to a file in the app group container.
/// 3. When an append would pass ``maxFileSize``, the file is trimmed to its newest half, starting at the first complete line.
/// 4. ``localCache`` reads the file, splits it into lines, decodes each line, and returns the entries newest first. The array is cached in ``InMemoryCache`` until the next save.
///
/// ## Thread safety
///
/// ``log(basic:full:save:)`` can be called from any thread. Printing happens on the calling thread, and saves run on the private utility queue.
/// ``localCache`` and ``flushLocalCache()`` wait on that queue, so they see every save that was queued before them.
/// ``maxFileSize`` is guarded by a `ThreadSafe` lock. ``global`` is a plain `static var` with no lock, so set it once at launch, before other threads log.
///
/// ## Performance
///
/// The silent level without saving returns in 5 ns per call on macOS, measured by `testSilentLoggerWithoutSaving` in the 2.1.1 M4 Pro baseline,
/// because it returns before any closure runs. Printing with `basic` or `full` is the expensive part, because `debugPrint` writes to the console.
/// A save adds an asynchronous append that doesn't block the caller. ``localCache`` is the costly read: every save clears the cache, so the next read
/// parses the whole log file, which can be up to ``maxFileSize`` bytes.
///
/// - Complexity: O(1) per call when nothing is printed or saved, plus the cost of the closures that run and of encoding a saved entry.
/// - Important: In release builds ``global`` is ``none``, so nothing is printed or saved by default.
/// - Important: Saved entries stay on disk across launches until ``flushLocalCache()`` runs, so keep secrets out of log messages.
/// - SeeAlso: ``LogEntry``, ``Constant/isDebug``, ``InMemoryCache``.
public enum Logger {
	
	/// The basic level. Prints only the basic message of each call.
	///
	/// A call that doesn't save evaluates only the basic closure. A saved call evaluates both closures and stores both messages.
	case basic
	
	/// The full level. Prints the entry's description, which includes the basic and full messages.
	///
	/// A call evaluates both closures, and a saved call stores both messages.
	case full
	
	/// The silent level. Prints nothing.
	///
	/// A call without saving returns before any closure runs. A call with `save: true` still stores the entry.
	case silent
	
	/// The disabled level. Every call returns at once.
	///
	/// Nothing is printed or saved, even when `save` is `true`, and no closure runs.
	case none

// MARK: - Properties

	/// The default level for the app's logging, initialized from ``Constant/isDebug``.
	///
	/// It's ``basic`` in debug builds, where `Constant.isDebug` is `true`, and ``none`` in release builds.
	///
	/// - Important: It's a plain `static var` with no lock. Set it once at launch, before other threads log.
	public static var global: Logger = Constant.isDebug ? .basic : .none
	
	/// The saved log entries, newest first.
	///
	/// The first read after a save parses the whole log file on the calling thread, after it waits for queued saves. Reads between
	/// saves return the cached array. Each save clears the cache.
	///
	/// - Complexity: O(e) on a cache miss, where e is the number of saved entries. A cache hit costs O(1) on average.
	public static var localCache: [LogEntry] { LogStorage.allLogs }
	
	/// The size, in bytes, that the log file may reach before it is trimmed. The default is 15 MB.
	///
	/// When a save would pass the limit, the file keeps only its newest half, starting at the first complete line. The new value applies to later saves.
	///
	/// - Important: Reads and writes go through a `ThreadSafe` lock, so the value can be changed from any thread.
	public static var maxFileSize: UInt64 {
		get { LogStorage.maxFileSize }
		set { LogStorage.maxFileSize = newValue }
	}

// MARK: - Exposed Methods

	/// Prints the message that the level needs, and saves the entry when `save` is `true`.
	///
	/// The closures run only for the messages that the call uses. With ``none``, or with ``silent`` and `save: false`, nothing runs.
	/// Saves are asynchronous, so the caller doesn't wait for the file write.
	///
	/// ```swift
	/// Logger.global.log(basic: "Cart updated", full: "Cart has 3 items", save: true)
	/// ```
	///
	/// - Parameters:
	///   - basic: A closure that provides the basic log message. Default is `nil`.
	///   - full: A closure that provides the full log message. Default is `nil`.
	///   - save: A Boolean indicating whether to save the log entry to storage. Default is `true`.
	/// - Complexity: O(1) plus the cost of the closures that run, and of encoding a saved entry.
	/// - Important: With ``none``, `save: true` doesn't save anything.
	public func log(basic: @autoclosure LogString = nil, full: @autoclosure LogString = nil, save: Bool = true) {
		switch self {
		case .basic, .full, .silent:
			break
		case .none:
			return
		}
		
		let needsBasic = save || self != .silent
		let needsFull = save || self == .full
		guard needsBasic || needsFull else { return }
		
		let log = LogEntry(basic: needsBasic ? basic() : nil, full: needsFull ? full() : nil).printing(self)
		guard save else { return }
		LogStorage.append(entry: log)
	}
	
	/// Logs the execution time of a closure, formatted with a specified precision.
	///
	/// The closure always runs, even at ``none``. The time is measured with `Date`, a wall-clock time, so a clock change during the
	/// closure can skew the result. The basic message is prefixed with the elapsed time, such as `⏱️ Time Profile: 0.01234s`.
	///
	/// - Parameters:
	///   - basic: A closure that provides the basic log message. Default is `nil`.
	///   - full: A closure that provides the full log message. Default is `nil`.
	///   - precision: The number of decimal places to display for the elapsed time. Default is `5`.
	///   - save: A Boolean indicating whether to save the log entry to storage. Default is `false`.
	///   - closure: The closure whose execution time will be logged.
	/// - Complexity: O(1) plus the cost of `closure`.
	/// - Important: The basic closure runs after the timer stops, and it runs even at ``none``. The full closure runs only when the level needs it.
	public func logTimeProfile(basic: @autoclosure LogString = nil, full: @autoclosure LogString = nil, precision: Int = 5, save: Bool = false, closure: Callback) {
		let date = Date()
		closure()
		let elapsedTime = Date().timeIntervalSince(date)
		let timeLog = [String(format: "⏱️ Time Profile: %.\(precision)fs", elapsedTime), basic()].compactMap({ $0 }).joined(separator: " - ")
		log(basic: timeLog, full: full(), save: save)
	}
	
	/// Deletes every saved log entry and clears the in-memory copy.
	///
	/// The call waits for queued saves first, so no entry is written after the deletion. Later saves start a new log file.
	///
	/// - Important: The deletion is permanent. Entries saved before the call can't be read afterwards.
	public static func flushLocalCache() {
		LogStorage.flush()
	}
}
