//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

/// The completion block of a REST request. It receives the result and the `URLResponse`, when one arrived.
///
/// Fusion calls it on a background queue that URLSession owns, not on the main thread. Wrap it with ``asyncResponse(_:)``
/// to deliver the result on the main queue before you update UI.
public typealias Response<T> = (Result<T, Error>, URLResponse?) -> Void

/// A dictionary of HTTP header fields, keyed by field name.
public typealias Headers = [String : String]

/// Runs a block on the main thread, waiting for it to finish when the caller is on another thread.
///
/// On the main thread the block runs immediately. From any other thread, the caller blocks until the block has run on the main queue.
///
/// - Parameter callback: The work to run on the main thread.
/// - Complexity: O(1) plus the cost of the block.
/// - Important: Don't call it from a background thread while the main thread waits for that thread. Both would wait forever.
@inlinable public func syncMain(_ callback: @escaping () -> Void) {
	guard !Thread.isMainThread else { return callback() }
	DispatchQueue.main.sync { callback() }
}

/// Schedules a block on the main queue and returns immediately.
///
/// The block always runs asynchronously, even when it's called from the main thread.
///
/// - Parameter callback: The work to run on the main queue.
/// - Complexity: O(1) to schedule.
@inlinable public func asyncMain(_ callback: @escaping () -> Void) {
	DispatchQueue.main.async { callback() }
}

/// Schedules a block on the main queue after a delay, and returns immediately.
///
/// - Parameters:
///   - after: The delay in seconds before the block is scheduled.
///   - callback: The work to run on the main queue.
/// - Complexity: O(1) to schedule.
@inlinable public func asyncMain(after: Double, _ callback: @escaping () -> Void) {
	DispatchQueue.main.asyncAfter(deadline: .now() + after) { callback() }
}

/// Schedules a block on a global queue with the given quality of service, and returns immediately.
///
/// - Parameters:
///   - qos: The quality of service of the global queue. The default is `.default`.
///   - callback: The work to run in the background.
/// - Complexity: O(1) to schedule.
@inlinable public func asyncGlobal(qos: DispatchQoS.QoSClass = .default, callback: @escaping () -> Void) {
	DispatchQueue.global(qos: qos).async { callback() }
}

/// Wraps an optional ``Response`` so that its result is delivered on the main queue.
///
/// Use it when the completion updates UI, because REST completions run on a background queue. If `callback` is `nil`,
/// the wrapper does nothing.
///
/// - Parameter callback: The completion to call on the main queue.
/// - Returns: A non-optional ``Response`` that hops to the main queue and forwards the result to `callback`.
/// - Complexity: O(1) per result.
@inlinable public func asyncResponse<T>(_ callback: Response<T>?) -> Response<T> {
	{ result, response in asyncMain { callback?(result, response) } }
}

/// Bridges any API based on a ``Response`` completion into `async throws`, returning the value and the `URLResponse`.
/// The completion API remains the single source of truth, the bridge only awaits its first callback.
///
/// ```swift
/// let (user, response) = try await withURLResponse { UserService.fetch(completion: $0) }
/// ```
///
/// - Parameter body: A closure that starts the completion based work, forwarding the given completion.
/// - Returns: The successful value and the associated `URLResponse`.
/// - Throws: The failure delivered by the completion.
/// - Complexity: O(1) per callback, plus one lock.
/// - Important: Only the first callback resumes the task, and later callbacks are ignored. If the completion is never called, the awaiting task never resumes.
public func withURLResponse<T>(_ body: (@escaping Response<T>) -> Void) async throws -> (T, URLResponse?) {
	let resumed = ThreadSafe(wrappedValue: false)
	return try await withCheckedThrowingContinuation { continuation in
		body { result, response in
			let isFirst = resumed.mutate { done -> Bool in
				defer { done = true }
				return !done
			}
			guard isFirst else { return }
			continuation.resume(with: result.map { ($0, response) })
		}
	}
}

/// Bridges any API based on a ``Response`` completion into `async throws`.
/// The completion API remains the single source of truth, the bridge only awaits its first callback.
///
/// ```swift
/// public static func fetch() async throws -> User {
///     try await withResponse { fetch(completion: $0) }
/// }
/// ```
///
/// - Parameter body: A closure that starts the completion based work, forwarding the given completion.
/// - Returns: The successful value.
/// - Throws: The failure delivered by the completion.
/// - Complexity: O(1) per callback, plus one lock.
/// - Important: Only the first callback resumes the task, and later callbacks are ignored. If the completion is never called, the awaiting task never resumes.
public func withResponse<T>(_ body: (@escaping Response<T>) -> Void) async throws -> T {
	try await withURLResponse(body).0
}

/// The HTTP method of a request, which tells the server what to do with the target resource.
///
/// ``RESTBuilder`` writes the case's raw value as the method of the request line. Pick the case that matches the operation: `get` to read,
/// `post` to create, `put` to replace, `patch` to change part of a resource, and `delete` to remove it. Passing a case, rather than a string,
/// makes a typo a compile error. Only these five methods are available, so use `URLRequest` directly for `HEAD` or `OPTIONS`.
///
/// ```text
/// HTTPMethod (raw value, such as "GET")
///        │
///        ▼
/// URLRequest.httpMethod
///        │
///        ├─ .get ─────► body appended to the URL as query items
///        │
///        └─ other ────► body sent as the HTTP body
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
/// let fetchUsers = RESTBuilder<[User]>(url: "https://api.example.com/users", method: .get)
/// let createUser = RESTBuilder<User>(url: "https://api.example.com/users", method: .post)
/// ```
///
/// ## Behind the scenes
///
/// 1. The enum has a `String` raw type, so each case maps to its method name, such as `"PATCH"`.
/// 2. ``RESTBuilder`` assigns the raw value to `URLRequest.httpMethod` when it builds the request.
/// 3. Only `get` changes where the body goes: its encoded body becomes query items on the URL, and the other cases send it in the HTTP body.
///
/// ## Thread safety
///
/// The enum is an immutable value type with no stored state, so any thread can read or share a case.
///
/// ## Performance
///
/// A case has no associated values, so copying one is cheap. `rawValue` returns a constant string. No baseline measures this type.
///
/// - Complexity: O(1) for `rawValue` and for comparing two cases.
/// - Important: Only five methods exist. Build a `URLRequest` yourself for other methods such as `HEAD` or `OPTIONS`.
/// - SeeAlso: ``RESTBuilder``, ``RESTBuilder/init(url:method:)``.
public enum HTTPMethod : String {
	
	/// The `GET` method, used to read a resource. For ``RESTBuilder``, a body is sent as query items instead.
	case get = "GET"
	
	/// The `POST` method, used to create a resource or submit data.
	case post = "POST"
	
	/// The `PUT` method, used to replace a resource.
	case put = "PUT"
	
	/// The `PATCH` method, used to change part of a resource.
	case patch = "PATCH"
	
	/// The `DELETE` method, used to remove a resource.
	case delete = "DELETE"
}

/// Header shortcuts for the ``Headers`` dictionary.
public extension Headers {
	
	/// A header that marks a request as internal, which skips Fusion's request and response logging for it.
	///
	/// Pass it as the `headers` argument of a ``RESTBuilder`` call, for example `execute(headers: .sr)`.
	static var sr: Headers { ["sr": "1"] }
}

/// The error that a REST request reports when the server's response is a failure.
///
/// ``RESTBuilder`` treats a status outside `200..<400` as a failure, and so is a body that can't be decoded into the expected type.
/// The error carries the response body, so you can decode it into your own error model. Choose it over a custom error type when every
/// REST call should report failures the same way. Transport errors, such as a lost connection, stay separate.
///
/// ```text
/// Response
///    │
///    ├─ status 200..<400 and body decodes ──► .success(T)
///    │
///    └─ otherwise ──► RESTError.unkown(body or nil) ──► .failure
/// ```
///
/// ## Usage
///
/// Read the body of a failed request as your own `Codable` type with `Result.error()`:
///
/// ```swift
/// struct APIError: Codable {
///     let message: String
/// }
///
/// func errorMessage(for result: Result<User, Error>) -> String? {
///     let apiError: APIError? = result.error()
///     return apiError?.message
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. The enum has one case, `unkown`, whose associated value is the optional response body (`Data?`).
/// 2. ``RESTBuilder`` creates `.unkown(body)` for a status outside `200..<400`, and `.unkown(nil)` when the body doesn't decode or no data arrives.
/// 3. `Result.error()` decodes the carried body as a `Codable` type, so the server's error model is read on demand.
///
/// ## Thread safety
///
/// The error is an immutable value type, so it can be passed between threads without a lock.
///
/// ## Performance
///
/// Creating the error is cheap. Reading the body with `Result.error()` decodes JSON, so its cost grows with the size of the body.
/// No baseline measures this type.
///
/// - Complexity: O(1) to create the error. Decoding the body costs O(b), where b is the body size.
/// - Important: Transport errors, such as a lost connection, are delivered as their own `Error`, not as `RESTError`.
/// - Important: The case is spelled `unkown` in the public API. Match that spelling exactly when you pattern match.
/// - SeeAlso: ``RESTBuilder``, ``HTTPMethod``.
public enum RESTError : Error {
	
	/// The request failed. The associated value is the response body, or `nil` when there's no body.
	///
	/// The body is present when the status is outside `200..<400`. It's `nil` when the body can't be decoded into the expected type,
	/// or when no data arrived.
	case unkown(Data?)
}

/// Helpers for checking a `Result` and for mapping its success value.
public extension Result {
	
	/// A Boolean value that's `true` when the result is `.success`.
	var isSuccess: Bool {
		switch self {
		case .success: return true
		case .failure: return false
		}
	}
	
	/// Returns the failure cast to a given type. When `T` is `Codable` and the failure is a ``RESTError`` with a body,
	/// the body is decoded as `T` instead.
	///
	/// - Returns: The failure as `T`, or the decoded body. Returns `nil` when the result is a success, when the cast fails,
	///   or when the body can't be decoded. A decoding failure is also logged.
	/// - Complexity: O(b), where b is the size of the body, when the body is decoded.
	func error<T>() -> T? {
		guard case let .failure(error) = self else { return nil }

		guard
			let codableType = T.self as? Codable.Type,
			let apiError = error as? RESTError,
			case let .unkown(data) = apiError,
			let validData = data
		else { return error as? T }
		
		return codableType.load(data: validData) as? T
	}
	
	/// Maps the success value to a non-optional value. A `nil` from the transform becomes a failure, and a failure passes through unchanged.
	///
	/// Use it to unwrap a key path or a property inside a successful response.
	///
	/// - Parameter transform: The transformation closure. Returning `nil` produces `RESTError.unkown(nil)`.
	/// - Returns: The transformed success, a `RESTError.unkown(nil)` failure when the transform returns `nil`, or the original failure.
	/// - Complexity: O(1), plus the cost of the transform.
	@inlinable func mapAndUnwrap<T>(_ transform: (Success) -> T?) -> Result<T, Error> {
		switch self {
		case .success(let value):
			guard let unwrapped = transform(value) else { return .failure(RESTError.unkown(nil)) }
			return .success(unwrapped)
		case .failure(let error):
			return .failure(error)
		}
	}
}

/// Helpers that read the HTTP status code and headers of a response.
public extension URLResponse {
	
	/// The response as an `HTTPURLResponse`, or `nil` when it isn't an HTTP response.
	var http: HTTPURLResponse? { self as? HTTPURLResponse }
	
	/// The HTTP status code, or `0` when there is no HTTP response.
	var httpStatusCode: Int { http?.statusCode ?? 0 }
	
	/// The response header fields as a dictionary. It's empty when there is no HTTP response, or when the fields can't all be read as `String` values.
	var httpHeaders: Headers { (http?.allHeaderFields as? Headers) ?? [:] }
}

// MARK: - Extension - URLRequest Logs

private extension URLRequest {
	
	var id: String { "\(httpMethod ?? "") \(urlString)" }
	
	var hasLog: Bool { allHTTPHeaderFields?.keys.contains("sr") != true }
		
	var fullRequest: String {
		let headers = allHTTPHeaderFields?.description ?? ""
		guard let data = httpBody else { return headers }
		return [headers, .init(data: data, encoding: .utf8) ?? ""].joined(separator: "\n")
	}
	
	func debugLogRequest() {
		guard hasLog else { return }
		Logger.global.log(basic: "=== 🚀 REQUEST === \(id)", full: fullRequest)
	}
	
	func debugLog(response: URLResponse?, data: Data, seconds: TimeInterval) {
		guard hasLog else { return }
		let code = response?.httpStatusCode ?? 0
		let icon = code >= 200 && code < 400 ? "📥" : "📥‼️"
		let time = Int(seconds * 1000)
		
		if Logger.global == .full {
			let header = code >= 200 && code < 400 ? "📦" : "📦‼️"
			Logger.global.log(basic: "=== \(header) HEADERS === \(id)", full: response?.description)
		}
		
		Logger.global.log(basic: "=== \(icon) RESPONSE === \(id) (\(code)) - \(data.byteCount) - \(time)ms", full: String(data: data, encoding: .utf8))
	}
	
	func debugLog(error: Error) {
		guard hasLog else { return }
		Logger.global.log(basic: "=== ❌ ERROR === \(id) \(error)")
	}
}

// MARK: - Extension - URLRequest REST Tasks

/// Helpers that log, map, and send REST requests through ``RESTAuthenticator/session``.
public extension URLRequest {
	
	/// The current time as a `CFAbsoluteTime`: seconds since the Core Foundation reference date, January 1, 2001 UTC.
	///
	/// Subtract two values to measure elapsed time.
	var currentTime: TimeInterval { CFAbsoluteTimeGetCurrent() }

	/// The absolute string of the request's URL, or an empty string when the URL is `nil`.
	var urlString: String { url?.absoluteString ?? "" }
	
	private func responseResult(_ code: Int, _ data: Data) -> Result<Data, Error> {
		switch code {
		case 200..<400:
			return .success(data)
		default:
			return .failure(RESTError.unkown(data))
		}
	}

	/// Runs the request on ``RESTAuthenticator/session`` and delivers the raw response bytes to a completion.
	///
	/// The request and the response are logged through `Logger.global`, unless the request has the `Headers.sr` header.
	/// A status in `200..<400` succeeds with the body. Any other status fails with ``RESTError/unkown(_:)`` carrying the body.
	/// When no data arrives, a transport error is delivered as is, or `RESTError.unkown(nil)` when there's no error either.
	/// After every response, the app-group cookies are copied into `HTTPCookieStorage.shared`.
	///
	/// - Parameter completion: Receives the result and the `URLResponse`. It runs on a background queue that URLSession owns.
	/// - Complexity: O(r), where r is the response body size.
	func mapDataResponse(to completion: Response<Data>?) {
		debugLogRequest()
		let time = currentTime
		
		RESTAuthenticator.session.dataTask(with: self) { (data, response, error) in
			let result: Result<Data, Error>
			let elapsed = currentTime - time
			let statusCode = response?.httpStatusCode ?? 0
			
			if let validData = data {
				self.debugLog(response: response, data: validData, seconds: elapsed)
				result = responseResult(statusCode, validData)
			} else {
				let fail = error ?? RESTError.unkown(nil)
				self.debugLog(error: fail)
				result = .failure(fail)
			}
			
			HTTPCookieStorage.appGroup.sync()
			completion?(result, response)
		}.resume()
	}

	/// Runs ``mapDataResponse(to:)`` and decodes a successful body into `T` with `JSONDecoder.standard`.
	///
	/// A body that fails to decode is delivered as `RESTError.unkown(nil)`, and the decoding error is logged.
	/// Failures from the request itself pass through unchanged.
	///
	/// - Parameter completion: Receives the decoded value or the failure, and the `URLResponse`.
	/// - Complexity: O(r) to read a body of r bytes, plus the cost of decoding `T`.
	func mapJSONResponse<T: Codable>(to completion: Response<T>?) {
		mapDataResponse { result, response in
			switch result {
			case .failure(let error):
				completion?(.failure(error), response)
			case .success(let data):
				do {
					let result = try JSONDecoder.standard.decode(T.self, from: data)
					completion?(.success(result), response)
				} catch {
					self.debugLog(error: error)
					completion?(.failure(RESTError.unkown(nil)), response)
				}
			}
		}
	}

	/// Uploads the data with ``RESTAuthenticator/session`` and reports the response.
	///
	/// The request's own body is ignored, and `data` is sent instead. Transport errors are delivered as is.
	/// Statuses outside `200..<400` are delivered as ``RESTError/unkown(_:)`` carrying the response body.
	/// On success, the result holds the response body, which can be `nil`.
	///
	/// - Parameters:
	///   - data: The data to upload.
	///   - completion: Receives the result and the `URLResponse`. It runs on a background queue that URLSession owns.
	/// - Complexity: O(d + r), where d is the upload size and r is the response body size.
	func mapUpload(data: Data, to completion: Response<Data?>?) {
		debugLogRequest()
		let time = currentTime
		
		RESTAuthenticator.session.uploadTask(with: self, from: data) { (data, response, error) in
			let elapsed = currentTime - time
			let result: Result<Data?, Error>
			
			if let validError = error {
				self.debugLog(error: validError)
				result = .failure(validError)
			} else {
				let body = data ?? Data()
				self.debugLog(response: response, data: body, seconds: elapsed)
				result = responseResult(response?.httpStatusCode ?? 0, body).map { _ in data }
			}
			
			HTTPCookieStorage.appGroup.sync()
			completion?(result, response)
		}.resume()
	}
}
