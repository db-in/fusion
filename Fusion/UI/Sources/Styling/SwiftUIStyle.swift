//
//  Created by Diney Bomfim on 6/30/23.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import UIKit
import SwiftUI

// MARK: - Extension - UIView

/// Adds SwiftUI-friendly edge insets, computed properties, and arithmetic to `EdgeInsets`.
public extension EdgeInsets {
	
	/// The sum of the top and bottom insets.
	///
	/// - Complexity: O(1).
	var vertical: CGFloat { top + bottom }
	
	/// The sum of the leading and trailing insets.
	///
	/// - Complexity: O(1).
	var horizontal: CGFloat { leading + trailing }
	
	/// The insets with the top and bottom swapped, and the leading and trailing swapped.
	///
	/// ```swift
	/// let mirrored = EdgeInsets(top: 8, leading: 16, bottom: 0, trailing: 4).flipped
	/// ```
	///
	/// - Complexity: O(1).
	var flipped: EdgeInsets { EdgeInsets(top: bottom, leading: trailing, bottom: top, trailing: leading) }
	
	/// The insets with each finite value kept, and each non-finite value replaced with a finite one.
	///
	/// Each inset is passed through `CGFloat.finite`. See that property for the exact replacement values.
	///
	/// - Complexity: O(1).
	var finite: EdgeInsets { .init(top: top.finite, leading: leading.finite, bottom: bottom.finite, trailing: trailing.finite) }
	
	/// Creates insets with the same value on all four edges.
	///
	/// ```swift
	/// let padding = EdgeInsets(all: 12)
	/// ```
	///
	/// - Parameter all: The inset for every edge.
	/// - Complexity: O(1).
	init(all: CGFloat) { self.init(top: all, leading: all, bottom: all, trailing: all) }
	
	/// Creates insets with a value for the horizontal and vertical axes.
	///
	/// ```swift
	/// let card = EdgeInsets(horizontal: 16, vertical: 8)
	/// ```
	///
	/// - Parameters:
	///   - horizontal: The inset for the leading and trailing edges. The default is `0`.
	///   - vertical: The inset for the top and bottom edges. The default is `0`.
	/// - Complexity: O(1).
	init(horizontal: CGFloat = 0, vertical: CGFloat = 0) { self.init(top:vertical, leading: horizontal, bottom: vertical, trailing: horizontal) }
	
	/// Insets with zero on every edge.
	///
	/// - Complexity: O(1).
	static var zero: Self { .init(all: 0) }
	
	/// Adds two sets of insets edge by edge.
	///
	/// - Parameters:
	///   - lhs: The first set of insets.
	///   - rhs: The second set of insets.
	/// - Returns: A new set of insets with each edge equal to the sum of the matching edges.
	/// - Complexity: O(1).
	static func + (lhs: Self, rhs: Self) -> Self {
		.init(top: lhs.top + rhs.top, leading: lhs.leading + rhs.leading, bottom: lhs.bottom + rhs.bottom, trailing: lhs.trailing + rhs.trailing)
	}
}

// MARK: - Extension - UIView

/// Bridges `UIView` into SwiftUI: snapshots as `Image` and SwiftUI modifiers applied to a view.
public extension UIView {
	
	/// A SwiftUI `Image` of the view's current appearance, sized to the view's frame.
	///
	/// ```swift
	/// let cardView = UILabel()
	/// cardView.text = "Card"
	/// let thumbnail = cardView.uiSnapshot()
	/// ```
	///
	/// - Returns: An `Image` containing a bitmap of the view.
	/// - Complexity: O(w × h), where w and h are the view's width and height in pixels, because every pixel is drawn.
	/// - Important: Rendering reads the view's layer, so call it on the main thread.
	func uiSnapshot() -> Image {
		Image(size: frame.size) { self }
	}
	
	/// A SwiftUI `Image` of the view drawn in the given interface style.
	///
	/// The method sets `UIView.interfaceStyle` to `theme` before the snapshot is taken, and the view keeps that style afterward.
	///
	/// ```swift
	/// let cardView = UILabel()
	/// cardView.text = "Card"
	/// let darkThumbnail = cardView.uiSnapshot(theme: .dark)
	/// ```
	///
	/// - Parameter theme: The interface style to draw the view in.
	/// - Returns: An `Image` containing a bitmap of the view in the given style.
	/// - Complexity: O(w × h), where w and h are the view's width and height in pixels, because every pixel is drawn.
	/// - Important: The style override stays on the view. Call this on the main thread.
	func uiSnapshot(theme: UIUserInterfaceStyle) -> Image {
		Image(size: frame.size) {
			self.interfaceStyle = theme
			return self
		}
	}
	
	/// Applies a SwiftUI `ViewModifier` to the view and returns the UIKit view that hosts the result.
	///
	/// The view is wrapped in a SwiftUI container, the modifier is applied to it, and the container is hosted in a new `UIHostingController`. The view is then embedded in that host.
	/// The host is not cached, so each call creates a new one.
	///
	/// ```swift
	/// struct Tinted: ViewModifier {
	///     func body(content: Content) -> some View { content.foregroundStyle(.tint) }
	/// }
	///
	/// let badgeView = UILabel()
	/// let hosted = badgeView.modifier(Tinted())
	/// ```
	///
	/// - Parameter modifier: The `ViewModifier` to apply.
	/// - Returns: The hosting view that contains the modified view.
	/// - Complexity: O(1) to build the SwiftUI tree, plus the cost of the SwiftUI layout when the view is displayed.
	/// - Important: UIKit requires this call on the main thread. The view is moved into the new host, so the original superview no longer contains it.
	func modifier<T: ViewModifier>(_ modifier: T) -> UIView {
		ZStack {
			UIKitView { self }
		}
		.frame(idealWidth: frame.width, maxWidth: .infinity, idealHeight: frame.height, maxHeight: .infinity, alignment: .center)
		.modifier(modifier)
		.uiHost(cached: false).view
	}
}

// MARK: - Extension - UIViewController

/// Adds background and sizing helpers to `UIViewController`.
public extension UIViewController {

	/// The view controller with a clear background.
	///
	/// ```swift
	/// let host = UIHostingController(rootView: Text("Overlay")).transparent
	/// ```
	///
	/// - Complexity: O(1).
	var transparent: Self { background(.clear) }
	
	/// Returns the same view controller, without changing its size.
	///
	/// The sizing code is commented out in the implementation, so this property currently returns `self` unchanged.
	/// It does not set `UIViewController.preferredContentSize`. Set that property yourself when you need a fixed content size.
	///
	/// ```swift
	/// let controller = UIHostingController(rootView: Text("Content")).autoSized
	/// ```
	///
	/// - Returns: The same view controller for chaining.
	/// - Complexity: O(1).
	/// - Important: Because the implementation is a no-op, reading this property has no visible effect.
	var autoSized: Self {
		return self
	}
	
	/// Sets the background color of the view controller's view.
	///
	/// - Parameter color: The color to set.
	/// - Returns: The same view controller, for chaining.
	/// - Complexity: O(1).
	/// - Important: UIKit requires this call on the main thread.
	func background(_ color: UIColor) -> Self {
		view.backgroundColor = color
		return self
	}
}

// MARK: - Extension - View

/// Converts SwiftUI views to UIKit hosts, presents them over the window, and hides the navigation bar.
public extension View {
	
	/// A cached `UIView` hosting this SwiftUI view, with a clear background.
	///
	/// The host is stored in ``InMemoryCache`` under a key made from the view's type name. Later reads of the same type return the same view.
	/// Use `View.uiHost(cached:)` with `cached: false` when you need a separate, non-cached view.
	///
	/// ```swift
	/// let uiView = Text("Profile").uiView
	/// ```
	///
	/// - Complexity: O(1) on a cache hit, using the lookup cost of `InMemoryCache.getOrSet`. On a miss, a new hosting controller is created.
	/// - Important: The cache key is the type name, so every instance of the same view type shares one hosted view, and its root view is the one from the first call.
	///   The hosting controller is not stored, so only the view is kept.
	var uiView: UIView {
		InMemoryCache.getOrSet(key: "View-\(Self.self)", newValue: UIHostingController(rootView: self).transparent.view) ?? .init()
	}
	
	/// A `UIHostingController` that wraps this SwiftUI view, with a clear background.
	///
	/// When `cached` is `true`, the controller is stored in ``InMemoryCache`` under a key made from the view's type name, and later calls return the stored controller.
	/// When `cached` is `false`, a new controller is created on each call.
	///
	/// ```swift
	/// let host = Text("Profile").uiHost(cached: false)
	/// ```
	///
	/// - Parameter cached: A Boolean value indicating whether the controller is cached for later calls. The default is `true`.
	/// - Returns: A `UIHostingController` for this view.
	/// - Complexity: O(1) on a cache hit when `cached` is `true`. Otherwise O(1) to create the controller.
	/// - Important: With `cached` set to `true`, every instance of the same view type shares one controller, and its root view is the one from the first call.
	///   UIKit requires this call on the main thread.
	func uiHost(cached: Bool = true) -> UIHostingController<Self> {
		guard cached else { return .init(rootView: self).autoSized.background(.clear) }
		return InMemoryCache.getOrSet(key: "Host-\(Self.self)", newValue: .init(rootView: self).autoSized.transparent) ?? .init(rootView: self).autoSized.transparent
	}
	
	/// Presents the view over the key window.
	///
	/// When `preferredHeight` is `nil`, the style is modal, and the edge is `.top` or `.bottom`, the view is sized to its content.
	/// In every other case, the view is hosted without a content-based layout, and `preferredHeight`, when set, fixes the sheet's height.
	///
	/// ```swift
	/// Text("Settings").presentOverWindow(style: .pageSheet, from: .bottom, preferredHeight: 420)
	/// ```
	///
	/// - Parameters:
	///   - style: The modal presentation style to use. The default is `.none`.
	///   - side: The edge of the screen to present the view from. The default is `.bottom`.
	///   - preferredHeight: The preferred height of the presented view. The default is `nil`, which uses the content's height.
	/// - Complexity: O(1) to create the host. The layout cost is paid when the presentation is shown.
	/// - Important: UIKit requires this call on the main thread.
	func presentOverWindow(style: UIModalPresentationStyle = .none, from side: UIRectEdge = .bottom, preferredHeight: CGFloat? = nil) {
		guard preferredHeight == nil, style.isModal, side.isVertical else {
			uiHost(cached: false).presentOverWindow(style: style, from: side, preferredHeight: preferredHeight)
			return
		}
		
		UIHostingController(rootView: PresentationLayout { self })
			.background(.clear)
			.presentOverWindow(style: style, from: side)
	}
	
	/// Hides or shows the native navigation bar for this view.
	///
	/// This wraps `toolbar(_:for:)` with `.navigationBar`, so the change applies to the navigation stack that contains the view.
	///
	/// ```swift
	/// Text("Reader").hideNavigationBar()
	/// ```
	///
	/// - Parameter value: A Boolean value indicating whether the bar is hidden. Pass `true` to hide it and `false` to show it. The default is `true`.
	/// - Returns: The view with the navigation bar visibility set.
	/// - Complexity: O(1).
	func hideNavigationBar(_ value: Bool = true) -> some View {
		toolbar(value ? .hidden : .visible, for: .navigationBar)
	}
}

// MARK: - Extension - UIHostingController

extension UIHostingController : PresentationSizing {
	
	func presentationHeight(fitting width: CGFloat, maxHeight: CGFloat) -> CGFloat {
		let insets = view.safeAreaInsets
		let height = sizeThatFits(in: CGSize(width: width, height: maxHeight + insets.top + insets.bottom)).height
		return max(0, height - insets.top - insets.bottom)
	}
	
	func preparePresentationSizing() -> CGFloat? {
		safeAreaRegions = .container
		let explicitHeight = sizingOptions.contains(.preferredContentSize) ? 0 : preferredContentSize.height
		sizingOptions.insert(.preferredContentSize)
		return explicitHeight > 0 ? explicitHeight : nil
	}
}

// MARK: - Type - PresentationLayout

private struct PresentationLayout : Layout {
	
	func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
		let ideal = subviews.reduce(CGSize.zero) { result, subview in
			let size = subview.sizeThatFits(.init(width: proposal.width, height: nil))
			return CGSize(width: max(result.width, size.width), height: max(result.height, size.height))
		}
		return CGSize(width: proposal.width ?? ideal.width, height: min(ideal.height, proposal.height ?? ideal.height))
	}
	
	func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
		let point = CGPoint(x: bounds.midX, y: bounds.minY)
		
		subviews.forEach {
			let ideal = $0.sizeThatFits(.init(width: bounds.width, height: nil)).height
			let fitted = $0.sizeThatFits(.init(width: bounds.width, height: bounds.height)).height
			let height = fitted > ideal ? bounds.height : min(ideal, bounds.height)
			$0.place(at: point, anchor: .top, proposal: .init(width: bounds.width, height: height))
		}
	}
}

// MARK: - Type - UIKitView

/// A SwiftUI view that displays an existing `UIView` inside a SwiftUI hierarchy.
///
/// `UIKitView` lets you use a UIKit view that you already built, such as a map, a web view, or a legacy control, anywhere a SwiftUI `View` is expected.
/// The builder runs during initialization, and SwiftUI keeps the view it makes first, so the same `UIView` instance is shown on every update. Choose it over a `UIViewRepresentable` of your own when the view is already built and needs no state.
///
/// ```text
/// UIKitView { builder() }
///      |
///      v
/// makeUIView -> returns view (same instance)
///      |
/// updateUIView -> pins view to superview with setConstraintsFitting(child:)
/// ```
///
/// ## Usage
///
/// ```swift
/// struct MapCard: View {
///     let mapView: UIView
///
///     var body: some View {
///         UIKitView { mapView }
///             .frame(height: 240)
///             .clipShape(RoundedRectangle(cornerRadius: 16))
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `init(_:)` calls the builder once and stores the result in ``view``.
/// 2. `makeUIView(context:)` returns that stored instance, so SwiftUI hosts the same view on every update.
/// 3. `updateUIView(_:context:)` pins the view to its superview's edges with `setConstraintsFitting(child:)`, when a superview exists.
///
/// ## Thread safety
///
/// SwiftUI calls every method of this type on the main actor, so the stored view is only touched there. The builder runs on the thread that creates the struct,
/// so create the value on the main thread when the builder creates UIKit views.
///
/// - Complexity: O(1) per update, plus the constant cost of the constraint call.
/// - Important: The view is created once, so later changes made to the captured values inside the builder do not rebuild it.
/// - SeeAlso: ``UIKitViewController``, `UIView.uiSnapshot()`.
public struct UIKitView<T : UIView>: UIViewRepresentable {

// MARK: - Properties
	
	/// The UIKit view that this SwiftUI view displays.
	public let view: T
	
// MARK: - Constructors
	
	/// Creates a SwiftUI view that displays the view returned by the builder.
	///
	/// - Parameter builder: A closure that returns the `UIView` to display. It runs during initialization, which SwiftUI can repeat when it creates a new value.
	/// - Complexity: O(1) plus the cost of the builder.
	public init(_ builder: @escaping () -> T) { view = builder() }
	
// MARK: - Exposed Methods
	
	/// Returns the stored view for SwiftUI to display.
	///
	/// - Parameter context: The representable context. Not used.
	/// - Returns: The view created by the builder.
	/// - Complexity: O(1).
	public func makeUIView(context: Context) -> UIView { view }
	
	/// Pins the view to its superview's edges, when a superview exists.
	///
	/// - Parameters:
	///   - view: The view to update.
	///   - context: The representable context. Not used.
	/// - Complexity: O(1), since a fixed number of constraints is created.
	/// - Important: Each update adds constraints again, so the view's constraints may grow if SwiftUI updates it often.
	public func updateUIView(_ view: UIView, context: Context) { view.superview?.setConstraintsFitting(child: view) }
}

// MARK: - Type - UIKitViewController

/// A SwiftUI view that displays an existing `UIViewController` inside a SwiftUI hierarchy.
///
/// `UIKitViewController` embeds a view controller, along with its child view controllers and navigation, in a SwiftUI layout.
/// Use it when a screen is already built as a view controller, and it is simpler to reuse than to rewrite in SwiftUI.
/// SwiftUI keeps the controller that it makes first, and does not replace it on later updates.
///
/// ```text
/// UIKitViewController { builder() }
///      |
///      v
/// makeUIViewController -> returns controller (same instance)
///      |
/// updateUIViewController -> no-op
/// ```
///
/// ## Usage
///
/// ```swift
/// struct LegacyScreen: View {
///     let controller: UIViewController
///
///     var body: some View {
///         UIKitViewController { controller }
///             .ignoresSafeArea()
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `init(_:)` calls the builder once and stores the result in ``viewController``.
/// 2. `makeUIViewController(context:)` returns that stored controller, so SwiftUI keeps the same instance.
/// 3. `updateUIViewController(_:context:)` does nothing.
///
/// ## Thread safety
///
/// SwiftUI calls every method of this type on the main actor. The builder runs on the thread that creates the struct,
/// so create the value on the main thread when the builder creates view controllers.
///
/// - Complexity: O(1) per update, since the update does nothing.
/// - Important: The builder runs during initialization, so SwiftUI may run it again when it creates a new value, even though SwiftUI keeps the first controller. Keep the builder cheap.
/// - SeeAlso: ``UIKitView``, ``UserFlow``.
public struct UIKitViewController<T : UIViewController>: UIViewControllerRepresentable {
	
	/// The view controller that this SwiftUI view displays.
	public let viewController: T

	/// Creates a SwiftUI view that displays the view controller returned by the builder.
	///
	/// - Parameter builder: A closure that returns the `UIViewController` to display. It runs during initialization, which SwiftUI can repeat when it creates a new value.
	/// - Complexity: O(1) plus the cost of the builder.
	public init(_ builder: @escaping () -> T) { viewController = builder() }

// MARK: - UIViewControllerRepresentable
	
	/// Returns the stored view controller for SwiftUI to display.
	///
	/// - Parameter context: The representable context. Not used.
	/// - Returns: The view controller created by the builder.
	/// - Complexity: O(1).
	public func makeUIViewController(context: Context) -> T { viewController }

	/// Does nothing, because the view controller is not changed on updates.
	///
	/// - Parameters:
	///   - uiViewController: The view controller to update. Not used.
	///   - context: The representable context. Not used.
	/// - Complexity: O(1).
	public func updateUIViewController(_ uiViewController: T, context: UIViewControllerRepresentableContext<UIKitViewController<T>>) { return }
}

// MARK: - Extension - Image

/// Creates SwiftUI images from UIKit views.
public extension Image {
	
	/// Creates a SwiftUI `Image` from a snapshot of a UIKit view, rendered at the given size.
	///
	/// The view returned by `snapshot` is resized to `size` before it is drawn. The closure runs once, during initialization.
	///
	/// ```swift
	/// let badgeView = UILabel()
	/// badgeView.text = "4"
	/// let badge = Image(size: CGSize(width: 48, height: 48)) {
	///     badgeView
	/// }
	/// ```
	///
	/// - Parameters:
	///   - size: The size of the image.
	///   - snapshot: A closure that returns the view to draw. The view's frame is changed to `size`.
	/// - Complexity: O(w × h), where w and h are the size in pixels, because every pixel is drawn.
	/// - Important: UIKit requires this initializer on the main thread.
	init<T : UIView>(size: CGSize, snapshot: @escaping () -> T) {
		let view = snapshot()
		view.frame = .init(origin: .zero, size: size)
		self.init(uiImage: view.snapshot)
	}
}

// MARK: - Extension - UIImage

/// Converts `UIImage` to a SwiftUI `Image`.
public extension UIImage {
	
	/// A SwiftUI `Image` that displays this image.
	///
	/// ```swift
	/// let icon = UIImage(named: "logo")!.suiImage
	/// ```
	///
	/// - Complexity: O(1).
	var suiImage: SwiftUI.Image { .init(uiImage: self) }
}

// MARK: - Extension - UIColor

/// Converts `UIColor` to a SwiftUI `Color`, with a cache.
public extension UIColor {
	
	private struct SUIColorKey : Hashable {
		let color: UIColor
		let style: Int
		let contrast: Int
	}
	
	private static let suiColorLimit: Int = 512
	
	private static let suiColorCache = ThreadSafe<[SUIColorKey : SwiftUI.Color]>(wrappedValue: [:])
	
	/// A SwiftUI `Color` with the same color in the sRGB color space.
	///
	/// The result depends on the current user interface style and accessibility contrast from `UITraitCollection.current`, because the color is resolved for them.
	/// Each combination of color, style, and contrast is cached. When the cache holds 512 entries, it is cleared completely.
	///
	/// ```swift
	/// Circle().fill(UIColor.systemTeal.suiColor)
	/// ```
	///
	/// - Complexity: O(1) on a cache hit. On a miss, the color is converted once.
	/// - Important: The cache is guarded by `ThreadSafe`. Call this on the main thread, because `UITraitCollection.current` reflects the traits of the main thread's UI.
	var suiColor: SwiftUI.Color {
		let traits = UITraitCollection.current
		let key = SUIColorKey(color: self, style: traits.userInterfaceStyle.rawValue, contrast: traits.accessibilityContrast.rawValue)
		if let cached = Self.suiColorCache.mutate({ $0[key] }) { return cached }
		let ciColor = CIColor(color: self)
		let color = Color(.sRGB, red: ciColor.red, green: ciColor.green, blue: ciColor.blue, opacity: ciColor.alpha)
		Self.suiColorCache.mutate {
			if $0.count >= Self.suiColorLimit { $0.removeAll(keepingCapacity: true) }
			$0[key] = color
		}
		return color
	}
}

// MARK: - Extension - UIFont

/// Converts `UIFont` to a SwiftUI `Font`.
public extension UIFont {
	
	/// A SwiftUI `Font` backed by the same CoreText font.
	///
	/// The SwiftUI font is a copy of the font at the moment of conversion, so it does not follow later changes to the `UIFont`.
	///
	/// ```swift
	/// Text("Hello").font(UIFont.preferredFont(forTextStyle: .title1).suiFont)
	/// ```
	///
	/// - Complexity: O(1).
	var suiFont: SwiftUI.Font { .init(self as CTFont) }
}

// MARK: - Extension - Font

/// Exposes the Dynamic Type styles from `UIFont` as SwiftUI `Font` values.
public extension Font {
	
	/// The SwiftUI version of `UIFont.title1`. It is computed once, the first time it is read.
	static var title1: Font = UIFont.title1.suiFont
	
	/// The SwiftUI version of `UIFont.title2`. It is computed once, the first time it is read.
	static var title2: Font = UIFont.title2.suiFont
	
	/// The SwiftUI version of `UIFont.title3`. It is computed once, the first time it is read.
	static var title3: Font = UIFont.title3.suiFont
	
	/// The SwiftUI version of `UIFont.headline`. It is computed once, the first time it is read.
	static var headline: Font = UIFont.headline.suiFont
	
	/// The SwiftUI version of `UIFont.subheadline`. It is computed once, the first time it is read.
	static var subheadline: Font = UIFont.subheadline.suiFont
	
	/// The SwiftUI version of `UIFont.body`. It is computed once, the first time it is read.
	static var body: Font = UIFont.body.suiFont
	
	/// The SwiftUI version of `UIFont.callout`. It is computed once, the first time it is read.
	static var callout: Font = UIFont.callout.suiFont
	
	/// The SwiftUI version of `UIFont.footnote`. It is computed once, the first time it is read.
	static var footnote: Font = UIFont.footnote.suiFont
	
	/// The SwiftUI version of `UIFont.caption1`. It is computed once, the first time it is read.
	static var caption1: Font = UIFont.caption1.suiFont
	
	/// The SwiftUI version of `UIFont.caption2`. It is computed once, the first time it is read.
	static var caption2: Font = UIFont.caption2.suiFont
}

// MARK: - Extension - UserFlow

/// Displays a `UserFlow` inside SwiftUI.
public extension UserFlow {
	
	/// A SwiftUI view that shows the flow's current view controller.
	///
	/// The view is built with ``UIKitViewController``, so the flow's `mapped` controller is displayed as a SwiftUI view.
	///
	/// ```swift
	/// struct OnboardingScreen: View {
	///     let onboardingFlow: UserFlow
	///
	///     var body: some View {
	///         onboardingFlow.uiView
	///     }
	/// }
	/// ```
	///
	/// - Complexity: O(1) to build the view. The controller is created by the flow's `mapped` property when SwiftUI displays it.
	/// - Important: The flow's view controller is created when SwiftUI displays the view, so UIKit requires that work on the main thread.
	@ViewBuilder var uiView: some View { UIKitViewController { mapped } }
}

// MARK: - Type - AsyncImageCached

/// A SwiftUI view that loads an image from a URL, reuses cached copies, and shows a placeholder while it loads.
///
/// `AsyncImageCached` uses `ImagePipeline` to load images. The pipeline keeps decoded images in memory, stores downloads in a URL cache, and can decode a
/// smaller version of the image. Choose it over SwiftUI's `AsyncImage` when repeated views should reuse decoded images, or when large images should be
/// downsampled before they are kept in memory. If a copy is already in the memory cache, it appears on the first frame, without a placeholder.
///
/// ```text
/// init
///   |-- cached(url:maxPixelSize:) --> image ready now
///   |
/// .task(id: loadKey)
///   |-- cached? -----------------> image
///   |-- image(url:maxPixelSize:storage:) --> image (or nil)
///   v
/// body: AnimatedImageView | content(Image) | placeholder
/// ```
///
/// ## Usage
///
/// ```swift
/// struct AvatarView: View {
///     let url: String
///
///     var body: some View {
///         AsyncImageCached(url, maxPixelSize: 128) { image in
///             image
///                 .resizable()
///                 .scaledToFill()
///         } placeholder: {
///             Color.gray.opacity(0.2)
///         }
///         .frame(width: 64, height: 64)
///         .clipShape(Circle())
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `init` reads the memory cache synchronously with `ImagePipeline.shared.cached(url:maxPixelSize:)`, and stores any hit in `@State`.
/// 2. The `.task(id:)` modifier runs `load()` for each new `url` and `maxPixelSize` combination.
/// 3. `load()` returns at once when the pipeline has the image in memory. Otherwise, it clears an image that belongs to a different URL and awaits `ImagePipeline.image(url:maxPixelSize:storage:)`.
/// 4. The result is stored in `@State` unless the task was cancelled.
/// 5. `body` shows `AnimatedImageView` for animated images, `content` for still images, and `placeholder` while no image is available.
///
/// ## Thread safety
///
/// The view and its `@State` are used on the main actor. `ImagePipeline` is an actor, so the download and decode run off the main actor.
/// The memory cache read in `init` is `nonisolated`, so it can be called from any thread, and results come back to the main actor before `@State` is set.
///
/// ## Performance
///
/// Performance: `testMemoryCacheHit` measured about 104 ns per call on iPhone 17 (iOS baseline). The decode of a 1024 px image downsampled to 128 px took about 2.79 ms (`testDecodeDownsampled1024To128`).
/// A memory-cache hit costs the lookup only, while a miss pays for the download and the decode. Set `maxPixelSize` to the size you display, so that large images are decoded at a smaller size.
///
/// - Complexity: O(1) for a memory-cache hit. A miss costs the download and the decode, whose cost grows with the image's pixel count.
/// - Important: Pass `maxPixelSize` close to the displayed size, since the pipeline keys its memory cache by URL and size. When `maxPixelSize` is `nil`, the screen's maximum pixel size is used.
/// - SeeAlso: `ImagePipeline`, `TextConvertible.text`.
public struct AsyncImageCached<Content: View, Placeholder: View>: View {
	
	private let url: String?
	private let storage: URL?
	private let maxPixelSize: CGFloat
	private let content: ((Image) -> Content)?
	private let placeholder: (() -> Placeholder)?
	
	@State private var image: UIImage?
	
	private var loadKey: String { "\(url ?? "")#\(Int(maxPixelSize))" }
	
	/// Creates an image view that loads the image at the given URL.
	///
	/// If the image is already in the memory cache, it is shown immediately. The `content` closure receives the loaded image as a SwiftUI `Image`, and the
	/// `placeholder` closure is shown while the image loads or when the load fails.
	///
	/// - Parameters:
	///   - url: The URL of the image as a string. `nil` or an empty string shows the placeholder.
	///   - storage: The directory that receives a copy of the downloaded bytes. The default is `nil`, which writes no copy to a directory.
	///   - maxPixelSize: The largest side of the decoded image, in pixels. The default is the screen's maximum pixel size.
	///   - content: A closure that builds the view for a loaded still image. The default is `nil`, which shows nothing for loaded still images.
	///   - placeholder: A closure that builds the view shown while no image is available. The default is `nil`, which shows nothing.
	/// - Complexity: O(1) for the cache read. The network and decode work runs later, in `load()`.
	/// - Important: UIKit requires this initializer on the main thread.
	public init(_ url: String?,
				storage: URL? = nil,
				maxPixelSize: CGFloat? = nil,
				content: ((Image) -> Content)? = nil,
				placeholder: (() -> Placeholder)? = nil) {
		let pixels = maxPixelSize ?? ImagePipeline.screenMaxPixelSize
		self.url = url
		self.storage = storage
		self.maxPixelSize = pixels
		self.content = content
		self.placeholder = placeholder
		_image = State(initialValue: ImagePipeline.shared.cached(url: url ?? "", maxPixelSize: pixels))
	}
	
	private func load() async {
		let validURL = url ?? ""
		let pipeline = ImagePipeline.shared
		
		if let cached = pipeline.cached(url: validURL, maxPixelSize: maxPixelSize) {
			if image !== cached { image = cached }
			return
		}
		
		if image?.accessibilityIdentifier != validURL {
			image = nil
		}
		
		let loaded = await pipeline.image(url: validURL, maxPixelSize: maxPixelSize, storage: storage)
		guard !Task.isCancelled else { return }
		image = loaded
	}
	
	/// The view's content: the loaded image, or the placeholder while none is available.
	///
	/// Animated images are shown with `AnimatedImageView`, and still images are passed through `content`.
	/// The view reloads whenever `url` or `maxPixelSize` changes.
	///
	/// - Complexity: O(1) to build the body.
	public var body: some View {
		Group {
			if let image {
				if image.images != nil {
					AnimatedImageView(image: image)
						.accessibilityIdentifier(image.accessibilityIdentifier ?? "")
				} else {
					content?(Image(uiImage: image))
						.accessibilityIdentifier(image.accessibilityIdentifier ?? "")
				}
			} else {
				placeholder?()
			}
		}
		.task(id: loadKey) {
			await load()
		}
	}
}

#Preview("AsyncImageCached") {
	AsyncImageCached("https://picsum.photos/400/200") { image in
		image
			.resizable()
			.aspectRatio(contentMode: .fill)
	} placeholder: {
		Color.gray.opacity(0.3)
	}
	.frame(width: 300, height: 150)
	.clipped()
}

// MARK: - Type - TextConvertible

/// Converts `TextConvertible` values to SwiftUI text types.
public extension TextConvertible {
	
	/// The text as a SwiftUI `AttributedString`.
	///
	/// When the value is an `NSAttributedString`, its attributes are kept. Otherwise the plain ``content`` string is converted.
	///
	/// ```swift
	/// let attributed = "Total".styled(font: .body).attributedString
	/// ```
	///
	/// - Returns: An `AttributedString` suitable for SwiftUI `Text` views.
	/// - Complexity: O(n), where n is the number of characters, because the text is copied.
	var attributedString: AttributedString { (self as? NSAttributedString).map { .init($0) } ?? .init(content) }
	
	/// A SwiftUI `Text` view of the text, without an accessibility identifier.
	///
	/// Use this property when accessibility is set manually, or when no identifier is needed.
	///
	/// ```swift
	/// let label = "Settings".textWithoutAccessibility
	/// ```
	///
	/// - Returns: A `Text` view with the styled content.
	/// - Complexity: O(n), where n is the number of characters, because ``attributedString`` is built first.
	var textWithoutAccessibility: Text { .init(attributedString) }
	
	/// A SwiftUI `Text` view of the text, with the localization key as its accessibility identifier.
	///
	/// The identifier is the `originalKey` of the text, or an empty string when the text has no key. This matches the identifier that the UIKit `render(on:)` methods set.
	///
	/// ```swift
	/// let title = "Settings".text
	/// ```
	///
	/// - Returns: A `Text` view with the accessibility identifier applied.
	/// - Complexity: O(n), where n is the number of characters, because the text is built first.
	var text: some View { textWithoutAccessibility.accessibilityIdentifier(content.originalKey ?? "") }
}
#endif
