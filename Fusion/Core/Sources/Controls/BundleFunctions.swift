//
//  Created by Diney Bomfim.
//

import Foundation
import MachO

// MARK: - Extension - Bundle

public extension Bundle {

// MARK: - Properties
	
	private struct ScannedBundles {
		var checked: Set<Bundle> = []
		var bundles: [Bundle] = []
	}
	
	private static let scannedBundles = ThreadSafe<ScannedBundles>(wrappedValue: .init())
	
	private static let hintsStorage = ThreadSafe<[Bundle]>(wrappedValue: [.main])
	
	private static let loadedFrameworks: [Bundle] = {
		(0..<_dyld_image_count()).compactMap { index in
			guard let name = _dyld_get_image_name(index) else { return nil }
			let path = String(cString: name)
			guard !path.contains("/System/Library/"), let end = path.range(of: ".framework/", options: .backwards) else { return nil }
			return Bundle(path: path[..<end.lowerBound] + ".framework")
		}
	}()
	
	private var isAppBundle: Bool {
		let path = bundlePath
		return !path.contains("/System/Library/") && !path.hasSuffix(".lproj")
	}
	
	/// The bundles scanned first when resolving localized resources, such as language, image, or URL bundles.
	///
	/// It starts with the main bundle. Insert a bundle before it to override the main bundle, append one to use it as a fallback, or remove the main bundle.
	/// Setting `hints` clears the localized string cache, so the new order applies to the next string lookup. Cached colors, images, and font names are kept. Use ``registering(_:at:)`` to add one bundle without replacing the whole array.
	/// - Complexity: O(1) to read the array. Setting it costs time proportional to the number of cached strings, which is at most 8,192.
	static var hints: [Bundle] {
		get { hintsStorage.wrappedValue }
		set {
			hintsStorage.wrappedValue = newValue
			flushLocalizedStrings()
		}
	}
	
	/// Returns the bundles from `Bundle.allBundles` and the loaded frameworks, without Apple system bundles and `lproj` bundles.
	///
	/// The list only grows. The loaded frameworks are listed once, on the first read. Each read lists `Bundle.allBundles`, then checks only the bundles it has not seen and adds them at the end.
	/// - Complexity: O(*b*), where *b* is the number of loaded bundles. The path of each bundle is read only once.
	static var allOthers: [Bundle] {
		let loaded = allBundles + loadedFrameworks
		return scannedBundles.mutate { scanned in
			let added = loaded.filter { scanned.checked.insert($0).inserted && $0.isAppBundle }
			scanned.bundles += added
			return scanned.bundles
		}
	}
	
	/// Returns ``hints`` followed by ``allOthers``. An Apple system bundle is included only when it is in ``hints``.
	///
	/// Each read builds a new array, so store the result if you read it in a loop.
	/// - Complexity: O(*h* + *b*), where *h* is the number of ``hints`` and *b* is the number of app bundles and frameworks.
	static var allAvailable: [Bundle] { hints + allOthers }
	
// MARK: - Exposed Methods
	
	/// Adds a bundle to ``hints`` so that it is scanned first when resolving localized resources.
	///
	/// A bundle already in ``hints`` is not added twice. When `index` is given, the existing entry is moved to that position. The localized string cache is cleared. Cached colors, images, and font names are kept.
	///
	/// - Parameters:
	///   - bundle: The bundle to register.
	///   - index: Optional position in ``hints``. When `nil`, the bundle is appended once at the end.
	/// - Returns: The same `bundle`, for call chaining.
	/// - Complexity: O(*h*), where *h* is the number of ``hints``, because the uniqueness check scans the array.
	@discardableResult
	static func registering(_ bundle: Bundle, at index: Int? = nil) -> Bundle {
		hintsStorage.mutate { hints in
			if let index {
				hints.insertOnce(bundle, at: index)
			} else {
				hints.appendOnce(bundle)
			}
		}
		flushLocalizedStrings()
		return bundle
	}
}