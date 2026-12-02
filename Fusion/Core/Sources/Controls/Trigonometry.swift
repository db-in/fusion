//
//  Created by Diney Bomfim on 8/24/23.
//

import Foundation

// MARK: - Type - RectEdges

/// Stores a value for each side of a rectangle, such as padding, margins, or insets.
///
/// Use `RectEdges` when the four sides need different values, such as the padding of a card. It is a plain value type, so you can pass it around freely. Use ``rtlSafe`` when the layout should mirror for right-to-left languages.
///
/// ```text
///         ┌──────────── top ────────────┐
///         │                             │
///   left  │                             │  right
///         │                             │
///         └─────────── bottom ──────────┘
/// ```
///
/// ## Usage
///
/// ```swift
/// let cardPadding = RectEdges(top: 12, left: 16, bottom: 12, right: 16)
/// let mirroredPadding = cardPadding.rtlSafe
/// let doubledPadding = cardPadding * 2
/// let uniformInset = RectEdges(all: 8)
/// ```
///
/// ## Behind the scenes
///
/// 1. The value stores four `CGFloat` properties, `top`, `left`, `bottom`, and `right`, with no arrays or heap allocations.
/// 2. ``rtlSafe`` returns a new value with `left` and `right` swapped when `Locale.preferredLocale` is right to left.
/// 3. ``zero`` and `init(all:)` set every side to one value, and `init(horizontal:vertical:)` shares a value between opposite sides.
///
/// ## Thread safety
///
/// `RectEdges` is an immutable-in-practice value type with no shared state, so it is safe to create and read from any thread. ``rtlSafe`` reads `Locale.preferredLocale`, which is also safe to read from any thread.
///
/// ## Performance
///
/// No baseline benchmark covers `RectEdges`. Copies and arithmetic cost O(1). `Locale.preferredLocale` measures 828 ns per read on macOS in the 2.1.1 baseline, so read ``rtlSafe`` once per layout pass rather than once per frame.
///
/// - Complexity: O(1) for every member.
/// - SeeAlso: ``RectCorners``, ``Line``
public struct RectEdges {
	
// MARK: - Properties
	
	/// The value for the top edge.
	public var top: CGFloat
	
	/// The value for the left edge.
	public var left: CGFloat
	
	/// The value for the bottom edge.
	public var bottom: CGFloat
	
	/// The value for the right edge.
	public var right: CGFloat
	
	/// The edges mirrored for right-to-left layouts.
	///
	/// When `Locale.preferredLocale` is right to left, the returned value has `left` and `right` swapped. Otherwise it is the same value.
	/// - Complexity: O(1).
	public var rtlSafe: Self { Locale.preferredLocale.isRTL ? .init(top: top, left: right, bottom: bottom, right: left) : self }
	
	/// Creates a `RectEdges` with all edges set to zero.
	///
	/// - Complexity: O(1).
	public static var zero: Self { .init(all: 0) }
	
// MARK: - Constructors
	
	/// Initializes a `RectEdges` instance with individual edge values.
	/// - Parameters:
	///   - top: The value for the top edge.
	///   - left: The value for the left edge.
	///   - bottom: The value for the bottom edge.
	///   - right: The value for the right edge.
	public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
		self.top = top
		self.left = left
		self.bottom = bottom
		self.right = right
	}
	
	/// Initializes a `RectEdges` instance with the same value for horizontal edges (left/right) and vertical edges (top/bottom).
	/// - Parameters:
	///   - horizontal: The horizontal edges' value.
	///   - vertical: The vertical edges' value.
	public init(horizontal: CGFloat = 0, vertical: CGFloat = 0) {
		self.init(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
	}
	
	/// Initializes a `RectEdges` instance with the same value for all edges.
	/// - Parameter all: The value for all edges.
	public init(all: CGFloat) {
		self.init(top: all, left: all, bottom: all, right: all)
	}
	
// MARK: - Exposed Methods
	
	/// Multiplies the edge values of a `RectEdges` instance by a scalar.
	/// - Parameters:
	///   - lhs: The `RectEdges` instance.
	///   - rhs: The scalar value.
	/// - Returns: A new `RectEdges` instance with scaled edge values.
	public static func * (lhs: Self, rhs: CGFloat) -> Self {
		.init(top: lhs.top * rhs, left: lhs.left * rhs, bottom: lhs.bottom * rhs, right: lhs.right * rhs)
	}
}

// MARK: - Type - RectCorners

/// Stores a radius for each corner of a rectangle.
///
/// Use `RectCorners` when the corners differ, such as a tab with rounded top corners only. It is a plain value type, so you can pass it around freely. Use ``rtlSafe`` when the layout should mirror for right-to-left languages.
///
/// ```text
///   topLeft ─────────────────────── topRight
///      │                                │
///      │                                │
///   bottomLeft ────────────────── bottomRight
/// ```
///
/// ## Usage
///
/// ```swift
/// let tabCorners = RectCorners(topLeft: 12, topRight: 12)
/// let mirroredCorners = tabCorners.rtlSafe
/// let pillCorners = RectCorners(all: 20)
/// ```
///
/// ## Behind the scenes
///
/// 1. The value stores four `CGFloat` properties, `topLeft`, `topRight`, `bottomLeft`, and `bottomRight`, with no arrays or heap allocations.
/// 2. ``rtlSafe`` returns a new value with the left and right corners swapped when `Locale.preferredLocale` is right to left.
/// 3. ``zero`` and `init(all:)` set every corner to one value.
///
/// ## Thread safety
///
/// `RectCorners` is a value type with no shared state, so it is safe to create and read from any thread. ``rtlSafe`` reads `Locale.preferredLocale`, which is also safe to read from any thread.
///
/// ## Performance
///
/// No baseline benchmark covers `RectCorners`. Copies and arithmetic cost O(1). `Locale.preferredLocale` measures 828 ns per read on macOS in the 2.1.1 baseline, so read ``rtlSafe`` once per layout pass rather than once per frame.
///
/// - Complexity: O(1) for every member.
/// - SeeAlso: ``RectEdges``, ``Line``
public struct RectCorners {
	
// MARK: - Properties
	
	/// The value for the top-left corner.
	public var topLeft: CGFloat
	
	/// The value for the top-right corner.
	public var topRight: CGFloat
	
	/// The value for the bottom-left corner.
	public var bottomLeft: CGFloat
	
	/// The value for the bottom-right corner.
	public var bottomRight: CGFloat
	
	/// The corners mirrored for right-to-left layouts.
	///
	/// When `Locale.preferredLocale` is right to left, the returned value has the left and right corners swapped. Otherwise it is the same value.
	/// - Complexity: O(1).
	public var rtlSafe: Self { Locale.preferredLocale.isRTL ? .init(topLeft: topRight, topRight: topLeft, bottomLeft: bottomRight, bottomRight: bottomLeft) : self }
	
	/// Creates a `RectCorners` with all corners set to zero.
	///
	/// - Complexity: O(1).
	public static var zero: Self { .init(all: 0) }
	
// MARK: - Constructors
	
	/// Initializes a `RectCorners` instance with individual corner radii values.
	/// - Parameters:
	///   - topLeft: The value for the top-left corner.
	///   - topRight: The value for the top-right corner.
	///   - bottomLeft: The value for the bottom-left corner.
	///   - bottomRight: The value for the bottom-right corner.
	public init(topLeft: CGFloat = 0, topRight: CGFloat = 0, bottomLeft: CGFloat = 0, bottomRight: CGFloat = 0) {
		self.topLeft = topLeft
		self.topRight = topRight
		self.bottomLeft = bottomLeft
		self.bottomRight = bottomRight
	}
	
	/// Initializes a `RectCorners` instance with the same value for all corners.
	/// - Parameter all: The value for all corners.
	public init(all: CGFloat) {
		self.init(topLeft: all, topRight: all, bottomLeft: all, bottomRight: all)
	}
}

// MARK: - Type - Line

/// A straight line segment between two points, with helpers for its center and for where two lines cross.
///
/// Use `Line` for geometry that needs to find where two lines meet, such as connectors, guides, or hit tests. Choose it over computing the determinants yourself, because the formula is easy to get wrong.
///
/// Worked example: the line from (0, 0) to (10, 10) and the line from (0, 10) to (10, 0) intersect at (5, 5). The center of the first line is (5, 5) too.
///
/// ## Usage
///
/// ```swift
/// let diagonal = Line(start: CGPoint(x: 0, y: 0), end: CGPoint(x: 10, y: 10))
/// let antiDiagonal = Line(start: CGPoint(x: 0, y: 10), end: CGPoint(x: 10, y: 0))
///
/// let crossing = diagonal.intersection(of: antiDiagonal)
/// let middle = diagonal.center
/// ```
///
/// ## Behind the scenes
///
/// 1. Each direction is `d = start - end`, and each cross product is `c = start * end`, using the 2D cross product from `CGPoint`.
/// 2. The intersection solves the two line equations with Cramer's rule. The determinant is `d1.x * d2.y - d1.y * d2.x`.
/// 3. Each coordinate of the intersection is `(c1 * d2.x - d1.x * c2) / determinant` for x, with the matching terms for y.
/// 4. ``center`` is the midpoint of the two endpoints.
///
/// ## Thread safety
///
/// `Line` is an immutable value type with `let` endpoints, so it is safe to create and read from any thread.
///
/// ## Performance
///
/// No baseline benchmark covers `Line`. Every member does a fixed amount of arithmetic, so the cost is O(1) per call.
///
/// - Complexity: O(1) for every member.
/// - Important: ``intersection(of:)`` treats both lines as infinite. The returned point can lie outside either segment, so check the bounds yourself when you need the segments to cross.
/// - SeeAlso: ``RectEdges``, ``RectCorners``
public struct Line {
		
// MARK: - Properties
	
	/// The starting point of the line.
	public let start: CGPoint
	
	/// The ending point of the line.
	public let end: CGPoint
	
	/// Calculates the center point of the line segment, which is the midpoint of ``start`` and ``end``.
	///
	/// - Complexity: O(1).
	public var center: CGPoint { .init(x: (start.x + end.x) * 0.5, y: (start.y + end.y) * 0.5) }
	
	/// Creates a `Line` with both endpoints at the origin.
	///
	/// - Complexity: O(1).
	public static var zero: Self { .init(start: .init(x: 0, y: 0), end: .init(x: 0, y: 0)) }
	
// MARK: - Constructors
	
	/// Initializes a `Line` instance with given start and end points.
	/// - Parameters:
	///   - start: The starting point of the line.
	///   - end: The ending point of the line.
	public init(start: CGPoint, end: CGPoint) {
		self.start = start
		self.end = end
	}
	
// MARK: - Exposed Methods
	
	/// Calculates the intersection point of this line and another, treating both as infinite lines.
	///
	/// Parallel and collinear lines have no single intersection point, so the result is `nil` for them. The point may lie outside either segment.
	///
	/// - Parameter line: The other line.
	/// - Returns: The intersection point, if it exists.
	/// - Complexity: O(1).
	public func intersection(of line: Line) -> CGPoint? {
		let cross1 = start * end
		let cross2 = line.start * line.end
		let subtract1 = start - end
		let subtract2 = line.start - line.end
		let determinant = subtract1.x * subtract2.y - subtract1.y * subtract2.x
		guard determinant != 0 else { return nil }
		let x = (cross1 * subtract2.x - subtract1.x * cross2) / determinant
		let y = (cross1 * subtract2.y - subtract1.y * cross2) / determinant
		return .init(x: x, y: y)
	}
}
