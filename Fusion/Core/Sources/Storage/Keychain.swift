//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation
import Security

// MARK: - Definitions -

fileprivate extension String {
	
	static let keyClass = String(kSecClass)
	static let keySynchronizable = String(kSecAttrSynchronizable)
	static let keyAccount = String(kSecAttrAccount)
	static let keyAccessible = String(kSecAttrAccessible)
	static let keyPort = String(kSecAttrPort)
	static let keyAccessGroup = String(kSecAttrAccessGroup)
	static let keyServer = String(kSecAttrServer)
	static let keyService = String(kSecAttrService)
	static let keyMatchLimit = String(kSecMatchLimit)
	static let keyReturnData = String(kSecReturnData)
	static let keyValueData = String(kSecValueData)
}

// MARK: - Type -

/// A key-value store for small secrets, backed by the system Keychain.
///
/// Use `Keychain` for tokens, passwords, and other values that must not sit in plain files or in
/// `UserDefaults`. Every instance reads and writes the same items, scoped to the app's bundle identifier,
/// so instances are interchangeable. Values are raw `Data`: encode your own types before storing them.
///
/// ```text
/// keychain[key] = value  ──► set(_:key:) ──► SecItemCopyMatching
///                                                ├─ found  ──► SecItemUpdate
///                                                └─ absent ──► SecItemAdd
/// keychain[key]          ──► getData(_:) ──► SecItemCopyMatching
/// keychain[key] = nil    ──► remove(_:)  ──► SecItemDelete
/// ```
///
/// ## Usage
///
/// ```swift
/// let keychain = Keychain()
///
/// keychain["refreshToken"] = Data("eyJhbGciOi".utf8)
///
/// if let token = keychain["refreshToken"] {
///     print(String(decoding: token, as: UTF8.self))
/// }
///
/// keychain["refreshToken"] = nil
/// ```
///
/// ## Behind the scenes
///
/// 1. Each call builds a new query dictionary: a generic password item whose service is `Bundle.main.bundleIdentifier` and whose account is the key.
/// 2. `set` looks the item up first, then updates it if it exists or adds it if it does not.
/// 3. Writes store the value with `kSecAttrAccessibleAfterFirstUnlock` and `kSecAttrSynchronizable` set to `false`.
/// 4. Reads and deletes match items with either synchronizable setting and return at most one match.
/// 5. The system Keychain is the only storage. The class keeps no cache and has no stored properties.
///
/// ## Thread safety
///
/// `Keychain` holds no mutable state, and each call uses only its own locals, so there is no lock to take and calls from any thread are independent. `set` is a lookup followed by a write, though. Two threads writing the same key can both see the item as absent, so one write fails and is logged and the stored value depends on timing. Serialize writes to one key on a single queue when the final value matters.
///
/// ## Performance
///
/// The baseline `testKeychainWriteAndRead` benchmark runs one set and one get per operation: 10,150,276 ns per operation on macOS and 2,310,004 ns on iOS. The cost comes from the Security framework round trips (two for a set, one for a get), so avoid rewriting values that have not changed.
///
/// - Complexity: O(1) per call in app code. The internal cost of the Security framework is not included.
/// - Important: `Keychain` has no public initializer, so `Keychain()` is available inside the Fusion module. Outside the module, use `Keychain.shared`, which is typed as ``DataStorageable``.
/// - Important: Failures never throw. Every status other than success is written to `Logger.global`, including a missing item on read.
/// - Important: Items written here are not synchronized through iCloud Keychain (`kSecAttrSynchronizable` is `false`).
/// - SeeAlso: ``DataStorageable``, ``Keychain/getData(_:)``, ``Keychain/set(_:key:)``, ``Keychain/remove(_:)``
public class Keychain {

// MARK: - Properties
	
	/// Reads, stores, or removes the data for a key.
	///
	/// Reading calls ``Keychain/getData(_:)``, assigning a value calls ``Keychain/set(_:key:)``, and assigning `nil` calls ``Keychain/remove(_:)``.
	///
	/// - Parameter key: The account name that identifies the item.
	/// - Returns: The stored data, or `nil` when no item exists or the read fails.
	/// - Complexity: O(1) per access in app code. A read makes one Security call, and a write makes two.
	public subscript(key: String) -> Data? {
		get { getData(key) }
		set {
			if let value = newValue {
				set(value, key: key)
			} else {
				remove(key)
			}
		}
	}
	
// MARK: - Constructors

// MARK: - Protected Methods
	
	private func queries() -> [String : Any] {
		
		var dict = [String: Any]()
		
		dict[.keyClass] = kSecClassGenericPassword
		dict[.keySynchronizable] = kSecAttrSynchronizableAny
		dict[.keyService] = Bundle.main.bundleIdentifier
		
		return dict
	}
	
	private func commands(key: String?, value: Data) -> [String : Any] {
		var dict: [String: Any]
		
		if key != nil {
			dict = queries()
			dict[.keyAccount] = key
		} else {
			dict = [:]
		}
		
		dict[.keyValueData] = value
		dict[.keyAccessible] = kSecAttrAccessibleAfterFirstUnlock
		dict[.keySynchronizable] = kCFBooleanFalse
		
		return dict
	}

// MARK: - Exposed Methods
	
	/// Returns the data stored under a key.
	///
	/// Any status other than success is written to `Logger.global`, including a missing item.
	///
	/// - Parameter key: The account name that identifies the item.
	/// - Returns: The stored data, or `nil` when no item exists or the lookup fails.
	/// - Complexity: O(1) in app code. One `SecItemCopyMatching` call.
	public func getData(_ key: String) -> Data? {
		
		var result: AnyObject?
		var query = queries()
		query[.keyMatchLimit] = kSecMatchLimitOne
		query[.keyReturnData] = kCFBooleanTrue
		query[.keyAccount] = key
		
		let status = SecItemCopyMatching(query as CFDictionary, &result)
		
		switch status {
		case errSecSuccess:
			guard let data = result as? Data else { return nil }
			return data
		default:
			Logger.global.log(basic: "🔑 Keychain: \(status)")
			return nil
		}
	}
	
	/// Stores data under a key, replacing the value if the key already exists.
	///
	/// Failures are written to `Logger.global` and are not thrown.
	///
	/// - Parameters:
	///   - value: The data to store.
	///   - key: The account name that identifies the item.
	/// - Complexity: O(1) in app code. Two Security calls: a lookup, then an update or an add.
	public func set(_ value: Data, key: String) {
		var query = queries()
		query[.keyAccount] = key
		
		var status = SecItemCopyMatching(query as CFDictionary, nil)
		switch status {
		case errSecSuccess, errSecInteractionNotAllowed:
			if status == errSecInteractionNotAllowed && floor(NSFoundationVersionNumber) <= floor(1140.11) {
				remove(key)
				set(value, key: key)
			} else {
				var query = queries()
				query[.keyAccount] = key
				let command = commands(key: nil, value: value)
				status = SecItemUpdate(query as CFDictionary, command as CFDictionary)
				if status != errSecSuccess {
					Logger.global.log(basic: "🔑 Keychain: \(status)")
				}
			}
		case errSecItemNotFound:
			let command = commands(key: key, value: value)
			status = SecItemAdd(command as CFDictionary, nil)
			if status != errSecSuccess {
				Logger.global.log(basic: "🔑 Keychain: \(status)")
			}
		default:
			Logger.global.log(basic: "🔑 Keychain: \(status)")
		}
	}
	
	/// Deletes the item stored under a key.
	///
	/// Removing a key that has no item does nothing and logs nothing.
	///
	/// - Parameter key: The account name that identifies the item.
	/// - Complexity: O(1) in app code. One `SecItemDelete` call.
	public func remove(_ key: String) {
		var query = queries()
		query[.keyAccount] = key
		
		let status = SecItemDelete(query as CFDictionary)
		if status != errSecSuccess && status != errSecItemNotFound {
			Logger.global.log(basic: "🔑 Keychain: \(status)")
		}
	}
}
