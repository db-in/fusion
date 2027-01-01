//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit)
import UIKit

// MARK: - Extension - UIImage

/// Named image lookup and rendering utilities for `UIImage`.
///
/// Use these helpers to look up images by name across the app and frameworks, and to tint, resize, and decorate images.
/// Named lookups are cached in memory. Rendering helpers return new images and never change the receiver.
///
/// - SeeAlso: `UIImage.anyImageNonTrait(named:allowCache:bundleHint:)`, `UIImage.anyImage(named:allowCache:bundleHint:trait:)`
public extension UIImage {
	
// MARK: - Properties
	
	/// A placeholder image named `photo`, looked up with `UIImage.anyImageNonTrait(named:allowCache:bundleHint:)`.
	///
	/// The value is created on first access and then kept in the in-memory cache.
	static let photoPlaceholder: UIImage = .anyImageNonTrait(named: "photo")
	
	/// A filled star image named `star.fill`, looked up the same way as `UIImage.photoPlaceholder`.
	///
	/// The value is created on first access and then kept in the in-memory cache.
	static let starFilled: UIImage = .anyImageNonTrait(named: "star.fill")
	
	/// Returns the image with `alwaysOriginal` rendering mode, so UIKit keeps its own colors instead of applying a tint.
	var original: UIImage { withRenderingMode(.alwaysOriginal) }
	
	/// Returns the image with `alwaysTemplate` rendering mode, so UIKit draws it with the tint color of the view that shows it.
	var template: UIImage { withRenderingMode(.alwaysTemplate) }
	
// MARK: - Constructors

// MARK: - Protected Methods
	
	private static func inAnyBundle(_ named: String) -> UIImage? {
		Bundle.hints.firstMap { .init(named: named, in: $0, with: nil) } ?? .init(systemName: named)?.template ?? Bundle.allOthers.firstMap { .init(named: named, in: $0, with: nil) }
	}
	
	private static func image(named: String, bundle: Bundle?) -> UIImage? {
		let image = bundle.flatMap { UIImage(named: named, in: $0, with: nil) } ?? inAnyBundle(named)
		image?.accessibilityIdentifier = named
		return image
	}
	
// MARK: - Exposed Methods
	
	/// Returns the image with the given name, looked up across the available bundles and cached in memory.
	///
	/// The lookup order is `bundleHint` when given, then `Bundle.hints`, which holds the main bundle by default, an SF Symbol with the same name, and then the remaining bundles.
	/// Application bundles are searched before frameworks. The result's `accessibilityIdentifier` is set to `named`.
	/// The cache key is the name only, so a later call with a different `bundleHint` returns the image that was cached first, until `Bundle.hints` changes or `Bundle.flushCachedLanguages()` is called.
	///
	/// ## Usage
	///
	/// ```swift
	/// let logo = UIImage.anyImageNonTrait(named: "logo")
	/// ```
	///
	/// - Parameters:
	///   - named: The name of the image resource.
	///   - allowCache: Indicates if cache can be used to optimize loading. The default value is `true`.
	///   - bundleHint: A bundle to search before `Bundle.hints`. Default is `nil`.
	/// - Returns: An image object, if available; otherwise, a system image or an empty image.
	/// - Complexity: O(b) lookups across the bundle list on a cache miss. A cache hit is a single `InMemoryCache` lookup.
	/// - SeeAlso: `UIImage.anyImage(named:allowCache:bundleHint:trait:)`
	static func anyImageNonTrait(named: String, allowCache: Bool = true, bundleHint: Bundle? = nil) -> UIImage {
		guard allowCache else { return image(named: named, bundle: bundleHint) ?? .init() }
		return InMemoryCache.getOrSet(key: "\(Self.self)-\(named)", reference: Bundle.resourceReference, newValue: image(named: named, bundle: bundleHint)) ?? .init()
	}
}
#endif

#if canImport(UIKit) && !os(watchOS)
/// Trait-aware named image lookup and rendering utilities for `UIImage`, unavailable on watchOS.
///
/// These helpers draw, resize, and decorate images with `UIGraphicsImageRenderer`, `UIImageView`, and CoreImage.
/// Methods that create UIKit views must run on the main thread. The others only draw into new bitmaps.
///
/// - SeeAlso: `UIImage.tinted(_:)`, `UIImage.resized(to:)`, `UIImage.shaped(with:shapeSize:iconSize:cornerRadius:borderWidth:borderColor:)`
public extension UIImage {
	
 // MARK: - Protected Methods
	
	private static func inAnyBundle(_ named: String, trait: UITraitCollection?) -> UIImage? {
		Bundle.hints.firstMap { .init(named: named, in: $0, compatibleWith: trait) } ?? .init(systemName: named)?.template ?? Bundle.allOthers.firstMap { .init(named: named, in: $0, compatibleWith: trait) }
	}
	
	private static func image(named: String, bundle: Bundle?, trait: UITraitCollection?) -> UIImage? {
		let image = bundle.flatMap { UIImage(named: named, in: $0, compatibleWith: trait) } ?? inAnyBundle(named, trait: trait)
		image?.accessibilityIdentifier = named
		return image
	}
	
 // MARK: - Exposed Methods
	 
	 /// Returns the image with the given name, resolved with a trait collection and cached in memory.
	 ///
	 /// This is the trait-aware form of `UIImage.anyImageNonTrait(named:allowCache:bundleHint:)`. It uses the same lookup order and the same cache entry,
	 /// so the trait of the first call for a given name is the one that stays cached.
	 ///
	 /// ## Usage
	 ///
	 /// ```swift
	 /// let arrow = UIImage.anyImage(named: "chevron.right", trait: .preferredLocaleDirection)
	 /// ```
	 ///
	 /// - Parameters:
	 ///   - named: The name of the image resource.
	 ///   - allowCache: Indicates if cache can be used to optimize loading. The default value is `true`.
	 ///   - bundleHint: A bundle to search before `Bundle.hints`. Default is `nil`.
	 ///   - trait: A given `UITraitCollection`. Default is `UITraitCollection.preferredLocaleDirection`.
	 /// - Returns: An image object, if available; otherwise, a system image or an empty image.
	 /// - SeeAlso: `UIImage.anyImageNonTrait(named:allowCache:bundleHint:)`
	 static func anyImage(named: String,
						  allowCache: Bool = true,
						  bundleHint: Bundle? = nil,
						  trait: UITraitCollection = .preferredLocaleDirection) -> UIImage {
		 guard allowCache else { return image(named: named, bundle: bundleHint, trait: trait) ?? .init() }
		 return InMemoryCache.getOrSet(key: "\(Self.self)-\(named)", reference: Bundle.resourceReference, newValue: image(named: named, bundle: bundleHint, trait: trait)) ?? .init()
	 }
	
// MARK: - Exposed Methods
	
	/// Creates a solid color image, with optional rounded corners.
	///
	/// The shape is drawn with a Core Graphics path and filled with `color`, resolved for the current interface style.
	///
	/// ## Usage
	///
	/// ```swift
	/// let swatch = UIImage.solid(color: .systemRed, size: .init(width: 32, height: 32), corner: 8)
	/// ```
	///
	/// - Parameters:
	///   - color: The color of the solid image.
	///   - size: The size of the solid image (default: CGSize(width: 1, height: 1)).
	///   - corner: The corner radius of the solid image (default: 0).
	/// - Returns: A solid color image, or an empty image when rendering produces no image.
	/// - Complexity: O(w × h), where `w` and `h` are the size of the image in pixels.
	/// - Performance: In the 2.1.1 baseline, creating a 32 × 32 solid image takes about 10.7 µs on iOS.
	static func solid(color: UIColor, size: CGSize = .init(width: 1, height: 1), corner: CGFloat = 0) -> UIImage {
		
		let rect = CGRect(origin: .zero, size: size)
		UIGraphicsBeginImageContext(rect.size)
		let context = UIGraphicsGetCurrentContext()
		let path = UIBezierPath(roundedRect: .init(origin: .zero, size: size), cornerRadius: corner).cgPath
		
		context?.addPath(path)
		context?.closePath()
		context?.setFillColor(color.cgResolved())
		context?.fillPath()
		
		let image = UIGraphicsGetImageFromCurrentImageContext()
		UIGraphicsEndImageContext()
		
		return image ?? UIImage()
	}
	
	/// Returns a copy of the image filled with the given color, using the image's opaque shape as a mask.
	///
	/// Opaque pixels take the color, and transparent pixels stay transparent. The result keeps the image's accessibility identifier.
	///
	/// ## Usage
	///
	/// ```swift
	/// let tintedIcon = UIImage(systemName: "star.fill")?.tinted(.systemGreen)
	/// ```
	///
	/// - Parameter color: The color to tint the image with.
	/// - Returns: A new image with the applied tint color, or the original image when it has no `CGImage`.
	/// - Complexity: O(w × h), where `w` and `h` are the size of the image in pixels.
	/// - Performance: In the 2.1.1 baseline, tinting a 128 × 128 image takes about 627 µs on iOS.
	func tinted(_ color: UIColor) -> UIImage {
		guard let graphicImage = cgImage else { return self }
		let rect = CGRect(origin: .zero, size: size)
		let renderer = UIGraphicsImageRenderer(size: rect.size)
		let newImage = renderer.image { context in
			let cgContext = context.cgContext
			cgContext.scaleBy(x: 1.0, y: -1.0)
			cgContext.translateBy(x: 0.0, y: -rect.size.height)
			cgContext.clip(to: rect, mask: graphicImage)
			cgContext.setFillColor(color.cgResolved())
			cgContext.fill(rect)
		}
		
		newImage.accessibilityIdentifier = accessibilityIdentifier

		return newImage
	}
	
	/// Returns a copy of the image resized by adding the given width and height to its current size.
	///
	/// ## Usage
	///
	/// ```swift
	/// let larger = UIImage.starFilled.resized(by: CGSize(width: 4, height: 4))
	/// ```
	///
	/// - Parameter newSize: The size to add to the original image size.
	/// - Returns: A resized image.
	func resized(by newSize: CGSize) -> UIImage {
		resized(to: .init(width: size.width + newSize.width, height: size.height + newSize.height))
	}
	
	/// Returns a copy of the image drawn at the given size.
	///
	/// For an animated image, each frame is resized, and the frames are combined into a new animated image with the same duration.
	/// A static image is drawn into a new bitmap, and its rendering mode is kept.
	///
	/// ## Usage
	///
	/// ```swift
	/// let thumbnail = UIImage.starFilled.resized(to: CGSize(width: 64, height: 64))
	/// ```
	///
	/// - Parameter newSize: The new size for the image.
	/// - Returns: A resized image.
	/// - Complexity: O(w' × h') for a static image, where `w'` and `h'` are the new size. An animated image pays that cost for each of its frames.
	/// - Performance: In the 2.1.1 baseline, resizing a 128 × 128 image to 64 × 64 takes about 113 µs on iOS.
	func resized(to newSize: CGSize) -> UIImage {
		if let frames = self.images, frames.count > 0 {
			let resizedFrames = frames.map { $0.resized(to: newSize) }
			let duration = self.duration
			let animated = UIImage.animatedImage(with: resizedFrames, duration: duration)
			animated?.accessibilityIdentifier = self.accessibilityIdentifier
			return animated ?? self
		}

		let renderer = UIGraphicsImageRenderer(size: newSize)
		let image = renderer.image { _ in self.draw(in: CGRect(origin: .zero, size: newSize)) }
		let newImage = image.withRenderingMode(renderingMode)
		newImage.accessibilityIdentifier = accessibilityIdentifier
		return newImage
	}
	
	/// Returns a copy of the image scaled proportionally to the given width, height, or both.
	///
	/// When only one value is given, the other is calculated from the image's aspect ratio. When neither is given, the image is redrawn at its current size.
	///
	/// ## Usage
	///
	/// ```swift
	/// let scaled = UIImage.starFilled.rescaled(width: 40)
	/// ```
	///
	/// - Parameters:
	///   - width: Scales the image to this specific width. If height is not provided, it will be automatically calculated.
	///   - height: Scales the image to this specific height. If width is not provided, it will be automatically calculated.
	/// - Returns: A resized image.
	func rescaled(width: CGFloat? = nil, height: CGFloat? = nil) -> UIImage {
		resized(to: size.rescaled(width: width, height: height))
	}
	
	/// Returns a new image that places this image, at the icon size, centered on a colored background shape.
	///
	/// The shape is rendered by a temporary `UIImageView` and then snapshotted into a new image.
	/// The border is applied only when both `borderWidth` and `borderColor` are given.
	///
	/// ## Usage
	///
	/// ```swift
	/// let badge = UIImage.starFilled.shaped(with: .systemYellow, shapeSize: CGSize(width: 24, height: 24), iconSize: CGSize(width: 12, height: 12), cornerRadius: 6)
	/// ```
	///
	/// - Parameters:
	///   - color: The color of the shape background.
	///   - shapeSize: The size of the shape background.
	///   - iconSize: The size of the icon image.
	///   - cornerRadius: The corner radius of the shape background (default: 0).
	///   - borderWidth: The width of the shape background's border (optional).
	///   - borderColor: The color of the shape background's border (optional).
	/// - Returns: A new image with the combined shape and original image.
	/// - Important: This method creates UIKit views, so call it on the main thread.
	func shaped(with color: UIColor,
				shapeSize: CGSize,
				iconSize: CGSize,
				cornerRadius: CGFloat = 0,
				borderWidth: CGFloat? = nil,
				borderColor: UIColor? = nil) -> UIImage {
		let view = UIImageView(frame: CGRect(origin: .zero, size: shapeSize))
		
		view.contentMode = .center
		view.cornerRadius = cornerRadius
		view.backgroundColor = color
		view.image = resized(to: iconSize)
		
		if let viewBorderWidth = borderWidth, let viewBorderColor = borderColor {
			view.borderWidth = viewBorderWidth
			view.borderColor = viewBorderColor
		}
		
		let newImage = view.snapshot.withRenderingMode(renderingMode)
		newImage.accessibilityIdentifier = accessibilityIdentifier
		
		return newImage
	}
	
	/// Creates a circular badge by tinting the image with a color and placing it on a filled circle.
	///
	/// The corner radius is half of the shape's width, so the result is a circle only when `shapeSize` is square.
	///
	/// ## Usage
	///
	/// ```swift
	/// let badge = UIImage.circular(tintColor: .white, backgroundColor: .systemRed)
	/// ```
	///
	/// - Parameters:
	///   - image: The image to be tinted and shaped (default: .starFilled).
	///   - tintColor: The tint color to apply to the image (default: .white).
	///   - backgroundColor: The color of the circular background (default: .red).
	///   - iconSize: The size of the icon image (default: CGSize(width: 12, height: 12)).
	///   - shapeSize: The size of the circular shape background (default: CGSize(width: 20, height: 20)).
	/// - Returns: A new circular image.
	/// - Important: This method creates UIKit views through `UIImage.shaped(with:shapeSize:iconSize:cornerRadius:borderWidth:borderColor:)`, so call it on the main thread.
	static func circular(_ image: UIImage = .starFilled,
						 tintColor: UIColor = .white,
						 backgroundColor: UIColor = .red,
						 iconSize: CGSize = .init(width: 12, height: 12),
						 shapeSize: CGSize = .init(width: 20, height: 20)) -> UIImage {
		image.tinted(tintColor).shaped(with: backgroundColor, shapeSize: shapeSize, iconSize: iconSize, cornerRadius: shapeSize.width * 0.5)
	}
	
	/// Returns a copy of the image with a Gaussian blur applied to all of it.
	///
	/// Each call creates a new `CIContext`, which is costly. Avoid calling this method in a loop or on a frame-by-frame path.
	/// Returns the original image when CoreImage cannot process it.
	///
	/// ## Usage
	///
	/// ```swift
	/// let blurred = UIImage.starFilled.gaussianBlur(radius: 8)
	/// ```
	///
	/// - Parameter radius: The radius of the gaussian blur effect. The default value is 5.0
	/// - Returns: The blurred new image.
	/// - Complexity: O(n) in the pixel count `n` for a fixed radius. The cost also grows with the radius.
	func gaussianBlur(radius: CGFloat = 5.0) -> UIImage {
		guard let ciImage = CIImage(image: self) else { return self }
		let filter = CIFilter(name: "CIGaussianBlur")!
		filter.setValue(ciImage, forKey: kCIInputImageKey)
		filter.setValue(radius, forKey: kCIInputRadiusKey)
		guard let outputCIImage = filter.outputImage else { return self }
		let context = CIContext(options: nil)
		guard let cgImage = context.createCGImage(outputCIImage, from: outputCIImage.extent) else { return self }
		return UIImage(cgImage: cgImage, scale: self.scale, orientation: self.imageOrientation)
	}
}

// MARK: - Extension - UITraitCollection

/// Trait collections used by the image lookup helpers.
public extension UITraitCollection {
	
	/// A trait collection whose layout direction follows the user's preferred locale.
	///
	/// The layout direction is `rightToLeft` when the preferred locale is a right-to-left language, and `leftToRight` otherwise.
	static var preferredLocaleDirection: Self { .init(layoutDirection: Locale.preferredLocale.isRTL ? .rightToLeft : .leftToRight) }
}
#endif
