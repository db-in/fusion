//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

#if os(iOS)
// MARK: - Extension - [UIActivity.ActivityType]

/// Activity types that the share sheet excludes by default.
public extension Array where Element == UIActivity.ActivityType {
	
	/// The built-in activity types that `Array.shareAction(completion:)` hides from the share sheet.
	///
	/// The list contains Assign to Contact, Add to Reading List, Markup as PDF, Open in iBooks, and Print.
	/// - Complexity: O(1). The array is created on each access.
	static var nonStandard: Self { [.assignToContact, .addToReadingList, .markupAsPDF, .openInIBooks, .print] }
}

// MARK: - Extension - Array

/// Helpers that present a share sheet for an array of items.
public extension Array {
	
	/// Presents the system share sheet with the array's items, from the top view controller of the key window.
	///
	/// The items are passed to `UIActivityViewController` as they are. The sheet excludes the types in
	/// `Array.nonStandard`, anchors its popover to the presenting view, and runs `completion` when the user finishes.
	///
	/// ```swift
	/// [URL(string: "https://example.com")!].shareAction { _, completed, _, _ in
	///     print("Shared: \(completed)")
	/// }
	/// ```
	///
	/// - Parameter completion: A handler that runs after the user completes or cancels the share. It is `nil` by default.
	/// - Complexity: O(1) for the array of items, which is passed as is. Building the sheet's activity list is not counted.
	/// - Important: Does nothing when the key window has no top view controller. Call it on the main thread.
	/// - Important: iOS only. The method is not available on other platforms.
	/// - SeeAlso: `UIWindow.topViewController`, `Array.nonStandard`.
	func shareAction(completion: UIActivityViewController.CompletionWithItemsHandler? = nil) {
		guard let target = UIWindow.topViewController else { return }
		
		let activity = UIActivityViewController(activityItems: self, applicationActivities: nil)
		let frame = target.view.frame
		
		activity.popoverPresentationController?.sourceView = target.view
		activity.popoverPresentationController?.sourceRect = frame
		activity.excludedActivityTypes = .nonStandard
		activity.completionWithItemsHandler = completion
		target.present(activity, animated: true)
	}
}
#endif
// MARK: - Type -

/// A closure that receives the ``ControlAction`` that was executed.
public typealias ControlHandler = (ControlAction) -> Void

/// An immutable description of a control: its title, image, state, and the closure to run when it is used.
///
/// Use `ControlAction` to describe a button, menu item, or toolbar item as data. The same value can build a view, be compared
/// with other actions, and run its closure through ``execute()``. The title can be any ``TextConvertible``, such as a
/// `String` or an `NSAttributedString`.
///
/// ```text
/// ControlAction (value)
///   title: TextConvertible?   image: UIImage?
///   isEnabled, isSelected, isHighlighted
///   action: ControlHandler?  ──► execute() ──► action(self)
///
/// Equality and hash use: title content, isSelected, isEnabled, isHighlighted
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// let saveAction = ControlAction(
///     title: "Save",
///     image: UIImage(systemName: "square.and.arrow.down"),
///     enabled: true,
///     action: { _ in
///         print("Saving the document")
///     }
/// )
///
/// saveAction.execute()
/// ```
///
/// ## Behind the scenes
///
/// 1. The six stored properties are `let` constants set once in ``init(title:image:enabled:selected:highlighted:action:)``.
/// 2. ``hash(into:)`` combines the title's `content` string and the three state flags. The image and the handler are skipped.
/// 3. ``==(_:_:)`` compares the same four fields, so equal values always have equal hashes.
/// 4. ``id`` is the value's `hashValue`, which is derived from the same four fields.
/// 5. ``execute()`` calls the handler once with `self`. It does nothing when the handler is `nil`.
///
/// ## Thread safety
///
/// `ControlAction` is a value type with only `let` properties, so copies can be shared across threads. The handler runs on
/// the thread that calls ``execute()``. For UIKit work inside the handler, call `execute()` on the main thread.
///
/// - Complexity: Hashing and equality cost O(t), where t is the length of the title. ``execute()`` is O(1) plus the cost of
/// the handler.
/// - Important: ``id`` comes from `hashValue`, which Swift seeds randomly for each process. Don't store it or compare it
/// across launches. Two actions with the same title and state share the same `id`.
/// - Important: The image and the handler are ignored by ``==(_:_:)`` and ``hash(into:)``. Two actions that differ only in
/// their handler are equal.
/// - SeeAlso: ``ControlHandler``, `Array.shareAction(completion:)`, ``TextConvertible``.
public struct ControlAction {
	
// MARK: - Properties
	
	/// The title shown with the control, or `nil` for a control without text.
	public let title: TextConvertible?
	/// The image shown with the control, or `nil` for a control without an image.
	public let image: UIImage?
	/// Whether the control accepts input. The default is `true`.
	public let isEnabled: Bool
	/// Whether the control is in its selected state. The default is `false`.
	public let isSelected: Bool
	/// Whether the control is in its highlighted state. The default is `false`.
	public let isHighlighted: Bool
	/// The closure run by ``execute()``, or `nil` when the control does nothing.
	public let action: ControlHandler?
	
// MARK: - Constructors
	
	/// Creates an action from its title, image, state, and handler.
	///
	/// - Parameters:
	///   - title: The title shown with the control. The default is `nil`.
	///   - image: The image shown with the control. The default is `nil`.
	///   - enabled: Whether the control accepts input. The default is `true`.
	///   - selected: Whether the control starts selected. The default is `false`.
	///   - highlighted: Whether the control starts highlighted. The default is `false`.
	///   - action: The closure run by ``execute()``. The default is `nil`.
	/// - Complexity: O(1).
	public init(title: TextConvertible? = nil,
				image: UIImage? = nil,
				enabled: Bool = true,
				selected: Bool = false,
				highlighted: Bool = false,
				action: ControlHandler? = nil) {
		self.title = title
		self.image = image
		self.action = action
		self.isEnabled = enabled
		self.isHighlighted = highlighted
		self.isSelected = selected
	}
	
// MARK: - Exposed Methods
	
	/// Runs the action's handler with this value.
	///
	/// Does nothing when ``action`` is `nil`.
	/// - Complexity: O(1), plus the cost of the handler.
	public func execute() {
		action?(self)
	}
}

extension ControlAction: Hashable, Identifiable {
	
	/// A value derived from `hashValue`. It is stable only within one process launch.
	///
	/// - Important: Swift seeds `hashValue` randomly per process, so don't store the value across launches.
	public var id: Int { hashValue }
	
	/// Combines the title content and the three state flags into the hasher.
	///
	/// The image and the handler are not combined. This keeps the hash consistent with ``==(_:_:)``.
	///
	/// - Parameter hasher: The hasher to combine the values into.
	/// - Complexity: O(t), where t is the length of the title.
	public func hash(into hasher: inout Hasher) {
		hasher.combine(title?.content)
		hasher.combine(isSelected)
		hasher.combine(isEnabled)
		hasher.combine(isHighlighted)
	}
	
	/// Returns `true` when both actions have the same title content and the same state flags.
	///
	/// The image and the handler are not compared.
	///
	/// - Parameters:
	///   - lhs: The first action to compare.
	///   - rhs: The second action to compare.
	/// - Returns: `true` when the titles' content and the three state flags match, otherwise `false`.
	/// - Complexity: O(t), where t is the length of the title.
	public static func == (lhs: ControlAction, rhs: ControlAction) -> Bool {
		lhs.title?.content == rhs.title?.content
			&& lhs.isSelected == rhs.isSelected
			&& lhs.isEnabled == rhs.isEnabled
			&& lhs.isHighlighted == rhs.isHighlighted
	}
}
#endif

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// Device name and operating system version, read from `UIDevice`.
public extension Constant {
	/// The device's name, read from `UIDevice.current.name` once, on first access.
	static let deviceName: String = UIDevice.current.name
	/// The operating system version, read from `UIDevice.current.systemVersion` once, on first access.
	static let deviceOSVersion: String = UIDevice.current.systemVersion
}
#elseif os(watchOS)
import WatchKit

/// Device name and operating system version, read from `WKInterfaceDevice`.
public extension Constant {
	/// The device's name, read from `WKInterfaceDevice.current().name` once, on first access.
	static let deviceName: String = WKInterfaceDevice.current().name
	/// The operating system version, read from `WKInterfaceDevice.current().systemVersion` once, on first access.
	static let deviceOSVersion: String = WKInterfaceDevice.current().systemVersion
}
#elseif os(macOS)
import AppKit

/// Computer name and operating system version, read from `Host` and `ProcessInfo`.
public extension Constant {
	/// The computer's localized name, read from `Host.current().localizedName` once, on first access. It is empty when unavailable.
	static let deviceName: String = Host.current().localizedName ?? ""
	/// The operating system version in `major.minor.patch` form, computed once, on first access.
	static let deviceOSVersion: String = {
		let v = ProcessInfo.processInfo.operatingSystemVersion
		return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
	}()
}
#else
/// Device name and operating system version, empty on this platform.
public extension Constant {
	/// An empty string, because the device name is not available on this platform.
	static let deviceName: String = ""
	/// An empty string, because the operating system version is not available on this platform.
	static let deviceOSVersion: String = ""
}
#endif
