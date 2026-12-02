//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && os(iOS) && !os(visionOS)
import UIKit

// MARK: - Type -

/// A namespace of static helpers that play haptic feedback for notifications, impacts, and selection changes.
///
/// Use `HapticControl` when a tap, a success, or an error should be felt, without creating and keeping UIKit feedback
/// generators. Each call creates a generator, plays one feedback event, and lets the generator go. Choose it over the raw
/// generators for one-off feedback. Keep a generator yourself only when a feedback must be prepared ahead of time, for
/// example in a gesture that fires many times.
///
/// ```text
/// HapticControl.<method>(...)
///   hapticNotification(_:)  ─► UINotificationFeedbackGenerator.notificationOccurred(_:)
///   hapticImpact(_:)        ─► UIImpactFeedbackGenerator.impactOccurred()
///   hapticSelectionChanged()─► UISelectionFeedbackGenerator.selectionChanged()
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// final class CheckoutViewController: UIViewController {
///     func didPlaceOrder(succeeded: Bool) {
///         if succeeded {
///             HapticControl.hapticNotification(.success)
///         } else {
///             HapticControl.hapticNotification(.error)
///         }
///     }
///
///     @objc func didTapQuantityStepper() {
///         HapticControl.hapticImpact(.medium)
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. Each method creates a new UIKit generator on every call. The generator is not stored.
/// 2. The generator plays one event with the given type or style. The default type is `.success` for notifications, `.light`
/// for impacts, and the selection event takes no parameter.
/// 3. The generator is released when the method returns.
///
/// ## Thread safety
///
/// The type has no state and no locks. The methods create and use UIKit feedback generators, so call them on the main
/// thread like other UIKit code.
///
/// - Complexity: O(1) per call.
/// - Important: The feedback depends on the device hardware. On devices without haptic support, the calls have no visible effect.
/// - Important: Available only on iOS. The code is compiled out on other platforms, including visionOS.
/// - SeeAlso: ``hapticNotification(_:)``, ``hapticImpact(_:)``, ``hapticSelectionChanged()``.
public struct HapticControl {
	
// MARK: - Exposed Methods
	
	/// Plays a notification-style haptic event, such as success, warning, or error.
	///
	/// - Parameter type: The feedback type to play. The default is `.success`.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	public static func hapticNotification(_ type: UINotificationFeedbackGenerator.FeedbackType = .success) {
		let generator = UINotificationFeedbackGenerator()
		generator.notificationOccurred(type)
	}
	
	/// Plays an impact haptic event, such as a light or heavy tap.
	///
	/// - Parameter type: The impact style to play. The default is `.light`.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	public static func hapticImpact(_ type: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
		let generator = UIImpactFeedbackGenerator(style: type)
		generator.impactOccurred()
	}
	
	/// Plays a light haptic event for a change in selection, such as moving through a picker.
	///
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	public static func hapticSelectionChanged() {
		let generator = UISelectionFeedbackGenerator()
		generator.selectionChanged()
	}
}
#endif
