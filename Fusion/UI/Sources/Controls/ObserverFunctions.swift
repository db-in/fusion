//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

/// A namespace of typed key path names for the properties Fusion observes with key-value observing.
///
/// Passing these names instead of literal strings lets the compiler check each name against the property it refers to.
/// Each value is the output of `#keyPath`, so a rename in the code updates the name as well.
///
/// ```text
/// KeyPathName.scrollOffset  ─► "contentOffset"  (UIScrollView)
/// KeyPathName.viewFrame     ─► "frame"           (UIView)
/// KeyPathName.layerBounds   ─► "layer.bounds"    (UIView)
/// KeyPathName.layerPosition ─► "layer.position"  (UIView)
/// KeyPathName.clipsToBounds ─► "clipsToBounds"   (UIView)
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// final class ContentScrollView: UIScrollView {
///     override func didMoveToWindow() {
///         super.didMoveToWindow()
///         addObserverOnce(forKeyPath: KeyPathName.scrollOffset)
///     }
///
///     override func observeValue(forKeyPath keyPath: String?,
///                                of object: Any?,
///                                change: [NSKeyValueChangeKey : Any]?,
///                                context: UnsafeMutableRawPointer?) {
///         guard keyPath == KeyPathName.scrollOffset else { return }
///         print("Offset is now \(contentOffset)")
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. Each name is a `static var` string that the compiler produces from `#keyPath`. Reading it returns the stored string, with no runtime lookup.
/// 2. The names are passed to `addObserverOnce(forKeyPath:notifyAt:options:)` on `UIScrollView` and `UINavigationBar`.
///
/// ## Thread safety
///
/// The values are plain strings. Reading them is safe from any thread. Changing a `static var` is not synchronized, so
/// change these only on the main thread and before the observers are added.
///
/// - Complexity: O(1) to read each name.
/// - Important: These are `var` properties, so changing one later doesn't change observers that were already added.
/// - SeeAlso: `UIScrollView.addObserverOnce(forKeyPath:notifyAt:options:)`, `UINavigationBar.addObserverOnce(forKeyPath:notifyAt:options:)`.
public struct KeyPathName {
	
	/// The key path for a view's `frame`.
	public static var viewFrame: String = #keyPath(UIView.frame)
	/// The key path for a view layer's `bounds`.
	public static var layerBounds: String = #keyPath(UIView.layer.bounds)
	/// The key path for a view's `clipsToBounds`.
	public static var clipsToBounds: String = #keyPath(UIView.clipsToBounds)
	/// The key path for a view layer's `position`.
	public static var layerPosition: String = #keyPath(UIView.layer.position)
	/// The key path for a scroll view's `contentOffset`.
	public static var scrollOffset: String = #keyPath(UIScrollView.contentOffset)
}

// MARK: - Extension - UIScrollView

/// Helpers that observe scroll view properties with key-value observing.
public extension UIScrollView {

// MARK: - Properties

	private static var observerKey: UInt8 = 1

	private var hasObserver: Bool {
		get { objc_getAssociatedObject(self, &Self.observerKey) as? Bool ?? false }
		set { objc_setAssociatedObject(self, &Self.observerKey, newValue, .OBJC_ASSOCIATION_ASSIGN) }
	}

// MARK: - Exposed Methods

	/// Starts key-value observing of a key path on this scroll view, once per scroll view.
	///
	/// The first call registers the observer and sets a flag stored on the scroll view. Later calls return without registering
	/// anything, even if they name a different key path or observer.
	///
	/// - Parameters:
	///   - keyPath: The key path to observe. Use a name from ``KeyPathName``.
	///   - notifyAt: The object that receives `observeValue(forKeyPath:of:change:context:)`. The default is `nil`, which means
	///   the scroll view itself.
	///   - options: The observing options. The default is `[.new]`.
	/// - Complexity: O(1).
	/// - Important: The observer is never removed by this method, and the flag stays set afterward. Call
	/// `removeObserver(_:forKeyPath:)` yourself before the observer goes away.
	/// - Important: Call it on the main thread. The flag is not synchronized, and the change notifications arrive on the thread
	/// that changed the value, which is the main thread for UIKit.
	/// - SeeAlso: ``KeyPathName``.
	func addObserverOnce(forKeyPath keyPath: String, notifyAt: NSObject? = nil, options: NSKeyValueObservingOptions = [.new]) {
		guard !hasObserver else { return }
		hasObserver = true
		addObserver(notifyAt ?? self, forKeyPath: keyPath, options: options, context: nil)
	}
}

// MARK: - Extension - UINavigationBar

/// Helpers that observe navigation bar properties with key-value observing.
public extension UINavigationBar {

// MARK: - Properties

	private static var observersKey: UInt8 = 1
	
	private var hasObserver: Bool {
		get { objc_getAssociatedObject(self, &Self.observersKey) as? Bool ?? false }
		set { objc_setAssociatedObject(self, &Self.observersKey, newValue, .OBJC_ASSOCIATION_ASSIGN) }
	}
	
// MARK: - Exposed Methods
	
	/// Starts key-value observing of a key path on this navigation bar, once per navigation bar.
	///
	/// The first call registers the observer and sets a flag stored on the navigation bar. Later calls return without registering
	/// anything, even if they name a different key path or observer.
	///
	/// - Parameters:
	///   - keyPath: The key path to observe. Use a name from ``KeyPathName``, or any other key path of `UINavigationBar`.
	///   - notifyAt: The object that receives `observeValue(forKeyPath:of:change:context:)`. The default is `nil`, which means
	///   the navigation bar itself.
	///   - options: The observing options. The default is `[.new]`.
	/// - Complexity: O(1).
	/// - Important: The observer is never removed by this method, and the flag stays set afterward. Call
	/// `removeObserver(_:forKeyPath:)` yourself before the observer goes away.
	/// - Important: Call it on the main thread. The flag is not synchronized, and the change notifications arrive on the thread
	/// that changed the value, which is the main thread for UIKit.
	/// - SeeAlso: ``KeyPathName``.
	func addObserverOnce(forKeyPath keyPath: String, notifyAt: NSObject? = nil, options: NSKeyValueObservingOptions = [.new]) {
		guard !hasObserver else { return }
		hasObserver = true
		addObserver(notifyAt ?? self, forKeyPath: keyPath, options: options, context: nil)
	}
}
#endif
