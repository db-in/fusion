//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation

// MARK: - Definitions -

/// The properties of a cookie, keyed by `HTTPCookiePropertyKey`, such as `.name`, `.value`, `.domain`, and `.path`.
///
/// Pass it to `HTTPCookieStorage.addCookie(_:)` or `HTTPCookie.merged(with:)`. The keys are the ones that `HTTPCookie(properties:)` accepts.
public typealias HTTPCookieInfo = [HTTPCookiePropertyKey : Any]

// MARK: - Extension - HTTPCookie

/// Helpers that build a new cookie from an existing cookie and a set of property overrides.
public extension HTTPCookie {
	
	private var allProperties: HTTPCookieInfo { properties ?? [:] }
	
	/// Returns a new cookie with the given properties applied on top of the receiver's properties.
	///
	/// A key in `newProperties` replaces the matching property of the receiver. The receiver itself is not changed.
	///
	/// ```swift
	/// let renewed = cookie.merged(with: [.expires: Date().addingTimeInterval(3600)])
	/// ```
	///
	/// - Parameter newProperties: The properties to apply. They win over the receiver's values for the same keys.
	/// - Returns: The merged cookie, or the receiver when the merged properties don't form a valid cookie.
	/// - Complexity: O(p + q), where p is the number of properties on the receiver and q is the number of `newProperties`.
	func merged(with newProperties: HTTPCookieInfo) -> Self {
		return Self.init(properties: allProperties + newProperties) ?? self
	}
}

// MARK: - Extension - HTTPCookieStorage

/// Helpers for the app group cookie storage, and for writing, replacing, and copying cookies.
public extension HTTPCookieStorage {
	
	/// The cookie storage of the app group, which is the storage ``RESTAuthenticator`` uses for its session.
	///
	/// Each access returns `sharedCookieStorage(forGroupContainerIdentifier:)` for `Bundle.appGroup`. Cookies written here are visible to every process in the group.
	static var appGroup: HTTPCookieStorage { .sharedCookieStorage(forGroupContainerIdentifier: Bundle.appGroup) }
	
	/// A Boolean that shows whether the storage holds at least one cookie.
	///
	/// - Complexity: Reads the full `cookies` array, so the cost grows with the number of stored cookies.
	var hasCookies: Bool { cookies?.isEmpty == false }
	
	/// Stores a cookie built from the properties, or merges the properties into the first stored cookie.
	///
	/// When the storage is empty, the cookie is created from `info`. If `info` doesn't form a valid cookie, an empty `HTTPCookie` is stored instead.
	/// When cookies already exist, only the first one is merged with `info` and written back. The other cookies are not changed.
	///
	/// ```swift
	/// HTTPCookieStorage.appGroup.addCookie([.name: "session", .value: "abc", .domain: "example.com", .path: "/"])
	/// ```
	///
	/// - Parameter info: The cookie properties to store or merge.
	/// - Complexity: O(n + p), where n is the number of stored cookies and p is the number of properties in `info`.
	/// - Important: Writing uses `setCookie`, which replaces a stored cookie that has the same name, domain, and path.
	func addCookie(_ info: HTTPCookieInfo) {
		guard let first = cookies?.first else {
			setCookie(.init(properties: info) ?? .init())
			return
		}
		setCookie(first.merged(with: info))
	}
	
	/// Replaces every cookie in the storage with the given cookies.
	///
	/// The storage is emptied first, then each cookie is written in order.
	///
	/// - Parameter items: The cookies to store.
	/// - Complexity: O(n + m), where n is the number of stored cookies and m is the number of `items`.
	/// - Important: The two steps aren't atomic. Another thread can read the storage between the deletion and the writes, and see it empty.
	func setCookies(_ items: [HTTPCookie]) {
		deleteAll()
		items.forEach(setCookie)
	}
	
	/// Deletes every cookie in the storage.
	///
	/// Does nothing when the storage has no cookie list.
	///
	/// - Complexity: O(n), where n is the number of stored cookies.
	func deleteAll() { cookies?.forEach(deleteCookie) }
	
	/// Copies every cookie in this storage to another storage, replacing the target's cookies.
	///
	/// The target is cleared before the copy. Nothing changes when this storage has no cookie list.
	///
	/// - Parameter storage: The storage that receives the cookies. The default is `HTTPCookieStorage.shared`.
	/// - Complexity: O(n + m), where n is the number of cookies in this storage and m is the number of cookies in the target.
	/// - Important: The target's existing cookies are deleted, not merged. Because ``RESTAuthenticator`` calls `deleteAll()` before `sync(to:)`, its call clears `HTTPCookieStorage.shared`.
	func sync(to storage: HTTPCookieStorage = .shared) {
		guard let validCookies = cookies else { return }
		storage.setCookies(validCookies)
	}
}
