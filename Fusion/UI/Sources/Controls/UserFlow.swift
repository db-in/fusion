//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

fileprivate extension UIWindow {
	
	static var topNavigation: UINavigationController? {
		let currentTop = UIWindow.topViewController
		return (currentTop as? UINavigationController) ?? currentTop?.navigationController
	}
}

fileprivate extension UINavigationController {
	
	func first(like controller: UIViewController) -> UIViewController? {
		let controllerType = type(of: controller)
		return viewControllers.first { type(of: $0) == controllerType }
	}
}

#if os(iOS)
private final class SwipeBackGestureDelegate: NSObject, UIGestureRecognizerDelegate {
	
	weak var navigation: UINavigationController?
	
	init(navigation: UINavigationController) {
		self.navigation = navigation
	}
	
	func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
		guard
			let navigation,
			navigation.viewControllers.count > 1,
			navigation.transitionCoordinator == nil
		else { return false }
		return navigation.topViewController?.isSwipeBackEnabled ?? true
	}
}

private struct SwipeBackKeys {
	static var delegate: UInt8 = 0
	static var isEnabled: UInt8 = 0
}

/// Helpers that control whether the swipe back gesture can pop a view controller.
public extension UIViewController {
	
	/// Defines if the interactive swipe back gesture can pop this controller while it is the top of its navigation.
	///
	/// It lives with the controller, so there is nothing to restore once it is popped. The default is `true`.
	/// Set it to `false` on a screen where a swipe would discard unsaved input.
	///
	/// - Important: Honored by the navigations configured with `UINavigationController.enableSwipeBack()`.
	var isSwipeBackEnabled: Bool {
		get { objc_getAssociatedObject(self, &SwipeBackKeys.isEnabled) == nil }
		set { objc_setAssociatedObject(self, &SwipeBackKeys.isEnabled, newValue ? nil : kCFBooleanFalse, .OBJC_ASSOCIATION_ASSIGN) }
	}
}
#endif

/// Helpers that enable the swipe back gesture on a navigation controller.
public extension UINavigationController {
	
#if os(iOS)
	/// Enables the interactive swipe back gesture, even when the navigation bar is hidden or the back button is customized.
	///
	/// The gesture is handled by a Fusion delegate that pops only when the top controller allows it, see
	/// `UIViewController.isSwipeBackEnabled`. Calling this method again has no further effect.
	///
	/// - Important: Available on iOS only. The method skips the navigation controller when it is already the gesture's
	/// delegate, and it skips the Fusion delegate when that is already installed. Any other delegate is replaced.
	/// - SeeAlso: ``UserFlow/Config/isSwipeBackEnabled``, `UIViewController.isSwipeBackEnabled`.
	func enableSwipeBack() {
		guard let gesture = interactivePopGestureRecognizer else { return }
		guard !(gesture.delegate is SwipeBackGestureDelegate), gesture.delegate !== self else { return }
		let swipeDelegate = SwipeBackGestureDelegate(navigation: self)
		objc_setAssociatedObject(self, &SwipeBackKeys.delegate, swipeDelegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
		gesture.delegate = swipeDelegate
	}
#endif
	
	fileprivate func enableSwipeBackIfNeeded() {
#if os(iOS)
		guard UserFlow.Config.isSwipeBackEnabled else { return }
		enableSwipeBack()
#endif
	}
}

/// Helpers that create a view controller from a ``UserFlow``.
public extension UIViewController {
	
	fileprivate var firstInNavigation: UIViewController { (self as? UINavigationController)?.viewControllers.first ?? self }
	
	
	/// Instantiates the view controller from a ``UserFlow``. This function calls `UIViewController.instantiate(storyboardName:)`
	/// with the flow's storyboard name.
	///
	/// - Parameter flow: The ``UserFlow`` which contains the view controller.
	/// - Returns: The instantiated view controller, or `nil` when the flow has no storyboard name.
	/// - Important: The storyboard ID must match the class name, as described in `UIViewController.instantiate(storyboardName:)`.
	/// - SeeAlso: ``UserFlow/identified(_:)``.
	class func instantiate(flow: UserFlow) -> Self? {
		guard let name = flow.name else { return nil }
		return instantiate(storyboardName: name)
	}
}

/// Describes how a ``UserFlow`` appears on screen.
///
/// Each case is one UIKit transition. Use a push style when the flow belongs to the navigation stack of the current
/// screen, and a modal style when it should float over the current screen as a drawer.
///
/// ```text
/// PresentationStyle
/// ├── root                  key window root swapped, cross-dissolve
/// ├── push                  top UINavigationController, pops back if already in stack
/// ├── pushWithRepetition    top UINavigationController, always appends
/// ├── modal                 embedded in UINavigationController, drawer from bottom
/// ├── modalWithPush         pushed onto the top modal, otherwise presented as modal
/// ├── fullScreen            presented over the window with .overFullScreen
/// └── side(edge:)           drawer from the given edge, mirrored for right-to-left
///
/// Dismissal
///   drawer     tap the dimming view, or drag down when interactive
///   pushed     back button, or the interactive swipe back when enabled
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// enum AppHooks {
///     static let settings = UserFlowHook(Notification.Name("openSettings"), style: .side(edge: .right))
///     static let filters = UserFlowHook(Notification.Name("openFilters"), style: .modal)
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. A ``UserFlow`` start method passes itself to a single switch over the style.
/// 2. `root` swaps the key window's `rootViewController` inside `UIView.transition`.
/// 3. `push` finds the top navigation controller and scans its stack once for a controller of the same type.
/// 4. Modal styles call `UIViewController.presentOverWindow(style:from:preferredHeight:)`, which attaches a
/// ``PresentationController`` as the transitioning delegate.
/// 5. When `push` finds no navigation controller but a modal is on top, it dismisses that modal and runs again.
///
/// ## Thread safety
///
/// Every case drives UIKit. Call them on the main thread. ``UserFlowHook`` delivers notifications on the main queue,
/// so its presentations already run there.
///
/// - Complexity: `push` scans the navigation stack once, so it is O(s), where s is the number of controllers in that
/// stack. The other cases are O(1).
/// - Important: Nothing is presented when there is no key window or no top controller to present from.
/// - SeeAlso: ``UserFlow``, ``UserFlowHook``, ``PresentationController``.
public enum PresentationStyle {
	
	/// Replaces the key window's root view controller with the flow's controller, cross-dissolving between them.
	case root
	/// Pushes the flow's first controller onto the top navigation controller. If a controller of the same type is already
	/// in the stack, the stack pops back to it instead of adding another one.
	case push
	/// Pushes the flow's first controller onto the top navigation controller every time, even when a controller of the same
	/// type is already in the stack.
	case pushWithRepetition
	/// Embeds the flow's controller in a navigation controller and presents it as a drawer from the bottom edge.
	case modal
	/// Pushes onto the navigation controller of the top modal when one is on screen. Otherwise, presents the controller
	/// the same way as ``modal``.
	case modalWithPush
	/// Presents the flow's controller over the window with the `overFullScreen` style, without the drawer behavior.
	case fullScreen
	/// Presents the flow's controller as a drawer from the given edge. `left` and `right` are mirrored in right-to-left layouts.
	case side(edge: UIRectEdge)
	
	fileprivate func present(_ userFlow: UserFlow) {
		let controller = userFlow.mapped
		
		switch self {
		case .root:
			guard let window = UIWindow.key else { return }
			window.rootViewController = controller
			UIView.transition(with: window, duration: Constant.duration, options: .transitionCrossDissolve, animations: nil)
		case .push:
			let firstController = controller.firstInNavigation
			let navigation = UIWindow.topNavigation
			
			if navigation == nil && UIWindow.topViewController?.isPresentingAsModal == true {
				UIWindow.topViewController?.dismiss(animated: false) {
					self.present(userFlow)
					return
				}
			}
			
			navigation?.enableSwipeBackIfNeeded()
			
			if let existingController = navigation?.first(like: firstController) {
				if existingController === navigation?.children.last {
					navigation?.popViewController(animated: false)
					navigation?.pushViewController(firstController, animated: false)
				} else {
					navigation?.popToViewController(existingController, animated: true)
				}
			} else {
				navigation?.pushViewController(firstController, animated: true)
			}
		case .pushWithRepetition:
			let navigation = UIWindow.topNavigation
			navigation?.enableSwipeBackIfNeeded()
			navigation?.pushViewController(controller.firstInNavigation, animated: true)
		case .modal:
			controller.embededInNavigation().presentOverWindow()
		case .modalWithPush:
			let currentTop = UIWindow.topViewController
			let navigation = (currentTop as? UINavigationController) ?? currentTop?.navigationController
			if currentTop?.isPresentingAsModal == true, let validNavigation = navigation {
				validNavigation.enableSwipeBackIfNeeded()
				validNavigation.pushViewController(controller, animated: true)
			} else {
				controller.embededInNavigation().presentOverWindow()
			}
		case .fullScreen:
			controller.presentOverWindow(style: .overFullScreen)
		case .side(edge: let edge):
			controller.presentOverWindow(from: edge.rtlSafe)
		}
	}
}

/// Connects a notification name to the presentation of a ``UserFlow``.
///
/// Use a hook when code that doesn't know the flow, such as a view model or another module, needs to open it. Posting the
/// notification is enough: the sender never references the flow or its controller. Choose a hook over calling
/// ``UserFlow/startAsPush()`` directly when the trigger and the screen must stay decoupled, and choose
/// ``UserFlowUniversalLink`` when the trigger is a URL.
///
/// ```text
/// NotificationCenter.post(event)
///        │  observer on the .main queue
///        ▼
/// style.present(userFlow)
///        │
///        ▼
/// root │ push │ pushWithRepetition │ modal │ modalWithPush │ fullScreen │ side
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// enum AppFlows {
///     static let checkout = UserFlow("Checkout", bundle: .main, hooks: [
///         UserFlowHook(Notification.Name("startCheckout"), style: .modalWithPush)
///     ])
///
///     static func register() {
///         UserFlow.activate([checkout])
///     }
/// }
///
/// final class CartViewController: UIViewController {
///     @objc private func didTapCheckout() {
///         NotificationCenter.default.post(name: Notification.Name("startCheckout"), object: nil)
///     }
/// }
/// ```
///
/// Call `AppFlows.register()` at launch so the hook exists before the first post.
///
/// ## Behind the scenes
///
/// 1. ``UserFlow`` calls the hook's registration for each hook inside its initializer.
/// 2. The registration builds a key from the flow's hash value and the event's hash value, and stores it in a static
/// `Set<String>`. A key that is already present is skipped.
/// 3. It adds a block observer for `event` on `NotificationCenter.default` with `queue: .main`. The block calls
/// `style.present(userFlow)`.
/// 4. The observer token is discarded, so the observer stays registered for the life of the process.
///
/// ## Thread safety
///
/// Registration writes to a static set with no lock, so create hooks on the main thread, the same thread that presents.
/// Posting the notification from any thread is safe, because the observer is queued on the main queue.
///
/// - Complexity: Registering a hook is O(1). Each post calls every observer for that name, so a post is O(o), where o is
/// the number of observers for the name.
/// - Important: The key ignores `style`. A second hook for the same event on the same flow is skipped, even when its style
/// is different.
/// - Important: Hooks are registered when their flow is created. A `static let` flow is created on first access, so
/// call ``UserFlow/activate(_:)`` at launch.
/// - SeeAlso: ``UserFlow``, ``PresentationStyle``, ``UserFlow/activate(_:)``.
public struct UserFlowHook {
	
	fileprivate static var record: Set<String> = []
	
	/// The notification name that triggers the presentation.
	public let event: Notification.Name
	/// The style used to present the flow when the notification arrives.
	public let style: PresentationStyle
	
	/// Creates a hook that presents a flow with `style` each time `event` is posted.
	///
	/// - Parameters:
	///   - event: The notification name to observe.
	///   - style: The presentation style used when the notification arrives.
	public init(_ event: Notification.Name, style: PresentationStyle) {
		self.event = event
		self.style = style
	}
	
	fileprivate func hook(to userFlow: UserFlow) {
		let hash = "\(userFlow.hashValue)\(event.hashValue)"
		
		guard !UserFlowHook.record.contains(hash) else { return }
		
		UserFlowHook.record.insert(hash)
		NotificationCenter.default.addObserver(forName: event, object: nil, queue: .main) { _ in
			style.present(userFlow)
		}
	}
}

/// Maps a URL pattern to a handler that opens a ``UserFlow``.
///
/// Use a universal link when a web URL or an in-app link path should open a flow. The pattern is searched in the URL
/// string of an `NSUserActivity`, and in any link you pass to ``UserFlow/universalLink(into:)``. Choose it over
/// ``UserFlowHook`` when the trigger is a URL.
///
/// ```text
/// NSUserActivity (webpageURL, then referrerURL)
///        │  UserFlow.handle(_:)
///        ▼
/// links of each flow ── pattern.hasMatch(regex:) ── no ──► next link
///        │ yes
///        ▼
/// asyncMain { handler(url, userFlow) }     default handler: flow.startAsPush()
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// enum AppFlows {
///     static let product = UserFlow("Product", bundle: .main, links: [
///         UserFlowUniversalLink("/products/[0-9]+") { _, flow in
///             flow.startAsPushWithRepetition()
///         }
///     ])
///
///     static func register() {
///         UserFlow.activate([product])
///     }
/// }
///
/// func openProduct(id: Int) {
///     UserFlow.universalLink(into: "products/\(id)")
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. ``UserFlow`` appends each link to a static dictionary, keyed by its flow, when the flow is created.
/// 2. ``UserFlow/handle(_:)`` checks `webpageURL`, then `referrerURL`. For each URL it walks the dictionary and the links
/// of each flow in order.
/// 3. The first pattern that matches wins. The match is a substring regular-expression search, not a full match.
/// 4. The handler runs on the main queue through `asyncMain`.
///
/// ## Thread safety
///
/// Create flows on the main thread, the same as hooks. The dictionary has no lock, so ``UserFlow/handle(_:)`` must also be
/// called on the main thread. Handlers always run on the main queue, so UI work inside them is safe.
///
/// - Complexity: Matching costs one pattern search per registered link for each URL, so O(n) per URL, where n is the
/// number of registered links. Each search runs a Foundation regular expression, so keep the link count small.
/// - Important: Patterns are searches. Anchor with `^` or `$` for an exact path, otherwise `/products/[0-9]+` also
/// matches a longer URL.
/// - Important: Dictionary order between flows is unspecified. If two flows match the same URL, which one wins is not
/// defined. Within one flow, the registration order decides.
/// - SeeAlso: ``UserFlow/handle(_:)``, ``UserFlow/universalLink(into:)``, ``UserFlowHook``.
public struct UserFlowUniversalLink {
	
	/// Receives the URL that matched and the flow that owns the link.
	public typealias Handler = (URL, UserFlow) -> Void
	
	fileprivate static var record: [UserFlow : [UserFlowUniversalLink]] = [:]
	
	/// The regular expression searched in each URL string.
	public let pattern: String
	/// The closure that runs when the pattern matches. It runs on the main queue.
	public let handler: Handler
	
	/// Creates a link that matches `pattern` and runs `handler`. The default handler starts the flow as a push.
	///
	/// - Parameters:
	///   - pattern: The regular expression to search in each URL string.
	///   - handler: The closure to run when the pattern matches.
	public init(_ pattern: String, handler: @escaping Handler = { _, flow in flow.startAsPush() }) {
		self.pattern = pattern
		self.handler = handler
	}
	
	fileprivate func link(to userFlow: UserFlow) {
		if UserFlowUniversalLink.record[userFlow] != nil {
			UserFlowUniversalLink.record[userFlow]?.append(self)
		} else {
			UserFlowUniversalLink.record[userFlow] = [self]
		}
	}
}

/// Builds the view controller for a ``UserFlow``.
///
/// Return `nil` to fall back to the storyboard's initial controller for a storyboard flow, or to an empty
/// `UIViewController` for a closure flow. The closure runs every time the flow's ``UserFlow/mapped`` controller is read.
public typealias UserFlowMapping = (UserFlow) -> UIViewController?

// MARK: - Type -

/// A named screen that can be started as a push, a modal, or a new root, and that can be opened from a notification or a URL.
///
/// A flow describes where a view controller comes from and how the app reaches it. The controller comes from a storyboard
/// named after the flow, or from a ``UserFlowMapping`` closure. Hooks (``UserFlowHook``) and links
/// (``UserFlowUniversalLink``) connect the flow to notifications and URLs. Choose a flow when the same screen must be
/// opened from several places. Create the view controller directly when only one screen uses it.
///
/// Storyboard flows compare equal when they share a name and bundle. Closure flows get a unique identifier, so two of
/// them are never equal, while copies of the same flow are equal to each other.
///
/// ```text
/// Key window
/// └── rootViewController ◄──────────── startAsRoot()  (cross-dissolve)
///      └── UINavigationController ◄── UIWindow.topNavigation
///           ├── [ Screen A ]
///           └── [ Screen B ] ◄──────── startAsPush()  (pops back if A's type is in the stack)
///                                      startAsPushWithRepetition()  (always appends)
///
/// Modal
///   startAsModal(withNavigation:style:)  presents mapped, style defaults to .overFullScreen
///   PresentationStyle.modal              embedded in navigation, drawer from the bottom
///   Dismissal: tap the dimming view, drag down on drawers, or dismissOrPop(completion:)
///
/// Side and full screen
///   .side(edge:)    drawer from the given edge
///   .fullScreen     presented with .overFullScreen
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// enum AppFlows {
///     static let checkout = UserFlow("Checkout", bundle: .main, hooks: [
///         UserFlowHook(Notification.Name("startCheckout"), style: .modalWithPush)
///     ], links: [
///         UserFlowUniversalLink("/checkout") { _, flow in
///             flow.startAsModal(withNavigation: true)
///         }
///     ])
///
///     static let help = UserFlow { _ in
///         HelpViewController()
///     }
///
///     static func register() {
///         UserFlow.activate([checkout, help])
///     }
/// }
///
/// final class HelpViewController: UIViewController {
///     override func viewDidLoad() {
///         super.viewDidLoad()
///         view.backgroundColor = .systemBackground
///     }
/// }
///
/// final class CartViewController: UIViewController {
///     @objc private func didTapHelp() {
///         AppFlows.help.startAsPush()
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. A storyboard flow stores its `name` and `bundle`, and its identifier is the name plus the bundle identifier. A closure
/// flow stores a new UUID as its identifier.
/// 2. ``mapped`` calls ``map`` each time it is read, then falls back to ``initial`` for storyboard flows.
/// 3. The initializer registers each hook and link, so the flow is live as soon as it is constructed.
/// 4. `hash(into:)` and `==` use only the identifier.
/// 5. Each `startAs` method hands the flow to the matching ``PresentationStyle`` case.
///
/// ## Thread safety
///
/// Flow values are immutable after initialization. The hook and link registries are static collections with no lock, so
/// build flows on the main thread. ``Config/isSwipeBackEnabled`` is a static variable: set it once at launch, before the
/// first navigation. The `startAs` methods and ``handle(_:)`` drive UIKit, so call them on the main thread.
///
/// - Complexity: Creating a flow registers its h hooks and l links once, so it is O(h + l). Starting a flow is O(1), apart
/// from the stack scan described in ``PresentationStyle``.
/// - Important: Every read of ``mapped`` or ``initial`` builds new controllers. Read ``mapped`` once per presentation and
/// keep the result if you need it again.
/// - Important: A storyboard flow needs a storyboard with its name in `bundle`. If the storyboard is missing, UIKit raises
/// an exception when the controller loads.
/// - Important: Hooks and links exist only after their flow is created. Because `static let` flows are created on first
/// access, call ``activate(_:)`` at launch.
/// - SeeAlso: ``UserFlowHook``, ``UserFlowUniversalLink``, ``PresentationStyle``, `UIViewController.instantiate(flow:)`.
public struct UserFlow: Hashable {
	
	/// Global settings that apply to every ``UserFlow``.
	public struct Config {
		
		/// When `true`, every navigation controller used by a ``UserFlow`` push or created by `embededInNavigation`
		/// gets the interactive swipe back gesture, including hidden navigation bars. The default is `false`.
		///
		/// - Important: Read when a flow creates or pushes a navigation controller. Set it once at launch.
		public static var isSwipeBackEnabled: Bool = false
	}
	
// MARK: - Properties
	
	private let identifier: String
	/// The storyboard name the flow loads from, or `nil` for a closure-based flow.
	public let name: String?
	/// The bundle that contains the storyboard, or `nil` for a closure-based flow.
	public let bundle: Bundle?
	/// The closure that builds the controller, or `nil` to use the storyboard's initial controller.
	public let map: UserFlowMapping?
	
	/// The storyboard's initial controller for a storyboard flow, or an empty `UIViewController` when none exists.
	///
	/// For a flow without a storyboard name, this returns the same controller as ``mapped``. Each read creates a new controller.
	public var initial: UIViewController {
		guard let storyboardName = name else { return mapped }
		return UIStoryboard(name: storyboardName, bundle: bundle).instantiateInitialViewController() ?? .init()
	}
	
	/// The controller produced by ``map``. For a storyboard flow without a mapping, it falls back to ``initial``.
	///
	/// Each read runs the mapping again and creates a new controller.
	public var mapped: UIViewController {
		guard name != nil else { return map?(self) ?? .init() }
		return map?(self) ?? initial
	}
	
// MARK: - Constructors

	/// Creates a flow that loads its controller from the storyboard named `name` in `bundle`.
	///
	/// The hooks and links are registered during this call.
	///
	/// - Parameters:
	///   - name: The storyboard name, also used as the flow's identity together with the bundle identifier.
	///   - bundle: The bundle that contains the storyboard.
	///   - hooks: Notification hooks that present this flow.
	///   - links: Universal links that open this flow.
	///   - map: An optional closure that returns the controller. When it returns `nil`, the storyboard's initial controller is used.
	/// - Complexity: O(h + l), where h is the number of hooks and l is the number of links.
	public init(_ name: String,
				bundle: Bundle,
				hooks: [UserFlowHook] = [],
				links: [UserFlowUniversalLink] = [],
				map: UserFlowMapping? = nil) {
		self.identifier = "\(name)-\(bundle.bundleIdentifier ?? "")"
		self.name = name
		self.bundle = bundle
		self.map = map
		hooks.forEach { $0.hook(to: self) }
		links.forEach { $0.link(to: self) }
	}
	
	/// Creates a closure-based flow whose controller comes from `map`.
	///
	/// Each flow created this way has its own identity, so it is never equal to another closure-based flow. The hooks and
	/// links are registered during this call.
	///
	/// - Parameters:
	///   - map: The closure that returns the controller. When it returns `nil`, an empty `UIViewController` is used.
	///   - hooks: Notification hooks that present this flow.
	///   - links: Universal links that open this flow.
	/// - Complexity: O(h + l), where h is the number of hooks and l is the number of links.
	public init(_ map: UserFlowMapping?,
				hooks: [UserFlowHook] = [],
				links: [UserFlowUniversalLink] = []) {
		self.identifier = UUID().uuidString
		self.name = nil
		self.bundle = nil
		self.map = map
		hooks.forEach { $0.hook(to: self) }
		links.forEach { $0.link(to: self) }
	}
	
// MARK: - Protected Methods
	
// MARK: - Exposed Methods
	
	/// Instantiates a controller of type `T` from this flow's storyboard.
	///
	/// The storyboard ID must match the class name exactly, because the lookup uses the type name.
	///
	/// - Parameter type: The type of the controller to be instantiated.
	/// - Returns: The initialized controller, or `nil` when the flow has no storyboard or the type doesn't match.
	/// - Important: The storyboard is loaded from the bundle that contains `T`, not from ``bundle``. If the storyboard has no
	/// scene with that identifier, UIKit raises an exception.
	/// - SeeAlso: `UIViewController.instantiate(storyboardName:)`.
	public func identified<T : UIViewController>(_ type: T.Type) -> T? {
		guard let storyboardName = name else { return nil }
		return type.instantiate(storyboardName: storyboardName)
	}
	
	/// Presents the mapped controller modally over the top controller of the key window.
	///
	/// The default style is `overFullScreen`, which uses the system presentation rather than the drawer. Use
	/// ``PresentationStyle/modal`` for the drawer behavior.
	///
	/// - Parameters:
	///   - withNavigation: Defines whether a new navigation controller should be created for it. The default is `false`.
	///   - style: Defines the modal presentation style. The default value is `overFullScreen`.
	/// - Complexity: O(1).
	/// - Important: Does nothing when the key window has no top controller.
	public func startAsModal(withNavigation: Bool = false, style: UIModalPresentationStyle = .overFullScreen) {
		(withNavigation ? mapped.embededInNavigation() : mapped).presentOverWindow(style: style)
	}
	
	/// Presents the mapped controller by pushing it onto the top navigation controller.
	///
	/// This mode doesn't allow repetitions. If a controller of the same type already exists in the navigation stack, the
	/// stack pops back to it. When a modal without navigation is on top, that modal is dismissed first.
	///
	/// - Complexity: O(s), where s is the number of controllers in the navigation stack.
	/// - Important: Does nothing when there is no navigation controller and no modal to dismiss.
	/// - SeeAlso: ``startAsPushWithRepetition()``, ``PresentationStyle/push``.
	public func startAsPush() {
		PresentationStyle.push.present(self)
	}
	
	/// Presents the mapped controller by pushing it onto the top navigation controller every time.
	///
	/// This mode allows repetition of the same controller, so the stack can hold several controllers of one type.
	///
	/// - Important: Does nothing when there is no navigation controller on screen.
	/// - SeeAlso: ``startAsPush()``, ``PresentationStyle/pushWithRepetition``.
	public func startAsPushWithRepetition() {
		PresentationStyle.pushWithRepetition.present(self)
	}
	
	/// Presents the mapped controller by replacing the root view controller of the key window.
	///
	/// The change cross-dissolves over ``Constant/duration``. Use it to switch the whole app to another section, such as
	/// after sign-in.
	///
	/// - Important: Does nothing when there is no key window.
	/// - SeeAlso: ``PresentationStyle/root``.
	public func startAsRoot() {
		PresentationStyle.root.present(self)
	}
	
	/// Creates the given flows at launch so that their hooks and links are registered before any notification or URL arrives.
	///
	/// The body is empty on purpose. Creating each flow in the array is what registers it, because static flows are created
	/// on first access.
	///
	/// - Parameter flows: The flows to be activated. Pass every flow that has hooks or links.
	/// - Important: Call this during launch, before the first notification is posted or the first URL is handled.
	public static func activate(_ flows: [UserFlow]) { }
	
	/// Opens the flow whose link pattern matches the activity's web page URL or referrer URL.
	///
	/// The `webpageURL` is checked first, then the `referrerURL`. The search stops at the first match.
	///
	/// - Parameter activity: A valid NSUserActivity.
	/// - Returns: `true` when a matching link was found. Its handler is queued on the main queue, so it runs after this
	/// method returns.
	/// - Complexity: O(n) pattern checks per URL, where n is the number of registered links.
	/// - SeeAlso: ``UserFlowUniversalLink``.
	@discardableResult public static func handle(_ activity: NSUserActivity) -> Bool {
		let urls = [activity.webpageURL, activity.referrerURL].compactMap { $0 }
		guard !urls.isEmpty else { return false }
		
		for url in urls {
			let urlString = url.absoluteString
			for (userFlow, links) in UserFlowUniversalLink.record {
				if let universalLink = links.first(where: { urlString.hasMatch(regex: $0.pattern) }) {
					asyncMain {
						universalLink.handler(url, userFlow)
					}
					return true
				}
			}
		}
		
		return false
	}
	
	/// Simulates a Universal Link navigation inside the application itself.
	///
	/// The link goes through the same matching as a real universal link, see ``handle(_:)``.
	///
	/// - Parameter link: A universal link, either absolute or relative. A relative path is appended to the placeholder host
	/// `https://www.com/`.
	/// - Returns: `true` if a URL could be built and handled.
	/// - Important: Any string that contains `https` anywhere is used as-is, not only when it starts with it.
	@discardableResult public static func universalLink(into link: String) -> Bool {
		let finalLink = link.contains("https") ? link : "https://www.com/\(link)"
		guard let url = URL(string: finalLink) else { return false }
		let activity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
		activity.webpageURL = url
		return handle(activity)
	}
	
	/// Hashes the flow's identifier, so equal flows produce equal hash values.
	///
	/// - Parameter hasher: The hasher to combine the identifier into.
	public func hash(into hasher: inout Hasher) {
		hasher.combine(identifier)
	}
	
	/// Returns `true` when both flows have the same identifier.
	///
	/// - Parameters:
	///   - lhs: The first flow to compare.
	///   - rhs: The second flow to compare.
	/// - Returns: `true` if both flows share an identifier, otherwise `false`.
	public static func == (lhs: UserFlow, rhs: UserFlow) -> Bool {
		lhs.identifier == rhs.identifier
	}
// MARK: - Overridden Methods

}
#endif
