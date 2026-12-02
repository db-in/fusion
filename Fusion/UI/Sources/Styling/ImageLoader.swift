//
//  Created by Diney Bomfim on 7/2/23.
//

#if canImport(UIKit)
import UIKit

// MARK: - Extension - URL UIImage Manager

extension URL {
	
	/// The file URL for an image key, named with the SHA-256 digest of the key.
	///
	/// - Parameter withKey: The image key, usually the image URL string.
	/// - Returns: The file URL inside this directory.
	func imageFileURL(withKey: String) -> URL {
		appendingPathComponent("image-\(withKey.sha256)")
	}
	
	/// The file URL for an image key, named with the `String.hash` value of the key.
	///
	/// This name is only used to find files written by earlier versions. Swift seeds `Hasher` for each process, so the name matches only in the process that wrote it.
	///
	/// - Parameter withKey: The image key, usually the image URL string.
	/// - Returns: The legacy file URL inside this directory.
	func legacyImageFileURL(withKey: String) -> URL {
		appendingPathComponent("image-\(withKey.hash.description)")
	}
	
	/// Reads the bytes stored for an image key, and migrates a legacy file to the current name when one is found.
	///
	/// The current file name is tried first. When it is missing, the legacy name is read, the bytes are written under the current name, and the
	/// legacy file is removed when that write succeeds.
	///
	/// - Parameter withKey: The image key, usually the image URL string.
	/// - Returns: The stored bytes, or `nil` when neither file exists.
	func readImageData(withKey: String) -> Data? {
		let url = imageFileURL(withKey: withKey)
		if let data = try? Data(contentsOf: url) { return data }
		let legacy = legacyImageFileURL(withKey: withKey)
		guard let data = try? Data(contentsOf: legacy) else { return nil }
		if (try? data.write(to: url)) != nil {
			try? FileManager.default.removeItem(at: legacy)
		}
		return data
	}
	
	/// Writes the bytes for an image key, replacing any existing file with the same name.
	///
	/// Write errors are ignored, so a failed write behaves the same as no write.
	///
	/// - Parameters:
	///   - data: The encoded image bytes.
	///   - withKey: The image key, usually the image URL string.
	func writeImage(data: Data, withKey: String) {
		try? data.write(to: imageFileURL(withKey: withKey))
	}
	
	/// Deletes every image file in this directory, including files that use the legacy name.
	///
	/// Only files whose names start with `image-` are removed. Other files are kept. Errors are ignored.
	///
	/// - Important: This method performs synchronous file-system work.
	func flushImageCache() {
		guard let files = try? FileManager.default.contentsOfDirectory(at: self, includingPropertiesForKeys: nil) else { return }

		files.forEach {
			guard $0.lastPathComponent.hasPrefix("image-") else { return }
			try? FileManager.default.removeItem(at: $0)
		}
	}
}

/// A callback that receives the image loaded for a URL, or `nil` when the load failed.
public typealias ImageDownloadCallback = (UIImage?) -> Void

/// A callback that receives the loaded image and whether it came from the cache.
///
/// The first argument is the image, or `nil` when the load failed. The second argument is `true` when the image came from the cache, and `false`
/// when it was downloaded.
public typealias ImageLoadOrDownloadCallback = (UIImage?, Bool) -> Void

// MARK: - Extension - UIImage Loader

/// Loads, caches, and transforms images, using a shared memory cache, the shared URL cache, and optional storage.
///
/// Use these methods to show remote images without writing download and cache code. Most of them take a URL string, decode the image,
/// and return it through a closure or a return value. Images that are already in the memory cache come back without any I/O.
///
/// ## Usage
///
/// ```swift
/// let imageView = UIImageView()
/// UIImage.loadOrDownload(url: "https://example.com/avatar.png") { image, fromCache in
///     imageView.image = image
/// }
/// ```
///
/// - SeeAlso: `UIImage.loadCache(url:allowsBadge:storage:)`, `UIImage.download(url:allowsBadge:storage:then:)`, `UIImage.flushCache(storage:)`
public extension UIImage {

// MARK: - Properties
	
	/// The memory budget for decoded images, in bytes. The default is `128 * 1024 * 1024`, which is 128 MiB.
	///
	/// Setting a new value changes the limit of the live memory cache. The cache counts decoded bitmap sizes, not file sizes.
	/// For example, a 32 MiB limit holds about eight 1024 × 1024 RGBA images, at 4 bytes per pixel.
	///
	/// ## Usage
	///
	/// ```swift
	/// UIImage.memoryCacheLimit = 64 * 1024 * 1024
	/// ```
	static var memoryCacheLimit: Int {
		get { ImagePipeline.shared.memory.totalCostLimit }
		set { ImagePipeline.shared.memory.totalCostLimit = newValue }
	}

// MARK: - Exposed Methods

	/// Returns a new image with another image drawn over its top-left corner as a badge.
	///
	/// The badge is sized to `proportion` of this image's size. The original image is drawn 25% of the badge size to the right of and below
	/// the badge's origin, and the canvas grows to fit both.
	///
	/// - Parameters:
	///   - image: The badge image to draw over the original image.
	///   - proportion: The badge width and height as a fraction of this image's size. The default is `0.5`.
	/// - Returns: The image with the badge. On platforms other than watchOS, it keeps this image's accessibility identifier.
	/// - Complexity: O(w × h), where `w` and `h` are the size of the new canvas.
	func addBadge(_ image: UIImage, proportion: CGFloat = 0.5) -> UIImage {
		let scaledSize = CGSize(width: size.width * proportion, height: size.height * proportion)
		let scaledRect = CGRect(origin: .zero, size: scaledSize)
		let canvasSize = CGSize(width: size.width + scaledSize.width * 0.25, height: size.height + scaledSize.height * 0.25)
		let drawing = {
			self.draw(in: CGRect(origin: .init(x: scaledSize.width * 0.25, y: scaledSize.height * 0.25), size: self.size))
			image.draw(in: scaledRect, blendMode: .normal, alpha: 1)
		}
		
#if os(watchOS)
		UIGraphicsBeginImageContextWithOptions(canvasSize, false, scale)
		defer { UIGraphicsEndImageContext() }
		drawing()
		return UIGraphicsGetImageFromCurrentImageContext() ?? self
#else
		let format = UIGraphicsImageRendererFormat.preferred()
		format.scale = scale
		let newImage = UIGraphicsImageRenderer(size: canvasSize, format: format).image { _ in drawing() }
		newImage.accessibilityIdentifier = accessibilityIdentifier
		return newImage
#endif
	}
	
	/// Associates a badge image with a URL, or removes the association when `image` is `nil`.
	///
	/// Once associated, the badge is drawn over the image each time that URL is loaded with `allowsBadge` set to `true`.
	/// The badge is composed on every load. It is not stored in the memory cache with the image.
	///
	/// ## Usage
	///
	/// ```swift
	/// UIImage.associateBadge(UIImage(systemName: "checkmark.seal.fill"), to: "https://example.com/verified.png")
	/// ```
	///
	/// - Parameters:
	///   - image: The badge image, or `nil` to remove the association.
	///   - to: The URL string of the image that receives the badge.
	static func associateBadge(_ image: UIImage?, to: String) {
		ImagePipeline.shared.associateBadge(image, to: to)
	}
	
	/// Creates an animated image from GIF data, using the delay of each frame.
	///
	/// On iOS, every frame is decoded at full size. A frame with no delay uses `0.1` seconds, and a frame that cannot be decoded is skipped.
	/// On other platforms, the data is passed to `UIImage(data:)`, so the result depends on that initializer.
	///
	/// - Parameters:
	///   - gifData: The data of the GIF image.
	/// - Returns: An animated image, or `nil` when the data is not a readable GIF or no frame can be decoded.
	/// - Complexity: O(f × p), where `f` is the number of frames and `p` is the number of pixels in each frame.
	///
	/// - Important: Every frame is a full-size bitmap, so memory grows with the frame count.
	static func images(gifData: Data) -> UIImage? {
#if os(iOS)
		var duration: TimeInterval = 0.0
		
		guard let source = CGImageSourceCreateWithData(gifData as CFData, nil) else { return nil }
		let count = CGImageSourceGetCount(source)
		let images: [UIImage] = (0..<count).compactMap {
			let properties = CGImageSourceCopyPropertiesAtIndex(source, $0, nil) as? [String: Any]
			let gifInfo = properties?[kCGImagePropertyGIFDictionary as String] as? [String: Any]
			let frameDuration = gifInfo?[kCGImagePropertyGIFDelayTime as String] as? Double
			duration += frameDuration ?? 0.1
			guard let image = CGImageSourceCreateImageAtIndex(source, $0, nil) else { return nil }
			return .init(cgImage: image)
		}
		
		return .animatedImage(with: images, duration: duration)
#else
		return .init(data: gifData)
#endif
	}
	
	/// Returns the image for a URL from the memory cache or local storage, without using the network.
	///
	/// The lookup order is the memory cache, the shared URL cache, the `storage` directory, and then a local file URL. A disk hit is decoded
	/// at full size on the calling thread and then stored in the memory cache. Options for using the badge feature or a fallback storage are available.
	///
	/// A memory hit costs about 100 ns. A disk hit costs a file read and a full-size decode, so it is much more expensive.
	///
	/// ## Usage
	///
	/// ```swift
	/// let imageView = UIImageView()
	/// if let cached = UIImage.loadCache(url: "https://example.com/avatar.png") {
	///     imageView.image = cached
	/// }
	/// ```
	///
	/// - Parameters:
	///   - url: The url which originates the cache.
	///   - allowsBadge: Indicates if associated badges are allowed.
	///   - storage: A fallback storage to be used. This storage will receive a copy of the cache when cache is available.
	/// - Returns: The final `UIImage`, or `nil` when no cached copy exists or the cached bytes cannot be decoded.
	/// - Complexity: O(1) on a memory hit. On a disk hit, the cost is O(n) for the decode, where `n` is the number of source pixels.
	///
	/// - Important: This call is synchronous. A disk hit reads and decodes the image on the calling thread, so call it off the main thread for large images.
	///   Cached bytes that cannot be decoded are removed from the shared URL cache.
	static func loadCache(url: String, allowsBadge: Bool = true, storage: URL? = nil) -> UIImage? {
		guard !url.isEmpty else { return nil }
		let pipeline = ImagePipeline.shared
		if let image = pipeline.cached(url: url, allowsBadge: allowsBadge) { return image }
		guard let data = ImagePipeline.cachedData(url: url, storage: storage) else { return nil }
		
		guard let image = ImagePipeline.decode(data, url: url) else {
			ImagePipeline.removeCachedData(url: url)
			return nil
		}
		
		pipeline.cache(image, url: url)
		return pipeline.resolve(image, url: url, allowsBadge: allowsBadge)
	}
	
	/// Downloads a URL, caches the result, and returns the image through a completion handler.
	///
	/// This call always goes to the network, even when a cached copy exists. It does not fall back to the cache when the download fails.
	/// On success, the bytes are stored in the shared URL cache and in `storage`, and the decoded image is stored in the memory cache.
	/// Images are decoded at full size.
	///
	/// ## Usage
	///
	/// ```swift
	/// UIImage.download(url: "https://example.com/avatar.png") { image in
	///     print(image?.size as Any)
	/// }
	/// ```
	///
	/// - Parameters:
	///   - url: The url.
	///   - allowsBadge: Indicates if associated badges are allowed.
	///   - storage: A fallback storage to be used. This storage will receive a copy of the cache when cache is available.
	///   - completion: The completion in which the final image will be sent to. It receives `nil` when the URL is empty or the download fails.
	///
	/// - Important: The completion handler runs on the main queue, even for an empty URL.
	/// - SeeAlso: `UIImage.loadOrDownload(url:allowsBadge:storage:then:)`
	static func download(url: String, allowsBadge: Bool = true, storage: URL? = nil, then completion: ImageDownloadCallback? = nil) {
		guard !url.isEmpty else {
			asyncMain { completion?(nil) }
			return
		}
		
		Task.detached(priority: .userInitiated) {
			let image = await ImagePipeline.shared.image(url: url, allowsBadge: allowsBadge, storage: storage, reload: true)
			asyncMain { completion?(image) }
		}
	}
	
	/// Returns a cached image immediately when one exists, and otherwise downloads it.
	///
	/// When the image is cached, `completion` runs synchronously on the calling thread with `true`. When the image is downloaded, `completion`
	/// runs on the main queue with `false`. A failed download calls `completion` with `nil` and `false`.
	///
	/// ## Usage
	///
	/// ```swift
	/// let imageView = UIImageView()
	/// UIImage.loadOrDownload(url: "https://example.com/avatar.png") { image, fromCache in
	///     imageView.image = image
	/// }
	/// ```
	///
	/// - Parameters:
	///   - url: The URL string of the image.
	///   - allowsBadge: Indicates if associated badges are allowed.
	///   - storage: A fallback storage to be used. This storage will receive a copy of the cache when cache is available.
	///   - completion: The closure with the final `UIImage` and a Boolean indicating if it was loaded from cache.
	///
	/// - Important: The two paths deliver `completion` on different threads. Do not assume the main queue when the cache is hit.
	static func loadOrDownload(url: String, allowsBadge: Bool = true, storage: URL? = nil, then completion: ImageLoadOrDownloadCallback? = nil) {
		if let image = loadCache(url: url, allowsBadge: allowsBadge, storage: storage) {
			completion?(image, true)
			return
		}
		download(url: url, allowsBadge: allowsBadge, storage: storage) { completion?($0, false) }
	}
	
	/// Removes the cached images from the shared URL cache, the memory cache, and an optional storage directory.
	///
	/// The shared URL cache is cleared and then recreated on its next access. The `image-` files in `storage` are deleted when a storage is given.
	/// The memory cache is emptied. Badges that were associated with `associateBadge` are kept.
	///
	/// Downloads that are still in flight are not cancelled. A download that finishes after the flush stores its image in the memory cache again.
	/// In the 2.1.1 baseline, flushing a cache with 20 images takes about 23 µs on iOS.
	///
	/// ## Usage
	///
	/// ```swift
	/// UIImage.flushCache()
	/// ```
	///
	/// - Parameter storage: The storage directory whose image files are removed. Pass the same directory used for loading.
	///
	/// - Important: Removing files is synchronous disk I/O, so call this off the main thread when the cache is large.
	static func flushCache(storage: URL? = nil) {
		URLCache.flushAppGroup()
		storage?.flushImageCache()
		ImagePipeline.shared.removeAll()
	}
}

// MARK: - Extension - String Image Loader

/// Image helpers for values that are image URL strings.
///
/// Each method forwards to the matching `UIImage` method, using the string as the URL.
public extension String {
	
	/// Returns the cached image when one exists, and otherwise downloads it.
	///
	/// This method attempts to load from cache first, then downloads if not available.
	/// It is the same as `UIImage.loadOrDownload(url:allowsBadge:storage:then:)` with this string as the URL.
	///
	/// - Parameters:
	///   - allowsBadge: Indicates if associated badges are allowed (default: true).
	///   - storage: A fallback storage to be used (default: nil).
	///   - completion: The closure with the final `UIImage` and a Boolean indicating if it was loaded from cache.
	func downloadImageIfNeeded(allowsBadge: Bool = true, storage: URL? = nil, then completion: ImageLoadOrDownloadCallback? = nil) {
		UIImage.loadOrDownload(url: self, allowsBadge: allowsBadge, storage: storage, then: completion)
	}
	
	/// Returns the cached image for this URL string, without using the network.
	///
	/// It is the same as `UIImage.loadCache(url:allowsBadge:storage:)` with this string as the URL.
	///
	/// - Parameters:
	///   - allowsBadge: Indicates if associated badges are allowed (default: true).
	///   - storage: A fallback storage to be used (default: nil).
	/// - Returns: The cached `UIImage` if available, nil otherwise.
	func loadCachedImage(allowsBadge: Bool = true, storage: URL? = nil) -> UIImage? {
		UIImage.loadCache(url: self, allowsBadge: allowsBadge, storage: storage)
	}
	
	/// Downloads this URL string, even when a cached copy exists.
	///
	/// It is the same as `UIImage.download(url:allowsBadge:storage:then:)` with this string as the URL.
	///
	/// - Parameters:
	///   - allowsBadge: Indicates if associated badges are allowed (default: true).
	///   - storage: A fallback storage to be used (default: nil).
	///   - completion: The closure with the final `UIImage`, or `nil` when the download fails. It runs on the main queue.
	func downloadImage(allowsBadge: Bool = true, storage: URL? = nil, then completion: ImageDownloadCallback? = nil) {
		UIImage.download(url: self, allowsBadge: allowsBadge, storage: storage, then: completion)
	}
}
#endif
