//
//  Created by Diney Bomfim on 5/3/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Extension - CGSize

/// Named sizes for common interface elements.
public extension CGSize {
	
	/// A square of 36.67 by 36.67 points, the size that `UIWindow.dynamicIslandFrame` uses for the island.
	/// - Complexity: O(1).
	static var dynamicSquare: CGSize { .init(squared: 36.67) }
}

// MARK: - Type - StatusBarViewController

private class StatusBarViewController : UIViewController {
	
	private static var window: UIWindow?
	
#if os(iOS)
	override var prefersStatusBarHidden: Bool { true }
#endif
	
	private static func generateWindow() -> UIWindow {
		let topWindow = UIWindow.createWindowOverScene()
		topWindow.frame = UIWindow.keyBounds
		topWindow.backgroundColor = .clear
		topWindow.isUserInteractionEnabled = false
		topWindow.rootViewController = StatusBarViewController()
		return topWindow
	}
	
	static func setStatusBarHidden(_ hidden: Bool, animated: Bool) {
		if hidden {
			UIView.animate(withDuration: animated ? Constant.duration : 0) { window = generateWindow() }
		} else {
			UIView.animate(withDuration: animated ? Constant.duration : 0) {
				window?.isHidden = true
			} completion: { _ in
				window = hidden ? generateWindow() : nil
			}
		}
	}
}

// MARK: - Extension - NSLayoutConstraint

/// Helpers for comparing and configuring Auto Layout constraints.
public extension NSLayoutConstraint {
	
	/// Returns `true` when both constraints connect the same items, anchors, and relation.
	///
	/// The constant, multiplier, and priority are not compared, so a constraint with a new constant is still "like" the old one.
	/// This is the rule `UIView.removeConstraintsLike(_:)` and `UIView.setConstraints(_:removing:)` use.
	///
	/// - Parameter other: The constraint to compare with.
	/// - Returns: `true` if the items, anchors, and relation are identical.
	/// - Complexity: O(1).
	func isLike(_ other: NSLayoutConstraint) -> Bool {
		firstItem === other.firstItem &&
		secondItem === other.secondItem &&
		firstAnchor === other.firstAnchor &&
		secondAnchor === other.secondAnchor &&
		relation == other.relation
	}
	
	/// Sets the constraint's priority and returns the same constraint, so the call can be chained.
	///
	/// - Parameter new: The priority to set on this constraint.
	/// - Returns: The same constraint, with the new priority.
	/// - Complexity: O(1).
	/// - Important: The method changes the constraint it is called on. It doesn't create a copy.
	func priority(new: UILayoutPriority) -> Self {
		priority = new
		return self
	}
}

// MARK: - Extension - NSLayoutConstraint.Relation

/// Helpers that turn a relation into a dimension constraint.
public extension NSLayoutConstraint.Relation {
	
	/// Creates a constant constraint on a dimension, using this relation.
	///
	/// `.greaterThanOrEqual` and `.lessThanOrEqual` create the matching inequality. Any other value creates an equality.
	///
	/// - Parameters:
	///   - dimension: The width or height anchor to constrain.
	///   - constant: The constant value of the constraint.
	/// - Returns: A new, inactive constraint. Activate it yourself or pass it to `UIView.setConstraints(_:removing:)`.
	/// - Complexity: O(1).
	func constraint(_ dimension: NSLayoutDimension, constant: CGFloat) -> NSLayoutConstraint {
		switch self {
		case .greaterThanOrEqual:
			return dimension.constraint(greaterThanOrEqualToConstant: constant)
		case .lessThanOrEqual:
			return dimension.constraint(lessThanOrEqualToConstant: constant)
		default:
			return dimension.constraint(equalToConstant: constant)
		}
	}
}

// MARK: - Extension - NSObject

/// Helpers that give any object a name built from its type.
public extension NSObject {
	
	/// The name of the type, taken from its string description, such as `UIView` for `UIView.self`.
	///
	/// Use it for identifiers such as a storyboard ID. It isn't the runtime class name, so don't use it for lookups that need the
	/// full module-qualified name.
	/// - Complexity: O(1) for the type's description.
	static var name: String { "\(self)" }
}

// MARK: - Extension - UIApplication

/// Helpers for the shared application object and the status bar.
public extension UIApplication {
	
	/// The shared application, read through key-value coding of `UIApplication.shared`.
	///
	/// It is `nil` when key-value coding can't read the value.
	/// - Complexity: O(1).
	static var main: UIApplication? { UIApplication.value(forKeyPath: #keyPath(UIApplication.shared)) as? UIApplication }
	
	/// Hides or shows the status bar.
	///
	/// Hiding shows a transparent window over the scene whose root controller hides the status bar. Showing hides that window.
	/// - Parameters:
	///   - hidden: `true` to hide the status bar, `false` to show it.
	///   - animated: `true` to animate the change over ``Constant/duration``.
	/// - Complexity: O(1).
	/// - Important: Hiding again creates another window and replaces the stored one, without hiding the previous window.
	/// - Important: Call it on the main thread.
	static func setStatusBarHidden(_ hidden: Bool, animated: Bool) {
		StatusBarViewController.setStatusBarHidden(hidden, animated: animated)
	}
}

// MARK: - Extension - CGFloat

/// Helpers that map a progress value to the items of an evenly divided sequence.
public extension CGFloat {
	
	/// The width of the key window, in points. It is zero when there is no key window.
	/// - Complexity: O(w), where w is the number of windows in the first connected window scene.
	static var windowWidth: CGFloat { UIWindow.keyFrame.width }
	
	/// The height of the key window, in points. It is zero when there is no key window.
	/// - Complexity: O(w), where w is the number of windows in the first connected window scene.
	static var windowHeight: CGFloat { UIWindow.keyFrame.height }
	
	/// Returns how close this progress value is to the item at `index`, as a value from 0 to 1.
	///
	/// The progress range 0...1 is split into `count` equal segments, and each item sits at the start of its segment. The result
	/// is 1 at an item's position and falls linearly to 0 one segment away. The last item stays at 1 once the progress reaches
	/// its segment. Use it to fade items in and out as a progress value moves across them.
	///
	/// ```swift
	/// let progress: CGFloat = 0.5
	/// let strength = progress.proximity(to: 1, within: 4)
	/// ```
	///
	/// - Parameters:
	///   - index: The zero-based position of the item.
	///   - count: The number of items.
	/// - Returns: A value from 0 to 1. When `count` is 1 or less, the receiver is returned unchanged.
	/// - Complexity: O(1).
	func proximity(to index: Int, within count: Int) -> CGFloat {
		guard count > 1 else { return self }
		let length = 1.0 / CGFloat(count)
		let position = CGFloat(index) * length
		let offset = abs((self - position) / length)
		guard index < count - 1 || self < 1.0 - length else { return 1.0 }
		let proximity = (0.0...1.0).clamped(1.0 - offset)
		return proximity
	}
}

// MARK: - Extension - [UIView]

/// Helpers that act on a group of views at once.
public extension Array where Element == UIView {
	
	/// Removes every view in the array from its superview.
	///
	/// Views without a superview are skipped by UIKit. The array itself is not changed.
	/// - Complexity: O(n), where n is the number of views.
	func removeAllFromSuperview() { forEach { $0.removeFromSuperview() } }
	
	/// Sets each view's `alphaVisible` from a progress value, so that one view is fully visible and its neighbors fade.
	///
	/// The view at index `i` gets `CGFloat.proximity(to:within:)` for `percentage` and the array's count.
	///
	/// - Parameter percentage: The progress value, from 0 to 1.
	/// - Complexity: O(n), where n is the number of views.
	func transitionViews(to percentage: CGFloat) {
		enumerated().forEach { index, view in
			view.alphaVisible = percentage.proximity(to: index, within: count)
		}
	}
}

// MARK: - Extension - UIView

/// Helpers that search the view tree, find the responder chain, and pin views with Auto Layout.
///
/// These helpers cover the common tasks around a view's position in the tree: finding descendants by type or class name,
/// finding the first responder or the owning view controller, and attaching a child with constraints in one call. They are
/// plain UIKit calls with less boilerplate, so choose them over writing the same loops and anchor code by hand.
///
/// ```text
/// UIView
/// ├── frameInWindow                          bounds ─► window coordinates
/// ├── allSubviews(where:) / allSubviews(named:)  every matching descendant
/// ├── firstSubview(named:) / firstSubviewOf()    first match in the whole subtree
/// ├── allSubviewOf() / firstOf()             typed search, firstOf() also checks self
/// ├── findFirstResponder()                   first responder among the descendants
/// ├── findViewController()                   first UIViewController on the responder chain
/// ├── setConstraints(_:removing:)            replace constraints that look alike
/// ├── setConstraintsFitting(child:)          pin a child to this view's edges
/// └── setConstraintsToSafeAreaFitting(child:) pin a child to the safe area
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// final class ProfileViewController: UIViewController {
///     override func viewDidLoad() {
///         super.viewDidLoad()
///
///         let card = UIView(background: .secondarySystemBackground)
///         let avatar = UIImageView()
///
///         view.addSubview(card)
///         card.addSubview(avatar)
///
///         view.setConstraintsFitting(child: card, edges: .init(all: 16))
///         card.setConstraintsFitting(child: avatar, width: 64, height: 64, top: 16, centerX: 0)
///
///         let labels: [UILabel] = card.allSubviewOf()
///         labels.forEach { $0.textAlignment = .center }
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. The search helpers recurse through `subviews`. Each level adds its direct matches first, then the matches inside each child.
/// 2. The `named:` helpers compare the class name from `NSStringFromClass` with `contains`, so they match substrings.
/// 3. The `setConstraints` helpers remove the existing constraints that are like the new ones, using
/// `NSLayoutConstraint.isLike(_:)`, and then add the new ones.
/// 4. The `setConstraintsFitting` helpers build anchor constraints or visual-format constraints, and turn off autoresizing
/// on the child.
/// 5. `UIView.findFirstResponder()` walks the subviews depth-first. `UIView.findViewController()` walks the `next` responder chain.
///
/// ## Thread safety
///
/// These helpers read and change the view hierarchy and its constraints. Call them on the main thread.
///
/// - Complexity: The search helpers cost O(n·d), where n is the number of views in the subtree and d is its depth. The
/// constraint helpers cost O(c·l), where c is the number of constraints on the view and l is the number of new constraints.
/// - Important: `UIView.firstSubview(named:)` and `UIView.firstSubviewOf()` search the whole subtree before returning the first match.
/// They don't stop early.
/// - Important: The constraint helpers set `translatesAutoresizingMaskIntoConstraints` to `false` on the child.
/// - SeeAlso: `NSLayoutConstraint.isLike(_:)`, `UIWindow.key`, `UIViewController.topMost`.
public extension UIView {
	
	/// The view's bounds converted to window coordinates.
	///
	/// Use it after the view is added to a window. Outside a window, the result isn't meaningful.
	/// - Complexity: O(d), where d is the depth of the view in the hierarchy.
	var frameInWindow: CGRect { convert(bounds, to: window) }
	
// MARK: - Constructors
	
	/// Creates a view with a size, a background, and constraints that fix that size.
	///
	/// Only the non-`nil` width and height get a constraint. Autoresizing is turned off.
	///
	/// - Parameters:
	///   - width: The width of the view and the constant of its width constraint. The default is `nil`, which means no width.
	///   - height: The height of the view and the constant of its height constraint. The default is `nil`, which means no height.
	///   - relation: The relation of the size constraints. Use `.equal`, `.greaterThanOrEqual`, or `.lessThanOrEqual`.
	///   - background: The background color of the view. The default is `nil`.
	/// - Complexity: O(1).
	convenience init(width: CGFloat? = nil,
					 height: CGFloat? = nil,
					 relation: NSLayoutConstraint.Relation,
					 background: UIColor? = nil) {
		self.init(frame: .init(width: width ?? 0, height: height ?? 0))
		self.backgroundColor = background
		setConstraints(width: width, height: height, relation: relation)
	}
	
	/// Creates a view with a frame, a background, an optional content mode, and optional constraints that match the frame.
	///
	/// - Parameters:
	///   - frame: The initial frame. The default is `.zero`.
	///   - background: The background color of the view. The default is `nil`.
	///   - useConstraints: `true` to add width and height constraints equal to the frame's size. The default is `false`.
	///   - mode: The content mode. The default is `nil`, which keeps the UIKit default.
	/// - Complexity: O(1).
	convenience init(frame: CGRect = .zero, background: UIColor? = nil, useConstraints: Bool = false, mode: ContentMode? = nil) {
		self.init(frame: frame)
		self.backgroundColor = background
		
		if let newMode = mode {
			self.contentMode = newMode
		}
		
		if useConstraints {
			setConstraints(width: frame.width, height: frame.height)
		}
	}
	
// MARK: - Exposed Methods
	
	/// Returns every descendant view that satisfies the condition.
	///
	/// The result lists the direct subviews that match first. Then it lists the matches inside each subview, in subview order.
	///
	/// - Parameter isIncluded: A closure that decides whether a view is included.
	/// - Returns: The matching views. The array is empty when nothing matches.
	/// - Complexity: O(n·d), where n is the number of views in the subtree and d is its depth, because each level's results are
	/// copied into its parent's array.
	func allSubviews(where isIncluded: (UIView) -> Bool) -> [UIView] {
		var views = [UIView]()
		
		views += subviews.filter(isIncluded)

		subviews.forEach { subview in
			views += subview.allSubviews(where: isIncluded)
		}
		
		return views
	}
	
	/// Returns every descendant view whose runtime class name contains the given text.
	///
	/// The match is a case-sensitive substring test on the class name from `NSStringFromClass`. For example, `"Label"` matches
	/// `UILabel` and any subclass with `Label` in its name.
	///
	/// - Parameter named: The text to search for in the class names.
	/// - Returns: The matching views. The array is empty when nothing matches.
	/// - Complexity: O(n·d), where n is the number of views in the subtree and d is its depth.
	func allSubviews(named: String) -> [UIView] {
		allSubviews { NSStringFromClass($0.classForCoder).contains(named) }
	}
	
	/// Returns the first descendant whose runtime class name contains the given text.
	///
	/// The search collects every match before choosing the first one, so the whole subtree is visited.
	///
	/// - Parameter named: The text to search for in the class names.
	/// - Returns: The first matching view, or `nil` if not found.
	/// - Complexity: O(n·d), where n is the number of views in the subtree and d is its depth.
	func firstSubview(named: String) -> UIView? {
		(allSubviews(named: named)).first
	}
	
	/// Returns every descendant view of the given type.
	///
	/// Use a type annotation to pick the type, for example `let labels: [UILabel] = card.allSubviewOf()`.
	///
	/// - Returns: The descendant views that are instances of `T`. The array is empty when there are none.
	/// - Complexity: O(n·d), where n is the number of views in the subtree and d is its depth.
	func allSubviewOf<T>() -> [T] {
		var views = [T]()
		
		views += subviews.compactMap { $0 as? T }

		subviews.forEach { subview in
			views += subview.allSubviewOf() as [T]
		}
		
		return views
	}
	
	/// Returns the first descendant view of the given type.
	///
	/// The search collects every match before choosing the first one, so the whole subtree is visited.
	///
	/// - Returns: The first descendant of type `T`, or `nil` if not found.
	/// - Complexity: O(n·d), where n is the number of views in the subtree and d is its depth.
	func firstSubviewOf<T>() -> T? {
		(allSubviewOf() as [T]).first
	}
	
	/// Returns this view if it is of type `T`, otherwise the first descendant of type `T`.
	///
	/// - Returns: The view itself or its first descendant of type `T`, or `nil` if neither exists.
	/// - Complexity: O(1) when `self` is of type `T`. Otherwise O(n·d), where n is the number of views in the subtree and d is its depth.
	func firstOf<T>() -> T? {
		self as? T ?? firstSubviewOf()
	}
	
	/// Returns the first descendant view that is the first responder.
	///
	/// The search looks at the subviews, not at this view, and goes depth-first in subview order.
	///
	/// - Returns: The first responder among the descendants, or `nil` if none is first responder.
	/// - Complexity: O(n), where n is the number of views in the subtree.
	/// - Important: Call it on the main thread.
	func findFirstResponder() -> UIView? {
		for subview in subviews {
			if subview.isFirstResponder {
				return subview
			}
			
			if let recursiveSubView = subview.findFirstResponder() {
				return recursiveSubView
			}
		}

		return nil
	}
	
	/// Returns the nearest view controller on the responder chain above this view.
	///
	/// The walk starts at the view's `next` responder, so this view is not checked. A view controller's own `view` therefore
	/// returns the controller.
	///
	/// - Returns: The first `UIViewController` found along the chain, or `nil` if the chain has none.
	/// - Complexity: O(d), where d is the number of responders above this view.
	/// - Important: Call it on the main thread.
	func findViewController() -> UIViewController? {
		var responder: UIResponder? = self
		
		while responder != nil {
			responder = responder?.next
			guard let viewController = responder as? UIViewController else { continue }
			return viewController
		}

		return nil
	}
	
	/// Removes every gesture recognizer of the given type from the view.
	///
	/// Subclasses count as matches, so removing `UIPanGestureRecognizer` also removes a `UIHorizontalPanGestureRecognizer`.
	///
	/// - Parameter kind: The type of gesture recognizer to remove.
	/// - Complexity: O(g), where g is the number of gesture recognizers on the view.
	/// - Important: Call it on the main thread.
	func removeAllGesture<T : UIGestureRecognizer>(of kind: T.Type) {
		gestureRecognizers?.forEach { gesture in
			guard gesture is T else { return }
			removeGestureRecognizer(gesture)
		}
	}
	
	/// Removes the constraints on this view that are like any constraint in the list.
	///
	/// It uses `NSLayoutConstraint.isLike(_:)` to decide if a constraint is like another one. Constraints on the superview or
	/// the child are not checked, only the ones stored on this view.
	///
	/// - Parameter list: A list of constraints to be removed when similar.
	/// - Complexity: O(c·l), where c is the number of constraints on this view and l is the length of the list.
	/// - Important: Call it on the main thread.
	func removeConstraintsLike(_ list: [NSLayoutConstraint]) {
		constraints.forEach { item in
			guard list.filter(item.isLike).first != nil else { return }
			removeConstraint(item)
		}
	}
	
	/// Replaces the constraints that look like the given ones with the new list.
	///
	/// The old constraints are chosen by `UIView.removeConstraintsLike(_:)`, using the `removing` list or, by default, the new list. Then
	/// the new list is added. Using this method does not affect `translatesAutoresizingMaskIntoConstraints`.
	///
	/// - Parameters:
	///   - list: The list of new constraints to be set.
	///   - removing: A list of old constraints to be removed before. The default value is `nil`, which means the new ones will override.
	/// - Complexity: O(c·l), where c is the number of constraints on this view and l is the length of the list.
	/// - Important: Call it on the main thread.
	func setConstraints(_ list: [NSLayoutConstraint], removing: [NSLayoutConstraint]? = nil) {
		removeConstraintsLike(removing ?? list)
		addConstraints(list)
	}
	
	/// Sets width and height constraints on this view, replacing the existing ones of the same kind.
	///
	/// A `nil` width or height removes the existing constraint of that kind, and adds none. The option `allowAutoresizing` sets
	/// `translatesAutoresizingMaskIntoConstraints` on this view.
	///
	/// - Parameters:
	///   - width: The width constant. If `nil`, the existing width constraint will be remove.
	///   - height: The height constant. If `nil`, the existing height constraint will be remove.
	///   - relation: The relation of the value with the constraints. The default is `equal`.
	///   - priority: The UILayoutPriority of the constraints. The default is `required`.
	///   - allowAutoresizing: Indicates the value to be set at `translatesAutoresizingMaskIntoConstraints`. The default is `false`.
	/// - Complexity: O(c), where c is the number of constraints on this view.
	/// - Important: Call it on the main thread.
	func setConstraints(width: CGFloat?,
						height: CGFloat?,
						relation: NSLayoutConstraint.Relation = .equal,
						priority: UILayoutPriority = .required,
						allowAutoresizing: Bool = false) {
		let items = [
			relation.constraint(widthAnchor, constant: width ?? 0.0).priority(new: priority),
			relation.constraint(heightAnchor, constant: height ?? 0.0).priority(new: priority)
		]
		
		let validItems = zip([width, height], items).compactMap { $0 != nil ? $1 : nil }
		
		translatesAutoresizingMaskIntoConstraints = allowAutoresizing
		setConstraints(validItems, removing: items)
	}
	
	/// Pins the child to this view's edges, inset by the given values.
	///
	/// The child's `translatesAutoresizingMaskIntoConstraints` is set to `false`. The constraints are added to this view.
	///
	/// ```swift
	/// container.setConstraintsFitting(child: label, edges: .init(all: 8))
	/// ```
	///
	/// - Parameters:
	///   - child: The child view.
	///   - edges: The insets from this view's edges. `left` is the leading inset and `right` is the trailing inset. The default is `zero`.
	/// - Complexity: O(1). The number of constraints is fixed at four.
	/// - Important: Call it on the main thread.
	func setConstraintsFitting(child: UIView, edges: UIEdgeInsets = .zero) {
		let views = ["c" : child]
		let hQuery = "H:|-(\(edges.left))-[c]-(\(edges.right))-|"
		let vQuery = "V:|-(\(edges.top))-[c]-(\(edges.bottom))-|"
		let items = NSLayoutConstraint.constraints(withVisualFormat: hQuery, metrics: nil, views: views) +
			NSLayoutConstraint.constraints(withVisualFormat: vQuery, metrics: nil, views: views)
		
		child.translatesAutoresizingMaskIntoConstraints = false
		setConstraints(items)
	}
	
	/// Pins the child to this view's safe area edges. Each edge given a value gets a constraint, and `nil` edges get none.
	///
	/// Positive values move the child inward from the top and leading edges, and from the bottom and trailing edges. The
	/// child's `translatesAutoresizingMaskIntoConstraints` is set to `false`.
	///
	/// - Parameters:
	///   - child: The child view.
	///   - top: The top constant of the child. The default is `nil`.
	///   - leading: The leading constant of the child. The default is `nil`.
	///   - bottom: The bottom constant of the child. The default is `nil`.
	///   - trailing: The trailing constant of the child. The default is `nil`.
	/// - Complexity: O(1). At most four constraints are created.
	/// - Important: Call it on the main thread.
	func setConstraintsToSafeAreaFitting(child: UIView,
										 top: CGFloat? = nil,
										 leading: CGFloat? = nil,
										 bottom: CGFloat? = nil,
										 trailing: CGFloat? = nil) {
		var items: [NSLayoutConstraint] = []
		
		if let value = top { items.append(child.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: value)) }
		if let value = leading { items.append(child.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: value)) }
		if let value = bottom { items.append(child.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -value)) }
		if let value = trailing { items.append(child.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -value)) }
		
		child.translatesAutoresizingMaskIntoConstraints = false
		setConstraints(items)
	}
	
	/// Adds conditional constraints that position and size a child relative to this view.
	///
	/// A value given for an option creates one constraint. When `nil` is provided, no constraint is set for it. The child's
	/// `translatesAutoresizingMaskIntoConstraints` is set to `false`. The position constraints are relative to this view's
	/// edges, and the bottom and trailing values are negated, so positive values move the child inward.
	///
	/// ```swift
	/// container.setConstraintsFitting(child: badge, width: 24, height: 24, top: 8, trailing: 8)
	/// ```
	///
	/// - Parameters:
	///   - child: The child view.
	///   - width: The width constant of the child. The default is `nil`.
	///   - height: The height constant of the child. The default is `nil`.
	///   - top: The top constant of the child. The default is `nil`.
	///   - leading: The leading constant of the child. The default is `nil`.
	///   - bottom: The bottom constant of the child. The default is `nil`.
	///   - trailing: The trailing constant of the child. The default is `nil`.
	///   - centerX: The centerX constant of the child. The default is `nil`.
	///   - centerY: The centerY constant of the child. The default is `nil`.
	/// - Complexity: O(1). At most eight constraints are created.
	/// - Important: Call it on the main thread.
	func setConstraintsFitting(child: UIView,
							   width: CGFloat? = nil,
							   height: CGFloat? = nil,
							   top: CGFloat? = nil,
							   leading: CGFloat? = nil,
							   bottom: CGFloat? = nil,
							   trailing: CGFloat? = nil,
							   centerX: CGFloat? = nil,
							   centerY: CGFloat? = nil) {
		var items: [NSLayoutConstraint] = []
		
		if let value = top { items.append(child.topAnchor.constraint(equalTo: topAnchor, constant: value)) }
		if let value = leading { items.append(child.leadingAnchor.constraint(equalTo: leadingAnchor, constant: value)) }
		if let value = bottom { items.append(child.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -value)) }
		if let value = trailing { items.append(child.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -value)) }
		if let value = centerX { items.append(child.centerXAnchor.constraint(equalTo: centerXAnchor, constant: value)) }
		if let value = centerY { items.append(child.centerYAnchor.constraint(equalTo: centerYAnchor, constant: value)) }
		if let value = width { items.append(child.widthAnchor.constraint(equalToConstant: value)) }
		if let value = height { items.append(child.heightAnchor.constraint(equalToConstant: value)) }
		
		child.translatesAutoresizingMaskIntoConstraints = false
		setConstraints(items)
	}
	
	/// Scales the view so its width matches the superview's width, and resets its frame origin to zero.
	///
	/// The scale is the superview's width divided by the view's frame width. It is applied as a transform. The view does nothing
	/// when its frame width is zero.
	///
	/// - Complexity: O(1).
	/// - Important: With no superview, the superview width is zero, so the scale becomes zero and the view disappears.
	/// - Important: Call it on the main thread.
	func scaleToFitInSuperview() {
		guard frame.width > 0 else { return }
		transform = .identity
		let width = superview?.frame.width ?? 0
		let scale = width / frame.width
		transform = .init(scaleX: scale, y: scale)
		frame = .init(origin: .zero, size: frame.size)
	}
}

// MARK: - Extension - UIStackView

/// Helpers for creating stack views in one call.
public extension UIStackView {
	
	/// Creates a stack view with the given arranged subviews, axis, spacing, distribution, and alignment.
	///
	/// - Parameters:
	///   - subviews: The arranged subviews, in order.
	///   - axis: The layout axis, horizontal or vertical.
	///   - spacing: The space between the arranged subviews. The default is `16`.
	///   - distribution: How the subviews are sized along the axis. The default is `.equalSpacing`.
	///   - alignment: How the subviews are aligned across the axis. The default is `.fill`.
	/// - Complexity: O(s), where s is the number of subviews.
	convenience init(_ subviews: [UIView],
					 axis: NSLayoutConstraint.Axis,
					 spacing: CGFloat = 16,
					 distribution: UIStackView.Distribution = .equalSpacing,
					 alignment: UIStackView.Alignment = .fill) {
		self.init(arrangedSubviews: subviews)
		self.spacing = spacing
		self.axis = axis
		self.distribution = distribution
		self.alignment = alignment
	}
}

// MARK: - Extension - UIModalPresentationStyle

/// Helpers that classify a modal presentation style.
public extension UIModalPresentationStyle {
	
	/// Returns `true` if the current presentation is set to `custom` or `none` or `automatic`.
	///
	/// The `automatic` case is checked only on iOS 13 and later. The other styles return `false`.
	/// - Complexity: O(1).
	var isModal: Bool {
		var oldModal = self == .custom || self == .none
		
		if #available(iOS 13.0, *) {
			oldModal = oldModal || self == .automatic
		}
		
		return oldModal
	}
}

// MARK: - Extension - UIWindow

/// Helpers for finding the key window and the top controller, and for the status bar and dynamic island.
///
/// Most of the lookups here start from `UIWindow.key`, which is the key window of the first connected window scene. Without a key
/// window, they return `nil` or `.zero`.
///
/// ```text
/// UIWindow.all          windows of the first connected window scene
///   └── UIWindow.key    the window whose isKeyWindow is true
///         ├── rootViewController ─► topMost ─► topViewController
///         ├── keyFrame, keyBounds, keySafeAreaInsets
///         └── firstSubviewOf() ─► topTabBar
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// func presentFromTop(_ controller: UIViewController) {
///     guard let top = UIWindow.topViewController else { return }
///     top.present(controller, animated: true)
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. `UIWindow.all` reads the `windows` of the first `UIWindowScene` in `connectedScenes`. Before iOS 13, it reads the application's windows.
/// 2. `UIWindow.key` returns the first window in `UIWindow.all` whose `isKeyWindow` is `true`.
/// 3. `UIWindow.topViewController` follows `UIViewController.topMost` from the key window's root controller.
/// 4. `UIWindow.dynamicIslandFrame` estimates the island from the top safe area and the window size, with fixed sizes for known screens.
///
/// ## Thread safety
///
/// These properties read UIKit scene and window state. Call them on the main thread.
///
/// - Complexity: O(s + w), where s is the number of connected scenes and w is the number of windows in the first window scene.
/// - Important: `UIWindow.all` only checks the first connected window scene. A key window in another scene is not returned.
/// - SeeAlso: `UIViewController.topMost`, `UIApplication.setStatusBarHidden(_:animated:)`.
public extension UIWindow {
	
#if os(iOS) && !os(visionOS)
	/// The frame of the status bar, as reported by the window's scene.
	///
	/// It uses the scene's status bar manager on iOS 13 and later, and the application's status bar before that. It returns `.zero`
	/// when the value isn't available.
	/// - Complexity: O(1).
	var statusBarFrame: CGRect {
		guard #available(iOS 13.0, *) else { return UIApplication.main?.statusBarFrame ?? .zero }
		return windowScene?.statusBarManager?.statusBarFrame ?? .zero
	}
#endif
	
	/// The estimated frame of the dynamic island, or `nil` when the window has none.
	///
	/// The window is treated as having an island when its top safe area is at least 59 points. The height is
	/// `CGSize.dynamicSquare`'s height, and the width is 115 points on a 393 by 852 window and 125 points otherwise. The island is
	/// centered horizontally, and its bottom edge sits 11 points above the top of the safe area.
	/// - Complexity: O(1).
	/// - Important: This is an estimate from fixed sizes, not a value reported by UIKit.
	var dynamicIslandFrame: CGRect? {
		guard safeAreaInsets.top >= 59 else { return nil }
		let height: CGFloat = CGSize.dynamicSquare.height
		let width: CGFloat
		
		switch bounds.size {
		case CGSize(width: 430, height: 932):
			width = 125
		case CGSize(width: 393, height: 852):
			width = 115
		default:
			width = 125
		}
		
		return .init(x: (bounds.width * 0.5) - (width * 0.5), y: safeAreaInsets.top - height - 11, width: width, height: height)
	}
	
	/// Indicates whether the window has a dynamic island, based on `UIWindow.dynamicIslandFrame`.
	/// - Complexity: O(1).
	var hasDynamicIsland: Bool { dynamicIslandFrame != nil }
	
	/// Returns the windows of the first connected window scene, or the application's windows before iOS 13.
	///
	/// The result is empty when there is no application or no window scene.
	/// - Complexity: O(s + w), where s is the number of connected scenes and w is the number of windows in the first window scene.
	static var all: [UIWindow] {
		guard #available(iOS 13.0, *) else { return UIApplication.main?.windows ?? [] }
		return UIApplication.main?.connectedScenes.compactMap({ $0 as? UIWindowScene }).first?.windows ?? []
	}
	
	/// The first window in `UIWindow.all` that is the key window, or `nil` if there is none.
	/// - Complexity: O(s + w), where s is the number of connected scenes and w is the number of windows in the first window scene.
	static var key: UIWindow? { all.first { $0.isKeyWindow } }
	
	/// The top-most view controller of the key window, or `nil` when there is no key window.
	///
	/// It is the same as `UIViewController.topMost` on the key window's root controller, or the root controller itself when
	/// `topMost` is `nil`.
	/// - Complexity: O(s + w + d), where d is the depth of the presentation and navigation chain.
	static var topViewController: UIViewController? { key?.rootViewController?.topMost ?? key?.rootViewController }
	
	/// The first tab bar in the key window's subtree, or `nil` if there is none.
	///
	/// The search visits the whole subtree before it returns.
	/// - Complexity: O(s + w + n·d), where n is the number of views in the key window's subtree and d is its depth.
	static var topTabBar: UITabBar? { key?.firstSubviewOf() }
	
	/// The frame of the key window, or `.zero` when there is no key window.
	/// - Complexity: O(s + w).
	static var keyFrame: CGRect { key?.frame ?? .zero }
	
	/// The bounds of the key window, or `.zero` when there is no key window.
	/// - Complexity: O(s + w).
	static var keyBounds: CGRect { key?.bounds ?? .zero }
	
	/// The safe area insets of the key window, or `.zero` when there is no key window.
	/// - Complexity: O(s + w).
	static var keySafeAreaInsets: UIEdgeInsets { key?.safeAreaInsets ?? .zero }
	
	/// Hides the window and detaches it from its scene.
	///
	/// On iOS 13 and later, the window's `windowScene` is set to `nil`. Earlier versions only hide the window.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	func removeFromScene() {
		isHidden = true

		if #available(iOS 13, *) {
			windowScene = nil
		}
	}
	
	/// Creates a new window in the first connected scene and makes it the key, visible window.
	///
	/// The window gets an empty `UIViewController` as its root. If no window scene is available, or the system is older than iOS 13,
	/// the method returns a new window with no scene. That window has no root controller and is neither key nor visible.
	///
	/// - Returns: The newly created UIWindow object.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	static func createWindowOverScene() -> UIWindow {
		guard
			#available(iOS 13.0, *),
			let scene = UIApplication.main?.connectedScenes.first as? UIWindowScene
		else { return .init() }
		
		let window = UIWindow(windowScene: scene)
		window.rootViewController = UIViewController()
		window.makeKeyAndVisible()
		return window
	}
	
	/// Sets the status bar state. It does the same as `UIApplication.setStatusBarHidden(_:animated:)`.
	///
	/// - Parameters:
	///   - hidden: A `bool` indicating if the bar will hide or show.
	///   - animated: A `bool` indicating if the transition will be animated.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	static func setStatusBarHidden(_ hidden: Bool, animated: Bool) {
		StatusBarViewController.setStatusBarHidden(hidden, animated: animated)
	}
}

// MARK: - Extension - UIViewController

/// Helpers for finding the visible controller, navigating the stack, and managing child controllers and keyboard insets.
public extension UIViewController {
	
// MARK: - Properties
	
	/// Returns the current top most view controller. When presenting modals and secondary navigation controllers
	/// this will return the top most.
	///
	/// The walk follows the visible controller of a navigation stack, the presented controller, and the selected tab. A modal
	/// that a navigation controller presents itself is not followed, because only the stack's visible controller is checked.
	/// - Returns: The top-most controller, or `nil` when a tab bar controller has no selected controller.
	/// - Complexity: O(d), where d is the depth of the presentation and navigation chain.
	var topMost: UIViewController? {
		switch self {
		case let navigation as UINavigationController:
			return navigation.visibleViewController?.topMost
		case let presented where presentedViewController != nil:
			return presented.presentedViewController?.topMost
		case let tabbar as UITabBarController:
			return tabbar.selectedViewController?.topMost
		default:
			return self
		}
	}
	
	/// Returns the modal presentation style of the current navigation or view controller.
	///
	/// The style of the navigation controller is used when the controller is inside one. Otherwise, the controller's own style is used.
	/// - Complexity: O(1).
	var modalStyle: UIModalPresentationStyle { navigationController?.modalPresentationStyle ?? modalPresentationStyle }
	
	/// Identifies if the current ViewController is being presented inside a Modal.
	///
	/// It is `true` when `UIViewController.modalStyle` is a modal style, or when the navigation controller has a presenting controller.
	/// - Complexity: O(1).
	var isPresentingAsModal: Bool {
		let hasCustomStyle = modalStyle.isModal
		return hasCustomStyle ? true : navigationController?.presentingViewController != nil
	}
	
	/// Returns true if there are other controllers on the current navigation stack, otherwise false.
	///
	/// It is `false` when the controller is not inside a navigation controller.
	/// - Complexity: O(1).
	var hasNavigationStack: Bool { (navigationController?.viewControllers.count ?? 0) > 1 }
	
// MARK: - Protected Methods
	
// MARK: - Exposed Methods
	
	/// Forces a given user interface style on this controller.
	///
	/// The style is applied on iOS 13 and later. On earlier versions, the method does nothing.
	///
	/// - Parameter with: The `UIUserInterfaceStyle` to be used.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	func overrideUserInterfaceStyle(with: UIUserInterfaceStyle) {
		if #available(iOS 13.0, *) {
			overrideUserInterfaceStyle = with
		}
	}
	
	/// Dismisses this controller if it is a lone modal, otherwise pops it from its navigation stack.
	///
	/// When the controller is presented as a modal and has no navigation stack, it is dismissed with animation. Otherwise, the
	/// navigation controller pops it with animation. If there is no navigation controller, nothing is popped.
	///
	/// - Parameter completion: A closure that runs when the Core Animation transaction completes. The default is `nil`.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	/// - SeeAlso: `UIViewController.backToRootViewController(completion:)`.
	func dismissOrPop(completion: Callback? = nil) {
		if isPresentingAsModal && !hasNavigationStack {
			dismiss(animated: true, completion: completion)
		} else {
			CATransaction.begin()
			CATransaction.setCompletionBlock(completion)
			navigationController?.popViewController(animated: true)
			CATransaction.commit()
		}
	}
	
	/// Returns to the root of the app: it dismisses this controller, then pops the navigation stacks to their roots.
	///
	/// The method first runs `UIViewController.dismissOrPop(completion:)`. Then it dismisses any controller presented by the window's root
	/// controller, without animation. It pops the selected tab's navigation stack, or the root navigation stack, to its root with
	/// animation. If the view isn't in a window, the steps after the first pop are skipped.
	///
	/// - Parameter completion: An optional closure to be executed when the navigation operation completes.
	/// - Complexity: O(s), where s is the number of controllers that are popped.
	/// - Important: Call it on the main thread.
	/// - SeeAlso: `UIViewController.dismissOrPop(completion:)`.
	func backToRootViewController(completion: Callback? = nil) {
		if let callback = completion {
			CATransaction.setCompletionBlock { callback() }
		}
		
		CATransaction.begin()
		dismissOrPop()
		
		guard let rootController = view.window?.rootViewController else { return }
		rootController.dismiss(animated: false)
		
		if let tabBarController = rootController as? UITabBarController {
			(tabBarController.selectedViewController as? UINavigationController)?.popToRootViewController(animated: true)
		} else if let navigationController = rootController as? UINavigationController {
			navigationController.popToRootViewController(animated: true)
		} else {
			rootController.navigationController?.popToRootViewController(animated: true)
		}
		
		CATransaction.commit()
	}
	
	/// Adds a child view controller to the current view controller following the correct sequence of calls from `willMove` and `didMove`.
	///
	/// The child's view is added as a subview without constraints or a frame. Set its layout yourself, for example with
	/// `UIView.setConstraintsFitting(child:edges:)`.
	///
	/// - Parameter child: The child view controller to be added.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	func add(child: UIViewController) {
		child.willMove(toParent: self)
		addChild(child)
		view.addSubview(child.view)
		child.didMove(toParent: self)
	}
	
	/// Removes the current view controller from its parent view controller following the correct sequence of calls from `willMove`.
	/// The `didMove` is also called, but it's done automatically by the deeper `removeFromParent`.
	///
	/// It does nothing when the controller has no parent.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	func remove() {
		guard parent != nil else { return }
		willMove(toParent: nil)
		removeFromParent()
		view.removeFromSuperview()
	}
	
	/// Embeds the current view controller into a navigation controller, or returns it if it already is one.
	///
	/// The navigation bar visibility is set on the returned controller. On iOS, swipe back is enabled when
	/// ``UserFlow/Config/isSwipeBackEnabled`` is `true`.
	///
	/// - Parameter hiddenBar: A Boolean value that determines whether the navigation bar is hidden. The default is `false`.
	/// - Returns: A navigation controller containing the current view controller.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	func embededInNavigation(hiddenBar: Bool = false) -> UINavigationController {
		let nav = self as? UINavigationController ?? UINavigationController(rootViewController: self)
		nav.isNavigationBarHidden = hiddenBar
#if os(iOS)
		if UserFlow.Config.isSwipeBackEnabled {
			nav.enableSwipeBack()
		}
#endif
		return nav
	}
	
	/// Instantiates the view controller from a storyboard with the specified name.
	///
	/// The storyboard is loaded from the bundle that contains the class. The scene is looked up by the storyboard ID, which is the
	/// type name from `NSObject.name`.
	///
	/// - Parameter storyboardName: The name of the storyboard.
	/// - Returns: The instantiated view controller, or `nil` when the instantiated controller isn't of this type.
	/// - Complexity: O(1) for the lookup. Loading the storyboard file costs more and depends on its size.
	/// - Important: If the storyboard has no scene with this type name as its ID, UIKit raises an exception.
	/// - SeeAlso: `NSObject.name`.
	class func instantiate(storyboardName: String) -> Self? {
		let bundle: Bundle = Bundle(for: self)
		let storybaord = UIStoryboard(name: storyboardName, bundle: bundle)
		return storybaord.instantiateViewController(withIdentifier: name) as? Self
	}
	
#if os(iOS)
	private struct ObjcKeys {
		static var keyboard: UInt8 = 1
		static var originalInset: UInt8 = 2
	}
	
	private var keyboardInsetY: CGFloat {
		get { (objc_getAssociatedObject(self, &ObjcKeys.keyboard) as? CGFloat) ?? 0 }
		set { objc_setAssociatedObject(self, &ObjcKeys.keyboard, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC) }
	}
	
	private var originalBottom: CGFloat {
		get { objc_getAssociatedObject(self, &ObjcKeys.originalInset) as? CGFloat ?? 0 }
		set { objc_setAssociatedObject(self, &ObjcKeys.originalInset, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC) }
	}
	
	/// Registers the current view controller for keyboard show and hide notifications, so its additional bottom safe area inset grows to cover the keyboard.
	///
	/// Calling it again removes the earlier observers first, so the observers are registered once.
	///
	/// - Parameter insetY: The part of the keyboard height that the view already covers, such as a tab bar. It is subtracted from
	/// the keyboard height. The default is `0`.
	/// - Complexity: O(1).
	/// - Important: iOS only. The code is compiled out on other platforms.
	/// - Important: Call it on the main thread.
	func registerForKeyboardNotifications(insetY: CGFloat = 0) {
		keyboardInsetY = insetY
		originalBottom = additionalSafeAreaInsets.bottom
		
		let center = NotificationCenter.default
		let keyboardShow = UIResponder.keyboardWillShowNotification
		let keyboardHide = UIResponder.keyboardWillHideNotification
		center.removeObserver(self, name: keyboardShow, object: nil)
		center.removeObserver(self, name: keyboardHide, object: nil)
		center.addObserver(self, selector: #selector(keyboard(notification:)), name: keyboardShow, object: nil)
		center.addObserver(self, selector: #selector(keyboard(notification:)), name: keyboardHide, object: nil)
	}
	
	/// Handles the keyboard notifications and adjusts the additional safe area insets of the view controller's view.
	///
	/// On show, the bottom inset becomes the larger of its current value and the keyboard height minus the `insetY` value.
	/// On hide, the bottom inset returns to the value it had when the observers were registered. The change is animated with the
	/// duration and curve from the notification.
	///
	/// - Parameter notification: The keyboard notification.
	/// - Complexity: O(1) to update the insets. The `layoutIfNeeded()` call costs as much as the layout of the view's subtree.
	/// - Important: Called by the notification center. Don't call it directly.
	/// - Important: iOS only. The code is compiled out on other platforms.
	@objc func keyboard(notification: Notification) {
		guard
			let userInfo = notification.userInfo,
			let frame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
			let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval,
			let curve = userInfo[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int
		else { return }
		
		let isShowing = notification.name == UIResponder.keyboardWillShowNotification
		
		UIView.animate(withDuration: duration, delay: 0, options: UIView.AnimationOptions(rawValue: UInt(curve << 16)), animations: {
			if isShowing {
				let existingInsets = self.additionalSafeAreaInsets
				let newBottomInset = max(existingInsets.bottom, frame.height - self.keyboardInsetY)
				self.additionalSafeAreaInsets = UIEdgeInsets(top: existingInsets.top, left: existingInsets.left, bottom: newBottomInset, right: existingInsets.right)
			} else {
				let bottom = self.originalBottom
				let insets = self.additionalSafeAreaInsets
				self.additionalSafeAreaInsets = UIEdgeInsets(top: insets.top, left: insets.left, bottom: bottom, right: insets.right)
			}
			self.view.layoutIfNeeded()
		}, completion: nil)
	}
#endif
}

// MARK: - Extension - UIGestureRecognizer

/// Helpers that attach closures to gesture recognizers and keep only one recognizer of a kind on a view.
public extension UIGestureRecognizer {
	
	/// A closure that receives the gesture recognizer when it fires.
	typealias GestureCallback = (UIGestureRecognizer) -> Void
	
	private struct ObjcKeys {
		static var recognizer: UInt8 = 1
	}
	
	private var gestureAction: GestureCallback? {
		get { objc_getAssociatedObject(self, &ObjcKeys.recognizer) as? GestureCallback }
		set { objc_setAssociatedObject(self, &ObjcKeys.recognizer, newValue, .OBJC_ASSOCIATION_RETAIN) }
	}
	
	@objc private func handler(_ gesture: UIGestureRecognizer) {
		gestureAction?(gesture)
	}
	
	/// Creates a gesture of this type, runs the closure when it fires, and adds it to the view.
	///
	/// The view's `isUserInteractionEnabled` is set to `true`. The closure is kept by the gesture, so capture the view weakly
	/// inside it to avoid a retain cycle.
	///
	/// ```swift
	/// UITapGestureRecognizer.add(on: badge) { [weak badge] _ in
	///     badge?.isHidden = true
	/// }
	/// ```
	///
	/// - Parameters:
	///   - view: The target view.
	///   - closure: The gesture callback.
	/// - Returns: Returns the newly created gesture for convenience.
	/// - Complexity: O(1).
	/// - Important: Call it on the main thread.
	@discardableResult static func add(on view: UIView, closure: @escaping GestureCallback) -> Self {
		let gesture = Self()
		gesture.gestureAction = closure
		gesture.addTarget(gesture, action: #selector(handler))
		view.addGestureRecognizer(gesture)
		view.isUserInteractionEnabled = true
		return gesture
	}
	
	/// Sets this instance as the only gesture of its kind, removing any existing gesture of the same kind from the view.
	///
	/// Other kinds of gestures stay on the view. Subclasses count as the same kind, so setting a `UIPanGestureRecognizer` also
	/// removes a `UIHorizontalPanGestureRecognizer`.
	///
	/// - Parameters:
	///   - view: The target view.
	///   - closure: The gesture callback.
	/// - Returns: Returns the newly created gesture for convenience.
	/// - Complexity: O(g), where g is the number of gesture recognizers on the view.
	/// - Important: Call it on the main thread.
	@discardableResult static func set(on view: UIView, closure: @escaping GestureCallback) -> Self {
		view.removeAllGesture(of: Self.self)
		return add(on: view, closure: closure)
	}
}

// MARK: - Type - UIHorizontalPanGestureRecognizer

/// A pan gesture that only begins when the movement is more horizontal than vertical.
///
/// A plain `UIPanGestureRecognizer` begins on any drag, so a table or scroll view next to it can fight for the same touch. This
/// recognizer sets itself as its own delegate and refuses to begin when the vertical movement is larger than the horizontal
/// movement. Use it for swipe actions on rows or cells, where a vertical scroll should go to the scroll view.
///
/// ```text
///   touch ──► UIHorizontalPanGestureRecognizer
///                 │
///                 ├── |dx| > |dy| ──► begins ──► action(s)
///                 └── otherwise   ──► fails  ──► the scroll view takes the touch
/// ```
///
/// ## Usage
///
/// ```swift
/// import UIKit
/// import Fusion
///
/// func enableRowSwipe(on row: UIView, onSwipe: @escaping (CGFloat) -> Void) {
///     UIHorizontalPanGestureRecognizer.add(on: row) { gesture in
///         guard let pan = gesture as? UIPanGestureRecognizer else { return }
///         onSwipe(pan.translation(in: row).x)
///     }
/// }
/// ```
///
/// ## Behind the scenes
///
/// 1. The internal initializer sets the gesture as its own delegate and allows direct and pencil touches (touch types `0` and `2`). The `init(target:action:)` initializer does not set the delegate.
/// 2. When UIKit asks whether the gesture may begin, the method reads the absolute `x` and `y` values of the pan translation in the gesture's view.
/// 3. It begins only if the horizontal value is larger. The check is a single comparison, with no allocation.
///
/// ## Thread safety
///
/// UIKit calls the gesture and its delegate on the main thread. Create, attach, and read the gesture on the main thread only.
///
/// - Complexity: O(1) per begin check.
/// - Important: If the gesture passed to ``gestureRecognizerShouldBegin(_:)`` is not a pan recognizer, the method returns `true`.
/// - SeeAlso: `UIGestureRecognizer.add(on:closure:)`, `UIGestureRecognizer.set(on:closure:)`.
public class UIHorizontalPanGestureRecognizer : UIPanGestureRecognizer, UIGestureRecognizerDelegate {
	
	convenience init() {
		self.init(target: nil, action: nil)
		delegate = self
		allowedTouchTypes = [0, 2]
	}
	
	/// Decides whether the gesture may begin, based on the direction of the pan.
	///
	/// It returns `true` when the absolute horizontal translation is greater than the absolute vertical translation. The check
	/// reads the translation in the gesture's `view` coordinates.
	///
	/// - Parameter gestureRecognizer: The gesture that asks to begin. Usually this recognizer itself.
	/// - Returns: `true` if the gesture may begin, otherwise `false`.
	/// - Complexity: O(1).
	/// - Important: Called by UIKit on the main thread. Don't call it directly.
	public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
		guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
		let translationX = abs(pan.translation(in: pan.view).x)
		let translationY = abs(pan.translation(in: pan.view).y)
		return translationX > translationY
	}
}
#endif
