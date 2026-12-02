//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

// MARK: - Type -

/// The shared URLSession delegate that decides which servers to trust, and owns the session used by every REST request.
///
/// ``session`` is the one `URLSession` that ``RESTBuilder`` and the `URLRequest` helpers use, and the class is its delegate.
/// With no ``hashKeys``, the system's default trust evaluation applies. With hash keys, the server must present a certificate
/// whose RSA 2048 public key hashes to one of them, or the connection is cancelled. Choose it when the whole app needs one
/// configuration and optional certificate pinning, instead of a session per request.
///
/// ```text
/// RESTBuilder / URLRequest helpers
///        │
///        ▼
/// RESTAuthenticator.session (URLSession, delegate: shared)
///        │
///        ▼ server trust challenge
/// urlSession(_:didReceive:completionHandler:)
///        │
///        ├─ hashKeys empty ───────────────────► default system handling
///        │
///        └─ hashKeys set ─► trust valid and leaf key hash in hashKeys ─► use credential
///                                  │
///                                  └─ otherwise ─► cancel
/// ```
///
/// ## Usage
///
/// ```swift
/// func configureNetworking(pinnedKeyHashes: [String]) {
///     RESTAuthenticator.shared.hashKeys = pinnedKeyHashes
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. ``session`` is created on first access, with a default configuration, a 30-second request timeout, no URL cache,
///    and the app-group cookie storage.
/// 2. Creating the session deletes every cookie in the app-group storage, then calls `sync(to:)` with `HTTPCookieStorage.shared`. The app-group storage is empty at that point, so `HTTPCookieStorage.shared` is cleared too.
/// 3. On a server trust challenge with pins, the code evaluates the trust with `SecTrustEvaluateWithError`, takes the leaf
///    certificate, and reads its public key.
/// 4. The key bytes are hashed with SHA-256 after the RSA 2048 ASN.1 header, and the digest is base64-encoded.
/// 5. A digest that's in ``hashKeys`` uses the credential. Any other result cancels the challenge. A challenge that isn't a
///    server trust challenge is cancelled, and a key that can't be read falls back to default handling.
///
/// ## Thread safety
///
/// ``session`` is guarded by a lock. The first access creates it once, and assignments replace it under the same lock.
/// ``hashKeys`` is a plain stored property with no lock, so set it once at launch, before the first request. Changing it
/// while challenges are handled is a data race. The delegate methods run on the serial operation queue that URLSession
/// creates, because the session is created without a delegate queue. ``shared`` is a `static let`, so its creation is thread-safe.
///
/// ## Performance
///
/// The baseline has no benchmark for the authenticator. Pinning hashes the leaf public key once per challenge. For scale, the
/// 2.1.1 M4 Pro baseline hashes 1 KB with `Data.sha256()` in 594 ns on macOS (`testSHA256OfOneKilobyte`). Each access to
/// ``session`` takes the lock once, and the README measures a `ThreadSafe` read or mutate at 6–7 ns. Creating the session is
/// one-time work that also touches the app-group cookie storage.
///
/// - Complexity: O(h) per challenge, where h is the number of ``hashKeys``, plus one SHA-256 over the leaf public key.
/// - Important: The digest always prefixes the RSA 2048 header, so pins only work for RSA 2048 keys. Other key types don't
///   match them and are cancelled while pinning is on.
/// - Important: Assigning ``session`` replaces it for later calls. Tasks already started on the old session keep running.
/// - SeeAlso: ``RESTBuilder``, ``Headers``, `Data.sha256(header:)`.
public class RESTAuthenticator : NSObject, URLSessionDelegate {
	
	/// The base64-encoded SHA-256 digests of the server public keys that are accepted. An empty array turns pinning off.
	///
	/// Each digest is the SHA-256 of the RSA 2048 header followed by the leaf certificate's public key, base64-encoded.
	///
	/// - Important: Set it once at launch, before the first request. It's read on the session's delegate queue without a lock.
	public var hashKeys: [String] = []
	
	/// The shared authenticator. It's the delegate of ``session``, so changing ``hashKeys`` on it affects every request.
	public static let shared: RESTAuthenticator = RESTAuthenticator()
	
	private static let sessionStorage = ThreadSafe<URLSession?>(wrappedValue: nil)
	
	/// The `URLSession` used by every REST request. It's created on first access.
	///
	/// Creation deletes the cookies in the app-group storage, sets the cookie policy and a 30-second request timeout,
	/// and disables the URL cache. Assigning a new session replaces the one that later reads return. Tasks that already
	/// run on the previous session are not cancelled.
	///
	/// - Important: Creating the session deletes all cookies in the app-group storage and in `HTTPCookieStorage.shared`.
	public static var session: URLSession {
		get {
			sessionStorage.mutate { session in
				if let session { return session }
				let newSession = makeSession()
				session = newSession
				return newSession
			}
		}
		set { sessionStorage.wrappedValue = newValue }
	}
	
	private static func makeSession() -> URLSession {
		let storage = HTTPCookieStorage.appGroup
		let config = URLSessionConfiguration.default
		
		storage.deleteAll()
		storage.sync(to: .shared)
		storage.cookieAcceptPolicy = .always
		config.urlCache = nil
		config.requestCachePolicy = .reloadIgnoringLocalCacheData
		config.httpCookieStorage = storage
		config.timeoutIntervalForRequest = 30
		config.sharedContainerIdentifier = Bundle.appGroup
		
		return .init(configuration: config, delegate: RESTAuthenticator.shared, delegateQueue: nil)
	}
	
	/// Decides how to answer a server trust challenge, enforcing the ``hashKeys`` pins when they're set.
	///
	/// With no pins, the system's default handling runs. With pins, the connection continues only when the leaf certificate
	/// chain evaluates and its public key digest is in ``hashKeys``. Other challenges and mismatches are cancelled. If the
	/// public key can't be read, the default handling runs.
	///
	/// - Parameters:
	///   - session: The session that received the challenge.
	///   - challenge: The authentication challenge to answer.
	///   - completionHandler: Receives the disposition and the credential to use, if any.
	/// - Complexity: O(h) for h pins, plus one SHA-256 over the leaf public key.
	public func urlSession(_ session: URLSession,
						   didReceive challenge: URLAuthenticationChallenge,
						   completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
		guard !hashKeys.isEmpty else {
			completionHandler(.performDefaultHandling, nil)
			return
		}
		
		guard
			challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
			let serverTrust = challenge.protectionSpace.serverTrust
		else {
			completionHandler(.cancelAuthenticationChallenge, nil)
			return
		}
		
		var secresult: CFError?
		let status = SecTrustEvaluateWithError(serverTrust, &secresult)
		let certificate = (SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate])?.first
		
		if status, let validCert = certificate {
			
			guard
				let publicKey = SecCertificateCopyKey(validCert),
				let publicKeyData: NSData = SecKeyCopyExternalRepresentation(publicKey, nil)
			else {
				completionHandler(.performDefaultHandling, nil)
				return
			}
			
			let rsa2048Asn1Header:[UInt8] = [
				0x30, 0x82, 0x01, 0x22, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
				0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00, 0x03, 0x82, 0x01, 0x0f, 0x00
			]
			
			let hex = (publicKeyData as Data).sha256(header: rsa2048Asn1Header)
			let keyHash = Data(hex).base64EncodedString()
			
			if hashKeys.contains(keyHash) {
				completionHandler(.useCredential, .init(trust: serverTrust))
				return
			}
		}
		
		completionHandler(.cancelAuthenticationChallenge, nil)
	}
}
