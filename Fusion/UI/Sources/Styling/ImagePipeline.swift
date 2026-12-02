//
//  Created by Diney Bomfim on 11/12/26.
//

#if canImport(UIKit)
import UIKit
import ImageIO

// MARK: - Extension - UIImage Cost

/// Memory accounting for decoded images, used as the cost of each memory-cache entry.
extension UIImage {
	
	/// The approximate number of bytes the decoded bitmap occupies in memory.
	///
	/// A static image backed by a `CGImage` costs `bytesPerRow * height`, which is about `width * height * 4` bytes for 8-bit RGBA.
	/// An animated image costs the sum of its frames. An image without `CGImage` backing uses `width * height * scale * scale * 4`.
	///
	/// - Complexity: O(1) for a static image, O(f) for an animated image with `f` frames.
	var memoryCost: Int {
		if let frames = images, !frames.isEmpty {
			return frames.reduce(0) { $0 + $1.memoryCost }
		}
		
		guard let cgImage else { return Int(size.width * size.height * scale * scale * 4) }
		return cgImage.bytesPerRow * cgImage.height
	}
}

// MARK: - Type - ImagePipeline

/// Loads, decodes, and caches images, and coalesces concurrent requests for the same URL and size.
///
/// `ImagePipeline` answers one question for every image request: can the decoded bitmap be returned without touching the network?
/// It checks an in-memory `NSCache` first, then the `URLCache.appGroup` disk cache and any caller-supplied storage, and downloads only when both miss.
/// Concurrent requests for the same key share one download and one decode, so a list of cells that show the same avatar issues one network request.
/// Use it instead of calling `URLSession` directly when images repeat on screen, when several views ask for the same URL, or when thumbnails should be decoded at a smaller size.
///
/// ```text
/// image(url:maxPixelSize:storage:reload:)
/// │
/// ├─ 1. memory (NSCache) ──── hit ────► resolve badge ───► UIImage
/// │        miss (skipped when reload)
/// ├─ 2. inFlight[key] ────── found ───► await shared Task ► UIImage
/// │        not found
/// ├─ 3. detached Task: load()
/// │        ├─ URLCache.appGroup ── hit ──► decode
/// │        ├─ storage or file URL ─ hit ─► decode
/// │        └─ download() ─► URLSession ─► decode
/// │                  (writes URLCache and storage)
/// └─ 4. memory.setObject(image) ──────► resolve badge ──► UIImage
///
/// caller A ──┐
/// caller B ──┼──► inFlight["url#128"] ──► one Task ──► one download, one decode
/// caller C ──┘                              │
///                                           └──► every caller awaits the same value
/// ```
///
/// ## Usage
///
/// ```swift
/// Task { @MainActor in
///     let url = "https://example.com/photos/banner.jpg"
///     let thumbnail = await ImagePipeline.shared.image(url: url, maxPixelSize: 256)
///     let fromMemory = ImagePipeline.shared.cached(url: url, maxPixelSize: 256)
///     print(thumbnail?.size as Any, fromMemory != nil)
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. Decoded images live in `memory`, an `NSCache<NSString, UIImage>` whose `totalCostLimit` is ``memoryCostLimit`` (128 MiB).
///    Each entry costs `UIImage.memoryCost`, so a 1024 × 1024 RGBA image costs about 4 MiB and roughly 32 of them fit.
/// 2. Keys are the URL string, or `url#N` when a valid `maxPixelSize` is given, where `N` is the size rounded up to a whole pixel.
///    A full-size entry also serves a sized request, so a request never misses just because a larger copy is already in memory.
/// 3. `inFlight` maps a flight key to the `Task` that loads the image. The first caller creates the task on the actor, and later callers await the same task.
///    Reload requests use a `reload|` prefix, so they never join a normal load.
/// 4. `load` reads `URLCache.appGroup`, then the optional `storage` directory, then a local file URL, and downloads only when all three miss.
/// 5. Images are decoded by `decode`. GIF URLs use `UIImage.images(gifData:)` at full size. Other data is thumbnailed with ImageIO when a size is set,
///    and otherwise decoded at full size and pre-decoded for display.
/// 6. Badges are stored in a lock-protected dictionary and composed on every `resolve`. The composed image is not cached.
///
/// ## Thread safety
///
/// - ``image(url:maxPixelSize:allowsBadge:storage:reload:)`` and `inFlightCount` run on the actor, which protects `inFlight`.
/// - `memory` is an `NSCache`, which is safe from any thread. ``cached(url:maxPixelSize:allowsBadge:)``, ``cachedImage(url:maxPixelSize:)``,
///   ``cache(_:url:maxPixelSize:)``, ``removeAll()``, `associateBadge` and `resolve` are `nonisolated`, so UI code can call them synchronously.
/// - The badge dictionary is guarded by a `ThreadSafe` unfair lock.
/// - The detached load task captures only the URL, the size, the storage URL and `memory`. It writes the memory cache directly and never touches `inFlight`.
/// - `load`, `download`, `decode` and `cachedData` are static and synchronous, so they block the thread that runs them.
///   `UIImage.loadCache` runs `cachedData` and `decode` on the caller's thread.
///
/// ## Performance
///
/// Measured on iOS in the 2.1.1 baseline (Apple M4 Pro):
///
/// - A memory-cache hit costs about 100 ns (104 ns in the baseline). A miss costs about 142 ns.
/// - Reading a small PNG from the URL cache and decoding it costs about 324 µs, with high variance (58% RSD).
/// - Decoding a 1024 × 1024 PNG costs about 1.4 ms at full size, with about 122 MB peak memory.
///   Thumbnailing it to 128 pixels costs about 2.8 ms with about 40 MB peak memory, which is about one third of the full-size peak.
///   For this PNG, the thumbnail is slower but uses much less memory.
/// - Each `URLCache.appGroup` access costs about 1.1 µs.
///
/// The hot path is cheap when the memory cache holds the image: one `NSCache` lookup, plus a key string when a size is set.
/// Decoding is the expensive part, and its cost grows with the number of source pixels. Badge composition also runs on every resolve.
///
/// - Complexity: O(1) average for a memory hit or for joining an in-flight task. A miss costs O(n) for the decode, where `n` is the number of source pixels.
/// - Important: Concurrent callers that join an in-flight download use that download's `storage`. Their own `storage` value is ignored.
///   Their `allowsBadge` value still applies to their result.
/// - Important: Cancelling the awaiting task does not cancel the download. The bytes still populate the caches.
/// - Important: URLs containing `.gif` are decoded frame by frame at full size, and `maxPixelSize` is ignored for them.
/// - Important: Only accepted responses are stored. An empty body, or an HTTP status outside 200..<300, is not cached.
/// - Important: A cached entry that fails to decode is removed from `URLCache.appGroup`, and the image is downloaded again.
/// - Important: `decode` sets the accessibility identifier of the returned image to its URL.
/// - SeeAlso: `UIImage.loadOrDownload(url:allowsBadge:storage:then:)`, `UIImage.flushCache(storage:)`, ``AsyncImageCached``
actor ImagePipeline {
	
// MARK: - Properties
	
	/// The process-wide pipeline used by every public image-loading API.
	static let shared: ImagePipeline = .init()
	
	/// The memory budget for decoded images, in bytes: `128 * 1024 * 1024`, which is 128 MiB.
	///
	/// At 4 bytes per pixel, the budget holds about 32 images of 1024 × 1024 pixels, or about 2 images of 4000 × 3000 pixels.
	/// `UIImage.memoryCacheLimit` changes the limit of the live cache.
	static let memoryCostLimit: Int = 128 * 1024 * 1024
	
	/// The in-memory cache of decoded images, keyed by URL and optional size.
	///
	/// `NSCache` evicts entries when the total cost passes ``memoryCostLimit``. It is safe to use from any thread.
	nonisolated let memory: NSCache<NSString, UIImage> = {
		let cache = NSCache<NSString, UIImage>()
		cache.totalCostLimit = memoryCostLimit
		return cache
	}()
	
	/// The badge images keyed by URL. Each badge is composed onto the image when it is resolved.
	private let badges = ThreadSafe<[String : UIImage]>(wrappedValue: [:])
	
	/// The download tasks that are currently running, keyed by flight key.
	///
	/// An entry is removed by the first caller that resumes after the task finishes.
	private var inFlight: [String : Task<UIImage?, Never>] = [:]
	
// MARK: - Protected Methods
	
	/// Builds the memory-cache key for a URL and an optional target size.
	///
	/// Without a valid size, the key is the URL. With one, the key is the URL, `#`, and the size rounded up to a whole pixel.
	/// For example, `127.2` and `128` both produce the key for `128`.
	///
	/// - Parameters:
	///   - url: The image URL string.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	/// - Returns: The memory-cache key.
	private static func memoryKey(url: String, maxPixelSize: CGFloat?) -> String {
		guard let pixels = validPixelSize(maxPixelSize) else { return url }
		return "\(url)#\(Int(pixels.rounded(.up)))"
	}
	
	/// Returns the size only when it can be used as a downsampling target.
	///
	/// - Parameter maxPixelSize: The requested longest side in pixels.
	/// - Returns: The size when it is finite and greater than zero. Otherwise `nil`, which means full size.
	private static func validPixelSize(_ maxPixelSize: CGFloat?) -> CGFloat? {
		guard let maxPixelSize, maxPixelSize.isFinite, maxPixelSize > 0 else { return nil }
		return maxPixelSize
	}
	
	/// Stores a decoded image in the memory cache, using its `UIImage.memoryCost` as the cost.
	///
	/// - Parameters:
	///   - image: The decoded image.
	///   - key: The memory-cache key.
	private nonisolated func store(_ image: UIImage, forKey key: String) {
		memory.setObject(image, forKey: key as NSString, cost: image.memoryCost)
	}
	
	/// Removes an in-flight entry once its task has finished, but only if the entry still refers to that task.
	///
	/// The check protects a newer task that reused the same key from being removed by a late caller.
	///
	/// - Parameters:
	///   - task: The task that finished.
	///   - key: The flight key the task was stored under.
	private func finish(_ task: Task<UIImage?, Never>, key: String) {
		guard inFlight[key] == task else { return }
		inFlight[key] = nil
	}
	
	/// Downloads the bytes of an image, then stores them in `URLCache.appGroup` and in the optional storage.
	///
	/// Only a non-empty response is accepted. When the response is an HTTP response, its status must be in `200..<300`.
	/// Any other result returns `nil` and leaves both caches unchanged.
	///
	/// - Parameters:
	///   - url: The image URL string.
	///   - storage: An optional directory that receives a copy of the bytes.
	/// - Returns: The downloaded bytes, or `nil` when the request fails or is rejected.
	private static func download(url: String, storage: URL?) async -> Data? {
		let request = URLRequest(url: url.toURL)
		
		guard
			let (data, response) = try? await URLSession.shared.data(for: request),
			!data.isEmpty
		else { return nil }
		
		if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
			return nil
		}
		
		URLCache.appGroup.storeCachedResponse(.init(response: response, data: data), for: request)
		storage?.writeImage(data: data, withKey: url)
		return data
	}
	
	/// Decodes encoded image data as a thumbnail whose longest side is at most `maxPixelSize`, using ImageIO.
	///
	/// The thumbnail is never larger than the source, so images are not upscaled. Its `scale` is set so that `size` still reports the
	/// original point dimensions. Returns `nil` when ImageIO cannot read the data.
	///
	/// - Parameters:
	///   - data: The encoded image bytes.
	///   - maxPixelSize: The longest side in pixels, greater than zero.
	/// - Returns: The thumbnail, or `nil` when the data is not a readable image.
	private static func downsample(_ data: Data, maxPixelSize: CGFloat) -> UIImage? {
		let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
		
		guard
			let source = CGImageSourceCreateWithData(data as CFData, sourceOptions),
			CGImageSourceGetCount(source) > 0,
			let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString : Any],
			let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
			let height = properties[kCGImagePropertyPixelHeight] as? CGFloat
		else { return nil }
		
		let originalMax = max(width, height)
		let targetMax = min(maxPixelSize, originalMax)
		let thumbnailOptions = [
			kCGImageSourceCreateThumbnailFromImageAlways: true,
			kCGImageSourceShouldCacheImmediately: true,
			kCGImageSourceCreateThumbnailWithTransform: true,
			kCGImageSourceThumbnailMaxPixelSize: targetMax
		] as CFDictionary
		
		guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
		let thumbnailMax = CGFloat(max(thumbnail.width, thumbnail.height))
		let scale = thumbnailMax > 0 ? thumbnailMax / originalMax : 1
		return UIImage(cgImage: thumbnail, scale: scale, orientation: .up)
	}
	
	/// Decodes encoded image data at full size, then pre-decodes it for display where the platform supports it.
	///
	/// On every platform except watchOS, `preparingForDisplay()` forces the bitmap decode now, so the first draw on the main thread does not
	/// pay for decompression. When preparation is not available, the unprepared image is returned.
	///
	/// - Parameter data: The encoded image bytes.
	/// - Returns: The decoded image, or `nil` when the data is not a readable image.
	private static func decodedFullSize(_ data: Data) -> UIImage? {
		guard let image = UIImage(data: data) else { return nil }
#if os(watchOS)
		return image
#else
		return image.preparingForDisplay() ?? image
#endif
	}
	
// MARK: - Internal Methods
	
	/// The longest side, in pixels, of the main screen. This is the default downsampling target for sized requests.
	///
	/// Returns `2048` on watchOS and visionOS. On other platforms it reads the native bounds of `UIScreen.main`.
	static var screenMaxPixelSize: CGFloat {
#if os(watchOS) || os(visionOS)
		return 2048
#else
		let bounds = UIScreen.main.nativeBounds
		return max(bounds.width, bounds.height)
#endif
	}
	
	/// Converts encoded image data into a `UIImage`, applying the requested downsampling.
	///
	/// URLs that contain `.gif` are decoded frame by frame at full size, and `maxPixelSize` is ignored for them.
	/// Other data is thumbnailed when `maxPixelSize` is valid, and decoded at full size when it is not.
	/// If thumbnailing fails, the full-size decode is tried. The returned image's `accessibilityIdentifier` is set to `url`.
	///
	/// - Parameters:
	///   - data: The encoded image bytes.
	///   - url: The source URL, used for the GIF check and as the accessibility identifier.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	/// - Returns: The decoded image, or `nil` when the data is not a readable image.
	/// - Complexity: O(n), where `n` is the number of source pixels.
	static func decode(_ data: Data, url: String, maxPixelSize: CGFloat? = nil) -> UIImage? {
		let image: UIImage?
		
		if url.contains(".gif") {
			image = UIImage.images(gifData: data)
		} else if let pixels = validPixelSize(maxPixelSize), let thumbnail = downsample(data, maxPixelSize: pixels) {
			image = thumbnail
		} else {
			image = decodedFullSize(data)
		}
		
		image?.accessibilityIdentifier = url
		return image
	}
	
	/// Reads the encoded bytes of an image from the first source that has them. This method never uses the network.
	///
	/// The sources are checked in this order: the `URLCache.appGroup` entry for the URL, the file in `storage`, and the file at the URL
	/// when it is a local file URL. A hit in `URLCache.appGroup` is also copied into `storage`.
	///
	/// - Parameters:
	///   - url: The image URL string.
	///   - storage: An optional directory with image files written by the pipeline.
	/// - Returns: The bytes, or `nil` when no source has them.
	/// - Important: This method performs synchronous disk reads.
	static func cachedData(url: String, storage: URL?) -> Data? {
		let fileURL = url.toURL
		
		if let data = URLCache.appGroup.cachedResponse(for: URLRequest(url: fileURL))?.data {
			storage?.writeImage(data: data, withKey: url)
			return data
		}
		
		if let data = storage?.readImageData(withKey: url) {
			return data
		}
		
		return fileURL.isFileURL ? try? Data(contentsOf: fileURL) : nil
	}
	
	/// Removes the `URLCache.appGroup` entry for a URL, so bytes that failed to decode are not read again.
	///
	/// The file in the optional storage is not removed.
	///
	/// - Parameter url: The image URL string.
	static func removeCachedData(url: String) {
		URLCache.appGroup.removeCachedResponse(for: URLRequest(url: url.toURL))
	}
	
	/// Loads an image from cache or from the network, and decodes it at the requested size.
	///
	/// Unless `reload` is `true`, cached bytes are tried first. When they fail to decode, their `URLCache.appGroup` entry is removed and the
	/// image is downloaded again.
	///
	/// - Parameters:
	///   - url: The image URL string.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	///   - storage: An optional directory used as a fallback cache.
	///   - reload: When `true`, skips the cached bytes and always downloads.
	/// - Returns: The decoded image, or `nil` when neither the cache nor the network produced a decodable image.
	static func load(url: String, maxPixelSize: CGFloat?, storage: URL?, reload: Bool) async -> UIImage? {
		if !reload, let data = cachedData(url: url, storage: storage) {
			if let image = decode(data, url: url, maxPixelSize: maxPixelSize) { return image }
			removeCachedData(url: url)
		}
		
		guard let data = await download(url: url, storage: storage) else { return nil }
		return decode(data, url: url, maxPixelSize: maxPixelSize)
	}
	
	/// Associates a badge image with a URL, or removes the association when `image` is `nil`.
	///
	/// The badge is composed onto the image each time the image is resolved with badges allowed.
	///
	/// - Parameters:
	///   - image: The badge image, or `nil` to remove the association.
	///   - url: The image URL string.
	nonisolated func associateBadge(_ image: UIImage?, to url: String) {
		badges.mutate { $0[url] = image }
	}
	
	/// Returns the image with the URL's badge composed on top, when badges are allowed and one is associated.
	///
	/// The composition runs on every call, and the composed image is not cached.
	///
	/// - Parameters:
	///   - image: The image to resolve.
	///   - url: The image URL string used to look up the badge.
	///   - allowsBadge: Whether the badge may be applied.
	/// - Returns: The original image when no badge applies. Otherwise a new image with the badge.
	/// - Complexity: O(w × h) of the image for each call that composes a badge. O(1) otherwise.
	nonisolated func resolve(_ image: UIImage, url: String, allowsBadge: Bool) -> UIImage {
		guard allowsBadge, let badge = badges.wrappedValue[url] else { return image }
		return image.addBadge(badge)
	}
	
	/// Looks up a decoded image in the memory cache without loading anything.
	///
	/// The sized key is tried first. If it misses, the full-size key is tried, so a full-size entry can serve a sized request.
	/// An empty URL returns `nil`.
	///
	/// - Parameters:
	///   - url: The image URL string.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	/// - Returns: The cached image, or `nil` when the memory cache does not have it.
	/// - Complexity: O(1) on average. A sized lookup also builds the key string.
	nonisolated func cachedImage(url: String, maxPixelSize: CGFloat? = nil) -> UIImage? {
		guard !url.isEmpty else { return nil }
		let key = Self.memoryKey(url: url, maxPixelSize: maxPixelSize)
		return memory.object(forKey: key as NSString) ?? (key == url ? nil : memory.object(forKey: url as NSString))
	}
	
	/// Looks up a decoded image in the memory cache and composes its badge, when one applies.
	///
	/// - Parameters:
	///   - url: The image URL string.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	///   - allowsBadge: Whether the associated badge may be applied.
	/// - Returns: The cached image with its badge, or `nil` when the memory cache does not have it.
	nonisolated func cached(url: String, maxPixelSize: CGFloat? = nil, allowsBadge: Bool = true) -> UIImage? {
		cachedImage(url: url, maxPixelSize: maxPixelSize).map { resolve($0, url: url, allowsBadge: allowsBadge) }
	}
	
	/// Stores an already decoded image in the memory cache under the key for a URL and size.
	///
	/// - Parameters:
	///   - image: The decoded image.
	///   - url: The image URL string.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	nonisolated func cache(_ image: UIImage, url: String, maxPixelSize: CGFloat? = nil) {
		store(image, forKey: Self.memoryKey(url: url, maxPixelSize: maxPixelSize))
	}
	
	/// Removes every entry from the memory cache. The URL cache, the storage directories and the badges are not changed.
	///
	/// Downloads that are still running are not cancelled. If one finishes after this call, it stores its image in the memory cache again.
	nonisolated func removeAll() {
		memory.removeAllObjects()
	}
	
	/// Returns a decoded image for a URL, using the memory cache, in-flight downloads, the disk caches and the network, in that order.
	///
	/// Concurrent calls with the same URL, size and reload setting share one task and one download. Each caller then applies its own badge setting.
	///
	/// - Parameters:
	///   - url: The image URL string. An empty string returns `nil`.
	///   - maxPixelSize: The longest side in pixels, or `nil` for full size.
	///   - allowsBadge: Whether the associated badge may be applied to the result.
	///   - storage: An optional directory used as a fallback cache. Only the first caller's value is used for a shared download.
	///   - reload: When `true`, skips the memory and disk caches and always downloads.
	/// - Returns: The decoded image, or `nil` when no image could be loaded.
	/// - Complexity: O(1) on a memory hit or when joining an in-flight task. A miss costs O(n) for the decode, where `n` is the number of source pixels.
	/// - Important: Cancelling the caller does not cancel the download, and the result still populates the memory cache.
	func image(url: String, maxPixelSize: CGFloat? = nil, allowsBadge: Bool = true, storage: URL? = nil, reload: Bool = false) async -> UIImage? {
		guard !url.isEmpty else { return nil }
		let key = Self.memoryKey(url: url, maxPixelSize: maxPixelSize)
		
		if !reload, let image = cachedImage(url: url, maxPixelSize: maxPixelSize) {
			return resolve(image, url: url, allowsBadge: allowsBadge)
		}
		
		let flightKey = reload ? "reload|\(key)" : key
		let task: Task<UIImage?, Never>
		
		if let existing = inFlight[flightKey] {
			task = existing
		} else {
			task = Task.detached(priority: .userInitiated) { [memory] in
				guard let image = await Self.load(url: url, maxPixelSize: maxPixelSize, storage: storage, reload: reload) else { return nil }
				memory.setObject(image, forKey: key as NSString, cost: image.memoryCost)
				return image
			}
			inFlight[flightKey] = task
		}
		
		let image = await task.value
		finish(task, key: flightKey)
		return image.map { resolve($0, url: url, allowsBadge: allowsBadge) }
	}
	
	/// The number of download tasks that are currently in flight.
	///
	/// Tests use this value to check that finished tasks are removed.
	var inFlightCount: Int { inFlight.count }
}
#endif
