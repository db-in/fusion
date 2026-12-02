//
//  Created by Diney Bomfim on 11/12/26.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import UIKit
import SwiftUI

// MARK: - Type - AnimatedImageView

/// A SwiftUI wrapper that shows a multi-frame `UIImage`, such as an animated GIF, in a `UIImageView`.
///
/// The view hosts a `UIImageView`, so UIKit plays the frames of an animated image on its own. SwiftUI does not re-evaluate the body for each frame.
/// Choose it over a plain SwiftUI image when the `UIImage` has an `images` array, which `UIImage.images(gifData:)` and
/// `UIImage.animatedImage(with:duration:)` produce.
///
/// ```text
/// AnimatedImageView(image:)
/// │
/// ├─ makeUIView ─────► UIImageView(image:)
/// │                    aspect fit, clipped, low compression resistance
/// │                    UIKit plays image.images on a timer
/// │
/// └─ updateUIView ───► image is a different object? ── yes ──► imageView.image = image
///                      │
///                      └─► superview.setConstraintsFitting(child:)
/// ```
///
/// ## Usage
///
/// ```swift
/// import SwiftUI
///
/// struct LoadingBadge: View {
///     let frames: [UIImage]
///
///     var body: some View {
///         AnimatedImageView(image: UIImage.animatedImage(with: frames, duration: 1.2) ?? frames[0])
///             .frame(width: 80, height: 80)
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. ``makeUIView(context:)`` creates a `UIImageView` with the image, the `scaleAspectFit` content mode, and clipping on.
/// 2. Compression resistance is lowered to `defaultLow` on both axes, so the parent's constraints decide the size.
/// 3. ``updateUIView(_:context:)`` assigns the image only when it is a different object, which avoids a redundant redraw.
/// 4. ``updateUIView(_:context:)`` then fits the image view to its superview. Each call replaces the matching constraints from earlier calls, so they do not stack.
///
/// ## Thread safety
///
/// SwiftUI calls both representable methods on the main thread, so the `UIImageView` is only touched there.
/// The `UIImage` is immutable and can be shared safely with other threads.
///
/// ## Performance
///
/// The baseline has no measurement for this view. Frame playback runs inside UIKit, so SwiftUI does not update per frame.
/// Each SwiftUI update costs one identity check and one constraint replacement. Neither depends on the number of frames.
///
/// - Complexity: O(1) per update. The frames are not iterated, and the number of constraints is fixed.
/// - Important: The view plays frames only when the image has an `images` array. A still image shows its single frame.
/// - Important: The constraints are applied to the superview. Without a superview, the image view is not fitted.
/// - SeeAlso: `UIImage.images(gifData:)`, `UIView.setConstraintsFitting(child:edges:)`
struct AnimatedImageView: UIViewRepresentable {
	
	let image: UIImage
	
	/// Creates the `UIImageView` that displays the image.
	///
	/// The image view uses `scaleAspectFit`, clips to its bounds, and lowers compression resistance on both axes to `defaultLow`,
	/// so the constraints of the parent decide its size.
	///
	/// - Parameter context: The representable context. It is not used by this view.
	/// - Returns: A `UIImageView` that shows ``AnimatedImageView/image``.
	func makeUIView(context: Context) -> UIImageView {
		let imageView = UIImageView(image: image)
		imageView.contentMode = .scaleAspectFit
		imageView.clipsToBounds = true
		imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
		return imageView
	}
	
	/// Updates the image view when the image changes, then fits it to its superview.
	///
	/// The image is assigned only when it is a different object. Constraints are refitted on every call, which replaces the ones from earlier calls.
	///
	/// - Parameters:
	///   - imageView: The `UIImageView` created by ``makeUIView(context:)``.
	///   - context: The representable context. It is not used by this view.
	func updateUIView(_ imageView: UIImageView, context: Context) {
		if imageView.image !== image {
			imageView.image = image
		}
		imageView.superview?.setConstraintsFitting(child: imageView)
	}
}

#Preview("Animated Image") {
	let frames: [UIImage] = [UIColor.systemRed, .systemGreen, .systemBlue].map { color in
		UIGraphicsImageRenderer(size: .init(width: 80, height: 80)).image { context in
			color.setFill()
			context.fill(.init(x: 0, y: 0, width: 80, height: 80))
		}
	}
	
	return AnimatedImageView(image: UIImage.animatedImage(with: frames, duration: 1.2) ?? frames[0])
		.frame(width: 80, height: 80)
}
#endif
