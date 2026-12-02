//
//  Created by Diney Bomfim on 5/3/23.
//

import Foundation
import UserNotifications

// MARK: - Definitions -

/// Time unit helpers that turn integers into `DateComponents`, such as `5.minutes`.
public extension Int {
	
	/// The value with the opposite sign.
	///
	/// - Returns: The receiver multiplied by -1.
	/// - Complexity: O(1).
	var negative: Int { self * -1 }

	/// Creates date components that hold this number of seconds.
	///
	/// Use it for date arithmetic, such as `Date() + 30.seconds`.
	///
	/// - Returns: Date components with `second` set to the receiver.
	/// - Complexity: O(1).
	var seconds: DateComponents { DateComponents(second: self) }

	/// Creates date components that hold this number of minutes.
	///
	/// Use it for date arithmetic, such as `Date() + 15.minutes`.
	///
	/// - Returns: Date components with `minute` set to the receiver.
	/// - Complexity: O(1).
	var minutes: DateComponents { DateComponents(minute: self) }

	/// Creates date components that hold this number of hours.
	///
	/// Use it for date arithmetic, such as `Date() + 2.hours`.
	///
	/// - Returns: Date components with `hour` set to the receiver.
	/// - Complexity: O(1).
	var hours: DateComponents { DateComponents(hour: self) }

	/// Creates date components that hold this number of days.
	///
	/// Use it for date arithmetic, such as `Date() + 7.days`.
	///
	/// - Returns: Date components with `day` set to the receiver.
	/// - Complexity: O(1).
	var days: DateComponents { DateComponents(day: self) }

	/// Creates date components that hold this number of months.
	///
	/// Use it for date arithmetic, such as `Date() + 3.months`.
	///
	/// - Returns: Date components with `month` set to the receiver.
	/// - Complexity: O(1).
	var months: DateComponents { DateComponents(month: self) }

	/// Creates date components that hold this number of years.
	///
	/// Use it for date arithmetic, such as `Date() + 1.years`.
	///
	/// - Returns: Date components with `year` set to the receiver.
	/// - Complexity: O(1).
	var years: DateComponents { DateComponents(year: self) }
}

// MARK: - Extension - DateComponents

/// Date arithmetic helpers for `DateComponents`.
public extension DateComponents {
	
	/// Negates every component that is set.
	///
	/// Unset components stay `nil`. Use the result to move a date backward when it is added to a date.
	///
	/// - Returns: A new `DateComponents` with each set value multiplied by -1.
	/// - Complexity: O(1).
	prefix static func - (components: DateComponents) -> DateComponents {
		var result = DateComponents()
		result.second = components.second?.negative
		result.minute = components.minute?.negative
		result.hour = components.hour?.negative
		result.day = components.day?.negative
		result.month = components.month?.negative
		result.year = components.year?.negative
		return result
	}
	
	/// Returns the date moved forward by the given components.
	///
	/// The calculation uses `Calendar.current` at the time of the call. If the calendar cannot compute the date, the current date is returned instead.
	///
	/// ```swift
	/// let reminder = Date() + 2.hours
	/// ```
	///
	/// - Parameters:
	///   - lhs: The starting date.
	///   - rhs: The components to add.
	/// - Returns: The shifted date, or `Date()` if the calendar cannot compute it.
	/// - Complexity: O(1).
	static func + (lhs: Date, rhs: DateComponents) -> Date { Calendar.current.date(byAdding: rhs, to: lhs) ?? Date() }
	/// Returns the date moved backward by the given components.
	///
	/// It adds the negated components, as in `lhs + (-rhs)`.
	///
	/// - Parameters:
	///   - lhs: The starting date.
	///   - rhs: The components to subtract.
	/// - Returns: The shifted date, or `Date()` if the calendar cannot compute it.
	/// - Complexity: O(1).
	static func - (lhs: Date, rhs: DateComponents) -> Date { lhs + (-rhs) }

	/// Moves the date forward in place by the given components.
	///
	/// - Parameters:
	///   - lhs: The date to update.
	///   - rhs: The components to add.
	/// - Complexity: O(1).
	static func += (lhs: inout Date, rhs: DateComponents) { lhs = lhs + rhs }

	/// Moves the date backward in place by the given components.
	///
	/// - Parameters:
	///   - lhs: The date to update.
	///   - rhs: The components to subtract.
	/// - Complexity: O(1).
	static func -= (lhs: inout Date, rhs: DateComponents) { lhs = lhs - rhs }
}

// MARK: - Extension - UNNotificationRequest

/// Factory and lifecycle helpers for local notification requests.
public extension UNNotificationRequest {
	
/// Keys used in the `userInfo` dictionary of a notification built by `UNNotificationRequest.init(seconds:title:message:universalLink:repeats:)`.
	///
	/// Read `Keys.url` from the notification's `content.userInfo` when the user opens the notification.
	struct Keys {
		/// The `userInfo` key that holds the universal link, stored under the string `"url"`.
		static let url: String = "url"
	}

	/// Creates a request that fires after a time interval, with a title, a body, and an optional link.
	///
	/// The request uses a time-interval trigger. Its identifier is built from `title.hashValue`, so two requests with the same title replace each other when both are pending. Swift seeds `hashValue` for each launch, so a request scheduled by an earlier launch has a different identifier and `cancel()` cannot find it. On tvOS, the content stays empty, so `title`, `message`, `universalLink`, and the badge are ignored. On other platforms, the app badge is set to 1 when the notification fires.
	///
	/// ```swift
	/// let request = UNNotificationRequest(seconds: 60, title: "Reminder", message: "Check your cart", universalLink: "https://example.com/cart")
	/// request.schedule()
	/// ```
	///
	/// - Parameters:
	///   - seconds: The delay before the notification fires. Apple requires at least 60 seconds when `repeats` is `true`.
	///   - title: The notification title. It also seeds the identifier.
	///   - message: The notification body.
	///   - universalLink: An optional URL string stored under `Keys.url`. The default is `nil`, which stores no link.
	///   - repeats: Whether the notification fires again at the same interval. The default is `false`.
	/// - Complexity: O(t), where t is the length of `title`, because the identifier hashes it.
	convenience init(seconds: TimeInterval, title: String, message: String, universalLink: String? = nil, repeats: Bool = false) {
		let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: repeats)
		let content = UNMutableNotificationContent()
		
#if os(tvOS)
#else
		content.title = title
		content.body = message
		content.sound = .default
		content.badge = 1
		
		if let validLink = universalLink {
			content.userInfo = [Keys.url : validLink]
		}
#endif
		self.init(identifier: "\(title.hashValue)", content: content, trigger: trigger)
	}
	
	/// Schedules the request, replacing any pending request with the same identifier.
	///
	/// The method removes a pending request that has the same identifier, then asks for notification permission. This request is added only if permission is granted. The system shows the permission prompt once, and later calls resolve with the stored decision. The add happens in the authorization callback, so it runs asynchronously after this method returns.
	///
	/// - Important: If permission is denied, nothing is scheduled and no error is reported.
	/// - Complexity: O(1) in app code. Delivery is handled by the system.
	func schedule() {
		let center = UNUserNotificationCenter.current()
		center.removePendingNotificationRequests(withIdentifiers: [identifier])
		center.requestAuthorization(options: [.alert, .badge, .sound]) { success, _ in
			guard success else { return }
			center.add(self)
		}
	}
	
	/// Removes the pending request that has this request's identifier.
	///
	/// Notifications that were already delivered stay in Notification Center. Only a pending request with a matching identifier is removed, so a request scheduled by an earlier launch is found only when its identifier matches.
	///
	/// - Complexity: O(1) in app code. Removal is handled by the system.
	func cancel() {
		let center = UNUserNotificationCenter.current()
		center.removePendingNotificationRequests(withIdentifiers: [identifier])
	}
}
