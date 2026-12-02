//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Definitions -

private class EventWrapper : NSObject {

	private var event: UIControl.Event
	private weak var control: UIControl?
	private var runnable: Callback?

	init(event: UIControl.Event, control: UIControl, runnable: Callback?) {
		self.event = event
		self.control = control
		self.runnable = runnable
		super.init()
		self.enable()
	}

	@objc
	private func run(_ control: UIControl) {
		runnable?()
	}

	private func enable() {
		control?.addTarget(self, action: #selector(run(_:)), for: event)
		objc_setAssociatedObject(control as Any, Unmanaged.passUnretained(self).toOpaque(), self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
	}

	private func disable() {
		control?.removeTarget(self, action: #selector(run(_:)), for: event)
		objc_setAssociatedObject(control as Any, Unmanaged.passUnretained(self).toOpaque(), nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
	}
	
	func shouldDisable(for controlEvent: UIControl.Event) -> Bool {
		guard event == controlEvent else { return true }
		disable()
		return false
	}
}

// MARK: - Extension - UIControl

/// Helpers for attaching closure actions and targets to control events.
///
/// Use `UIControl.setAction(for:_:)` to run a closure, or `UIControl.setTarget(_:action:for:)` to call a target and selector.
public extension UIControl {

// MARK: - Properties
	
	private var targets: [EventWrapper] {
		get { (objc_getAssociatedObject(self, Unmanaged.passUnretained(self).toOpaque()) as? [EventWrapper]) ?? [] }
		set { objc_setAssociatedObject(self, Unmanaged.passUnretained(self).toOpaque(), newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
	}

// MARK: - Protected Methods

// MARK: - Exposed Methods
	
	/// Replaces the closure that runs for one control event, so that each event keeps only one closure.
	///
	/// The new closure is stored on the control, and it runs whenever UIKit sends `controlEvent`. Any closure set earlier for the
	/// same event is removed first. Closures for other events are kept.
	///
	/// ```swift
	/// button.setAction(for: .touchUpInside) { print("Tapped") }
	/// ```
	///
	/// - Parameters:
	///   - controlEvent: The event that triggers the closure. The default is `.primaryActionTriggered`.
	///   - closure: The closure to run. Pass `nil` to clear the closure for this event, so that nothing runs.
	/// - Complexity: O(k), where k is the number of closures stored on this control.
	/// - Important: The closure is held by the control. If it captures the control strongly, the two keep each other alive.
	/// Capture the control weakly instead.
	/// - Important: Call it on the main thread, like other UIControl configuration.
	/// - SeeAlso: `UIControl.setTarget(_:action:for:)`.
	func setAction(for controlEvent: UIControl.Event = .primaryActionTriggered, _ closure: Callback?) {
		targets = targets.filter { $0.shouldDisable(for: controlEvent) }
		targets += [EventWrapper(event: controlEvent, control: self, runnable: closure)]
	}
	
	/// Replaces every target and action for the given events with one target and action.
	///
	/// This removes all existing targets for `controlEvents`, including those added by UIKit or by other code. It also detaches
	/// any closure set with `UIControl.setAction(for:_:)` for the same events. Those closures are no longer triggered, but their
	/// records stay on the control until the next `UIControl.setAction(for:_:)` call for that event.
	///
	/// - Parameters:
	///   - target: The object that receives the action.
	///   - action: The selector to call on `target`.
	///   - controlEvents: The events that trigger the action. The default is `.primaryActionTriggered`.
	/// - Complexity: O(t), where t is the number of targets registered for the control.
	/// - Important: Call it on the main thread, like other UIControl configuration.
	/// - SeeAlso: `UIControl.setAction(for:_:)`.
	func setTarget(_ target: Any,
				   action: Selector,
				   for controlEvents: UIControl.Event = .primaryActionTriggered) {
		removeTarget(nil, action: nil, for: controlEvents)
		addTarget(target, action: action, for: controlEvents)
	}
}

// MARK: - Extension - UIButton

/// Helpers that generate accessibility identifiers and labels for buttons.
public extension UIButton {
	
	/// Sets the button's accessibility identifier and label from its title or image.
	///
	/// The identifier is the title's original localization key, or the image's `accessibilityIdentifier` when there is no key.
	/// The label is the visible title, or the image's `accessibilityIdentifier` when there is no title.
	///
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread, like other UIKit accessibility updates.
	/// - SeeAlso: `UIControl.setAction(for:_:)`.
	func autogenerateAccessbility() {
		accessibilityIdentifier = titleLabel?.text?.originalKey ?? imageView?.image?.accessibilityIdentifier
		accessibilityLabel = titleLabel?.text ?? imageView?.image?.accessibilityIdentifier
	}
}
#endif
