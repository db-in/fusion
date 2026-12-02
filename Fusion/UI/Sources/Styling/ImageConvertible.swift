//
//  Created by Diney Bomfim on 7/2/23.
//

#if canImport(UIKit)
import UIKit

/// Tracks the newest image request for each target, so that a late download cannot overwrite a newer result.
///
/// Each request registers itself under its target's key with a new reference number. When a download finishes, the request applies its image
/// only if its reference is still the registered one. Class targets are keyed by object identity. Other targets are keyed by their string description.
struct LoaderControl {
	
	@ThreadSafe
	private static var loaders: [AnyHashable : Int] = [:]
	
	@ThreadSafe
	private static var counter: Int = 0
	
	let key: AnyHashable
	let reference: Int
	
	/// Returns the registry key for a target.
	///
	/// Class instances are keyed by their `ObjectIdentifier`. Other values are keyed by the string form of their description.
	///
	/// - Parameter target: The target object.
	/// - Returns: The key used to register requests for this target.
	static func key<T>(for target: T) -> AnyHashable {
		guard T.self is AnyClass || type(of: target) is AnyClass else { return AnyHashable("\(target)") }
		return AnyHashable(ObjectIdentifier(target as AnyObject))
	}
	
	/// Creates a request and registers it as the newest request for its target.
	///
	/// Any earlier request for the same target becomes invalid, and its result is ignored when it arrives.
	///
	/// - Parameter target: The target object that will receive the image.
	init<T>(target: T) {
		self.key = Self.key(for: target)
		self.reference = Self._counter.mutate { $0 &+= 1; return $0 }
		Self._loaders.mutate { [key, reference] in $0[key] = reference }
	}
	
	/// Returns whether the request is still the newest request for its target.
	///
	/// - Parameter control: The request to check.
	/// - Returns: `true` when no newer request has been registered for the same target since `control` was created.
	static func isValid(_ control: LoaderControl) -> Bool { loaders[control.key] == control.reference }
	
	/// Removes the registration for a request, when it is still the newest request for its target.
	///
	/// A newer request for the same target keeps its registration.
	///
	/// - Parameter control: The request that finished.
	static func flush(_ control: LoaderControl) {
		_loaders.mutate {
			guard $0[control.key] == control.reference else { return }
			$0[control.key] = nil
		}
	}
}

// MARK: - Type - ImageConvertible

/// A value that can produce a `UIImage` and assign it to a property of an object.
///
/// Conform a type to this protocol when it can describe an image, such as a URL string, a `URL`, raw `Data`, or a `UIImage`.
/// Calling ``load(on:at:)`` then assigns the image to a property, so views do not need their own load-and-assign code.
/// Use it instead of calling `UIImage.loadOrDownload(url:allowsBadge:storage:then:)` by hand when the result must go to a property
/// and stale results must be ignored.
///
/// ```text
/// value.load(on: target, at: \.image)
/// │
/// ├─ String or URL ─► ImagePipeline.cached ── hit ──► assign now (calling thread)
/// │                          │ miss
/// │                          └─► detached Task ─► ImagePipeline.image()
/// │                                                    │
/// │      main queue ◄──────────────────────────────────┘
/// │      newest request for target? ── no ──► discard
/// │                    │ yes
/// │                    └─► assign image, or keep the old value when it is nil
/// │
/// ├─ UIImage ─────► assign now
/// ├─ Data ────────► assign UIImage(data:), or nil when the bytes are not an image
/// └─ nil (Optional) ► assign nil
/// ```
///
/// ## Usage
///
/// ```swift
/// let imageView = UIImageView()
/// "https://example.com/avatar.png".load(on: imageView, at: \.image)
/// ```
///
/// ## Behind the scenes
///
/// 1. ``load(on:at:allowsBadge:storage:)`` creates a `LoaderControl` for the target. That registers the call as the newest request for the target.
/// 2. The URL string is the description of the value, so `"\(self)"` is the key used by the image pipeline.
/// 3. A memory hit assigns the image at once and removes the registration.
/// 4. A miss starts a detached task that calls `ImagePipeline.shared.image`. When it finishes, the task hops to the main queue. There it assigns the
///    image only if the registration is still the newest one, and then removes the registration.
///
/// ## Thread safety
///
/// - The request registry is protected by `ThreadSafe` locks, so `load` can be called from any thread.
/// - A memory hit assigns the property on the calling thread. Call it from the main thread when the target is a UIKit object.
/// - A download assigns the property on the main queue.
/// - The pending download keeps a strong reference to the target until it finishes.
///
/// ## Performance
///
/// This path is not measured separately in the baseline. A memory hit is one `ImagePipeline` lookup and one lock-protected registration.
/// A miss adds a detached task, and its cost is dominated by the download and decode in the pipeline.
///
/// - Complexity: O(1) per call on a memory hit, plus the cost of the pipeline lookup on a miss.
/// - Important: Requests for the same target replace each other. Only the newest result is applied.
/// - Important: A failed download keeps the previous value of the property.
/// - Important: The registry key of a non-class target is its string description. Two non-class targets with the same description share one request slot.
/// - Important: `path` is a `ReferenceWritableKeyPath`, so the target is normally a class instance.
/// - SeeAlso: `UIImage.loadOrDownload(url:allowsBadge:storage:then:)`, `String.downloadImageIfNeeded(allowsBadge:storage:then:)`
public protocol ImageConvertible {
	
	/// Loads the image for this value into a property of the target, from the cache or the network.
	///
	/// - Parameters:
	///   - target: The target object.
	///   - path: The mutable `keyPath` that contains the final `UIImage` property.
	func load<T>(on target: T, at path: ReferenceWritableKeyPath<T, UIImage?>)
}

extension ImageConvertible where Self : CustomStringConvertible {
	
	/// Loads the image for this value into a property of the target, with badges allowed and no fallback storage.
	///
	/// This is the same as ``load(on:at:allowsBadge:storage:)`` with `allowsBadge` set to `true`.
	///
	/// - Parameters:
	///   - target: The target object.
	///   - path: The mutable `keyPath` that contains the final `UIImage` property.
	public func load<T>(on target: T, at path: ReferenceWritableKeyPath<T, UIImage?>) {
		load(on: target, at: path, allowsBadge: true)
	}
	
	/// Loads the image for this value into a property of the target, from the cache or the network.
	///
	/// A cache hit assigns the image immediately, on the calling thread. A miss downloads the image on a detached task and assigns it on the main queue.
	/// The assignment happens only if no newer `load` call has been made for the same target. When the download fails, the property keeps its previous value.
	///
	/// ## Usage
	///
	/// ```swift
	/// let imageView = UIImageView()
	/// "https://example.com/avatar.png".load(on: imageView, at: \.image, allowsBadge: false)
	/// ```
	///
	/// - Parameters:
	///   - target: The target object.
	///   - path: The mutable `keyPath` that contains the final `UIImage` property.
	///   - allowsBadge: Indicates if badges are allowed.
	///   - storage: Defines an alternative storage, which will be used to save the image or load from it in case `URLCache` is not available.
	/// - SeeAlso: ``load(on:at:)``
	public func load<T>(on target: T, at path: ReferenceWritableKeyPath<T, UIImage?>, allowsBadge: Bool, storage: URL? = nil) {
		let control = LoaderControl(target: target)
		let url = "\(self)"
		if let image = ImagePipeline.shared.cached(url: url, allowsBadge: allowsBadge) {
			target[keyPath: path] = image
			LoaderControl.flush(control)
		} else {
			Task.detached(priority: .userInitiated) {
				let image = await ImagePipeline.shared.image(url: url, allowsBadge: allowsBadge, storage: storage)
				asyncMain {
					guard LoaderControl.isValid(control) else { return }
					target[keyPath: path] = image ?? target[keyPath: path]
					LoaderControl.flush(control)
				}
			}
		}
	}
}

// MARK: - Extension - UIImage ImageConvertible

extension UIImage : ImageConvertible {
	
	/// Assigns this image to the property of the target immediately, on the calling thread.
	///
	/// - Parameters:
	///   - target: The target object.
	///   - path: The mutable `keyPath` that contains the final `UIImage` property.
	public func load<T>(on target: T, at path: ReferenceWritableKeyPath<T, UIImage?>) { target[keyPath: path] = self }
}

// MARK: - Extension - Data ImageConvertible

extension Data : ImageConvertible {
	
	/// Decodes the bytes with `UIImage(data:)` and assigns the result to the property, on the calling thread.
	///
	/// When the bytes are not a readable image, the property is set to `nil`.
	///
	/// - Parameters:
	///   - target: The target object.
	///   - path: The mutable `keyPath` that contains the final `UIImage` property.
	public func load<T>(on target: T, at path: ReferenceWritableKeyPath<T, UIImage?>) { target[keyPath: path] = .init(data: self) }
}

// MARK: - Extension - URL ImageConvertible

/// A URL loads its image through the image pipeline, using its string form as the key.
extension URL : ImageConvertible { }

// MARK: - Extension - String ImageConvertible

/// A string loads its image through the image pipeline, using the string as the URL.
extension String : ImageConvertible { }

// MARK: - Extension - Optional ImageConvertible

/// Loads an optional image source, clearing the property when the value is `nil`.
public extension Optional where Wrapped == ImageConvertible {
	
	/// Loads the wrapped value into the property, or sets the property to `nil` when there is no value.
	///
	/// - Parameters:
	///   - target: The target object.
	///   - path: The mutable `keyPath` that contains the final `UIImage` property.
	func load<T>(on target: T, at path: ReferenceWritableKeyPath<T, UIImage?>) {
		switch self {
		case let .some(value):
			value.load(on: target, at: path)
		default:
			target[keyPath: path] = nil
		}
	}
}
#endif
