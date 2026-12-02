//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

/// Helpers for building header and query dictionaries.
public extension Dictionary where Key == String, Value == String {
	
	/// Returns a copy of the dictionary with a query item added.
	///
	/// Items without a value are ignored. When the name already exists, the new value replaces the old one.
	///
	/// - Parameters:
	///   - lhs: The dictionary to copy.
	///   - rhs: The query item to add.
	/// - Returns: A new dictionary that includes the query item.
	/// - Complexity: O(n), where n is the number of entries in the dictionary.
	static func + (lhs: Self, rhs: URLQueryItem) -> Self {
		guard let value = rhs.value else { return lhs }
		return lhs + [rhs.name : value]
	}
}

/// Helpers that read and append URL query items.
public extension URL {
	
	/// The query items of the URL as a dictionary of decoded names and values.
	///
	/// Items without a value are skipped. When a name appears more than once, the last value wins.
	///
	/// - Complexity: O(q), where q is the number of query items in the URL.
	var queryItemsDictionary: [String: String] {
		URLComponents(url: self, resolvingAgainstBaseURL: false)?.queryItems?.reduce([:], +) ?? [:]
	}
	
	/// Returns a copy of the URL with the keys of a JSON object added as query items.
	///
	/// The new items are appended after the existing query items, which are kept. Each value is converted
	/// with string interpolation, so a nested object or array becomes its description text, not JSON.
	///
	/// ```swift
	/// let url = URL(string: "https://api.example.com/search?page=1")!
	/// let filtered = url.appendedQuery(data: #"{"q":"swift"}"#.data(using: .utf8))
	/// ```
	///
	/// - Parameter data: JSON data. Only a JSON object adds items. `nil`, invalid JSON, or any other JSON value returns the URL unchanged.
	/// - Returns: The URL with the new query items, or the original URL when nothing is added.
	/// - Complexity: O(n), where n is the size of the JSON data, because the data is parsed first.
	/// - Important: The order of the added items follows the dictionary's iteration order, which is not stable across runs.
	func appendedQuery(data: Data?) -> URL {
		var components = URLComponents(url: self, resolvingAgainstBaseURL: false)
		let query = data?.dictionaryObject.compactMap { URLQueryItem(name: $0, value: "\($1)") } ?? []
		guard !query.isEmpty else { return self }
		let existing = components?.queryItems ?? []
		components?.queryItems = existing + query
		
		return components?.url ?? self
	}
}

/// Helpers that stage the bytes of an upload for the next ``RESTBuilder`` request.
public extension Data {
	
	/// The size of the data as a human-readable string, such as a file size, formatted with `ByteCountFormatter`'s default style.
	///
	/// - Complexity: O(1). A new `ByteCountFormatter` is created on every access, so keep it off hot paths.
	var byteCount: String { ByteCountFormatter().string(fromByteCount: Int64(count)) }
	
	private static let pendingDataToAppend = ThreadSafe<[String : Any]?>(wrappedValue: nil)
	
	/// Extra JSON fields merged into the body of the next request that carries a JSON object.
	///
	/// Set it before calling ``RESTBuilder/execute(body:headers:then:)``. The first ``appendDataIfNeeded()`` call that
	/// merges it clears it, so the values are used once. Requests without a body and uploads never consume it, while
	/// GET requests with a body consume it as query items. A body that isn't a JSON object leaves it in place.
	/// Reads and writes are guarded by a lock, and concurrent requests never consume the same value twice.
	///
	/// ```swift
	/// Data.dataToAppend = ["deviceId": "A1"]
	/// let (user, _) = try await RESTBuilder<User>(url: "https://api.example.com/me", method: .post)
	///     .execute(body: ["name": "Ana"])
	/// ```
	///
	/// - Important: Set it to `nil` to discard pending data that no request has consumed yet.
	static var dataToAppend: [String : Any]? {
		get { pendingDataToAppend.wrappedValue }
		set { pendingDataToAppend.wrappedValue = newValue }
	}
	
	/// Merges the pending ``dataToAppend`` into this data when it's a JSON object, and returns the merged JSON.
	///
	/// The pending values replace the body's values for matching keys. The pending data is taken and cleared
	/// atomically, so concurrent callers never merge it twice.
	///
	/// - Returns: The merged JSON. If there is no pending data, this data isn't a JSON object, or the merged JSON can't
	///   be serialized, the original data is returned. When this data isn't a JSON object, the pending data is kept.
	/// - Complexity: O(n + p), where n is the size of this data and p is the size of the pending dictionary.
	/// - Important: The pending data is cleared before the merged JSON is serialized. If serialization fails, the pending
	///   data is lost and the original data is returned.
	func appendDataIfNeeded() -> Data {
		guard
			Self.dataToAppend != nil,
			let jsonDict = try? JSONSerialization.jsonObject(with: self) as? [String : Any],
			let data = Self.pendingDataToAppend.mutate({ pending -> [String : Any]? in
				defer { pending = nil }
				return pending
			})
		else { return self }
		
		return (try? JSONSerialization.data(withJSONObject: jsonDict + data)) ?? self
	}
}

// MARK: - Type -

/// A typed request builder that sends a URL with an HTTP method, encodes the body as JSON, and decodes the response into `T`.
///
/// Use `RESTBuilder` when the response is a `Codable` model and every request in the app should share the same date
/// format, status-code rules, authenticator, and logging. A builder stores only a URL and a method, so you can keep it,
/// reuse it, and share it across threads. For a request that needs custom parsing, use `URLRequest` together with
/// ``RESTAuthenticator/session`` directly.
///
/// ```text
/// RESTBuilder<T>(url:method:)
///      │
///      ├─ execute(body:) ─► Data as is / Encodable as JSON
///      │                      ├─ GET   ─► query items (URL.appendedQuery)
///      │                      └─ other ─► httpBody
///      │                    + Data.dataToAppend merged into JSON objects
///      ▼
/// RESTAuthenticator.session ─► dataTask / uploadTask
///      │
///      ├─ status 200..<400 ─► JSONDecoder.standard ─► Response<T> (success)
///      └─ other status     ─► RESTError.unkown(body) ─► Response<T> (failure)
/// ```
///
/// ## Usage
///
/// ```swift
/// struct User: Codable {
///     let id: Int
///     let name: String
/// }
///
/// struct NewUser: Codable {
///     let name: String
/// }
///
/// func loadUsers() async throws -> [User] {
///     let (users, _) = try await RESTBuilder<[User]>(url: "https://api.example.com/users").execute()
///     return users
/// }
///
/// func createUser(named name: String) async throws -> User {
///     let builder = RESTBuilder<User>(url: "https://api.example.com/users", method: .post)
///     let (user, _) = try await builder.execute(body: NewUser(name: name))
///     return user
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `execute` parses the URL string with `URL(string:)` only when a request runs, not when the builder is created.
/// 2. A `Data` body is sent as is. Any other `Encodable` body is encoded with `JSONEncoder.standard`.
/// 3. For `GET`, the JSON object becomes query items. For other methods, the JSON becomes the HTTP body.
/// 4. A JSON object body is merged with the pending `Data.dataToAppend` before it's sent.
/// 5. The headers replace the request's header fields completely.
/// 6. The request runs on ``RESTAuthenticator/session``: a data task for `execute` and an upload task for `upload`.
/// 7. A status in `200..<400` is decoded with `JSONDecoder.standard` into `T`, or delivered as `Data` when `T` is `Data`.
///    Any other status fails with ``RESTError``.
///
/// ## Thread safety
///
/// The builder stores only `let` properties, so it's immutable and safe to share. Its methods can be called from any thread.
/// Completion blocks run on a background queue that URLSession owns, not on the main thread, so use ``asyncResponse(_:)``
/// or `asyncMain` before you update UI. `Data.dataToAppend` is guarded by a lock, and each value is consumed at most once.
/// ``RESTAuthenticator/session`` is created once under a lock, and cookies are synced after each response on that same
/// background queue.
///
/// ## Performance
///
/// No benchmark in the 2.1.1 M4 Pro baseline measures `RESTBuilder` end to end, so no request timing is quoted here.
/// The local work per call is one `URL` parse, one JSON encode for a body that isn't `Data`, one JSON decode for a `T`
/// other than `Data`, and one lock per callback of the async bridge. The baseline measures that lock at 6–7 ns
/// (`ThreadSafe` read and mutate). Logging is lazy, so message strings are built only when the logger level needs them.
/// At the default debug level, `Logger.global` also saves every request and response to the log file, which adds a JSON
/// encode and a file append per call on the log queue.
///
/// - Complexity: O(b + r), where b is the request body size and r is the response body size.
/// - Important: A body that can't be encoded is dropped without an error, and the request is sent without it.
///   A status outside `200..<400` fails with ``RESTError/unkown(_:)`` carrying the response body.
/// - SeeAlso: ``RESTAuthenticator``, ``RESTError``, ``Response``, ``Headers``, `Data.dataToAppend`, `URL.appendedQuery(data:)`, ``asyncResponse(_:)``.
public struct RESTBuilder<T> where T : Codable {
	
// MARK: - Properties
	
	/// The absolute URL string that the request is sent to. It's parsed each time a request runs.
	public let url: String
	
	/// The HTTP method used by every request that this builder runs.
	public let method: HTTPMethod

// MARK: - Constructors
	
	/// Creates a builder for a URL and an HTTP method.
	///
	/// The URL string isn't validated here. It's parsed when a request runs, and a string that `URL(string:)` can't parse
	/// falls back to an empty file URL, which never reaches a server.
	///
	/// - Parameters:
	///   - url: The absolute URL string of the request, such as `https://api.example.com/users`.
	///   - method: The HTTP method to be used. The default value is `.get`.
	/// - Complexity: O(1).
	public init(url: String, method: HTTPMethod = .get) {
		self.url = url
		self.method = method
	}
	
// MARK: - Protected Methods
	
	private func buildRequest() -> URLRequest {
		let validURL = URL(string: url) ?? URL(fileURLWithPath: "")
		var request = URLRequest(url: validURL)
		request.httpMethod = method.rawValue
		return request
	}
	
// MARK: - Exposed Methods
	
	/// Builds and runs the request with a body. A `Data` body is sent as raw bytes; any other `Encodable` value is sent as JSON.
	///
	/// For ``HTTPMethod/get``, the JSON object becomes query items instead of an HTTP body.
	///
	/// - Parameters:
	///   - body: The body to send. A `Data` value is sent unchanged, and any other `Encodable` value is encoded with `JSONEncoder.standard`.
	///   - headers: The headers for the request. They replace the request's header fields, and the builder doesn't add any.
	///   - completion: Receives the decoded value, or the raw bytes when `T` is `Data`, and the `URLResponse`. Pass `nil` to ignore the result.
	/// - Complexity: O(b + r), where b is the body size and r is the response size.
	/// - Important: If the body can't be encoded, the request is sent without a body and no error is reported.
	public func execute<U : Codable>(body: U, headers: Headers = [:], then completion: Response<T>?) {
		
		var request = buildRequest()
		let data = (body as? Data) ?? (try? JSONEncoder.standard.encode(body))
		
		if method == .get {
			request.url = request.url?.appendedQuery(data: data?.appendDataIfNeeded())
		} else {
			request.httpBody = data?.appendDataIfNeeded()
		}
		
		request.allHTTPHeaderFields = headers
		
		if let dataCompletion = completion as? Response<Data> {
			request.mapDataResponse(to: dataCompletion)
		} else {
			request.mapJSONResponse(to: completion)
		}
	}
	
	/// Builds and runs the request without a body.
	///
	/// Pending data from `Data.dataToAppend` isn't merged, because this request has no body.
	///
	/// - Parameters:
	///   - headers: The headers for the request. They replace the request's header fields, and the builder doesn't add any.
	///   - completion: Receives the decoded value, or the raw bytes when `T` is `Data`, and the `URLResponse`. Pass `nil` to ignore the result.
	/// - Complexity: O(r), where r is the response body size.
	public func execute(headers: Headers = [:], then completion: Response<T>?) {
		var request = buildRequest()
		request.allHTTPHeaderFields = headers
		
		if let dataCompletion = completion as? Response<Data> {
			request.mapDataResponse(to: dataCompletion)
		} else {
			request.mapJSONResponse(to: completion)
		}
	}
	
	/// Uploads raw data with the builder's URL and method, and reports the response body.
	///
	/// The data is sent with an upload task, and the request's own body isn't used. Statuses outside `200..<400` fail with
	/// ``RESTError/unkown(_:)`` carrying the response body. Pending data from `Data.dataToAppend` isn't merged.
	///
	/// - Parameters:
	///   - data: The bytes to upload.
	///   - headers: The headers for the request. They replace the request's header fields, and the builder doesn't add any.
	///   - completion: Receives the response body, which is `nil` when the server sends none, and the `URLResponse`. Pass `nil` to ignore the result.
	/// - Complexity: O(d + r), where d is the upload size and r is the response body size.
	public func upload(data: Data, headers: Headers = [:], then completion: Response<Data?>?) {
		var request = buildRequest()
		request.allHTTPHeaderFields = headers
		request.mapUpload(data: data, to: completion)
	}
}

// MARK: - Extension - RESTBuilder Async

/// The `async` forms of ``RESTBuilder/execute(body:headers:then:)``, ``RESTBuilder/execute(headers:then:)``, and ``RESTBuilder/upload(data:headers:then:)``.
///
/// Each `execute` returns the decoded value with its `URLResponse`, and `upload` returns the response bytes. Each one throws instead of calling a completion closure.
public extension RESTBuilder {
	
	/// Builds and runs the request with a body, and waits for the result.
	///
	/// It bridges ``execute(body:headers:then:)``, so both forms share the same behavior.
	///
	/// - Parameters:
	///   - body: The body to send. A `Data` value is sent unchanged, and any other `Encodable` value is encoded as JSON.
	///   - headers: The headers for the request. They replace the request's header fields, and the builder doesn't add any.
	/// - Returns: The decoded value, or the raw bytes when `T` is `Data`, and the `URLResponse`, if one was received.
	/// - Throws: The failure delivered by the request, such as a ``RESTError``.
	func execute<U : Codable>(body: U, headers: Headers = [:]) async throws -> (T, URLResponse?) {
		try await withURLResponse { execute(body: body, headers: headers, then: $0) }
	}
	
	/// Builds and runs the request without a body, and waits for the result.
	///
	/// It bridges ``execute(headers:then:)``, so both forms share the same behavior.
	///
	/// - Parameter headers: The headers for the request. They replace the request's header fields, and the builder doesn't add any.
	/// - Returns: The decoded value, or the raw bytes when `T` is `Data`, and the `URLResponse`, if one was received.
	/// - Throws: The failure delivered by the request, such as a ``RESTError``.
	func execute(headers: Headers = [:]) async throws -> (T, URLResponse?) {
		try await withURLResponse { execute(headers: headers, then: $0) }
	}
	
	/// Uploads raw data with the builder's URL and method, and waits for the response body.
	///
	/// It bridges ``upload(data:headers:then:)``, so both forms share the same behavior.
	///
	/// - Parameters:
	///   - data: The bytes to upload.
	///   - headers: The headers for the request. They replace the request's header fields, and the builder doesn't add any.
	/// - Returns: The response body, or `nil` when the server sends none.
	/// - Throws: The transport error, or a ``RESTError`` for a status outside `200..<400`.
	func upload(data: Data, headers: Headers = [:]) async throws -> Data? {
		try await withResponse { upload(data: data, headers: headers, then: $0) }
	}
}
