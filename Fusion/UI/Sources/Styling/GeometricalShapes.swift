//
//  Created by Diney Bomfim on 8/24/23.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Extension - UIBezierPath

/// Builds smooth rounded shapes and positions bezier paths within rectangles.
public extension UIBezierPath {
	
// MARK: - Constructors
	
	/// Creates a closed path with smooth, rounded corners, where each edge can be pushed outward by an offset.
	///
	/// The path has eight quadratic curves. Each corner curve starts and ends on the sides of the rect, and the control points sit at the intersections of the neighboring edges.
	/// The edge offsets move the midpoint of each side outward, which bulges the shape.
	///
	/// ```text
	///                 2
	///        1        +        3
	///         +---------------+
	///    12  /                 \  4
	///       +                   +
	///  11  +  |                 |  +  5
	///       +                   +
	///    10  \                 /  6
	///         +---------------+
	///        9        +        7
	///                 8
	/// ```
	///
	/// ```swift
	/// let bubble = UIBezierPath(smooth: rect,
	///                           corners: RectCorners(all: 12),
	///                           edges: .zero)
	/// ```
	///
	/// - Parameters:
	///   - rect: The rectangle to create the path around.
	///   - corners: The corner radii for each corner.
	///   - edges: The edge offsets for each edge.
	///   - aspectToFit: A Boolean value indicating whether the path is fitted to its own bounds afterward. The default is `true`.
	/// - Complexity: O(1), since the path always has eight curves.
	/// - Important: The `aspectToFit` step fits the path into `bounds`, which is the path's own bounding box, not the `rect` you pass in. The scale is effectively `1`, so the path keeps the coordinates computed from `rect`. Pass `false` to skip the step, which makes no visible difference.
	/// - SeeAlso: `UIBezierPath.fit(into:)`, `UIBezierPath.scale(toFit:)`, `UIBezierPath.center(into:)`.
	convenience init(smooth rect: CGRect, corners: RectCorners, edges: RectEdges, aspectToFit: Bool = true) {
		self.init()
		
		let point1 = CGPoint(x: rect.minX + corners.topLeft, y: rect.minY)
		let point2 = CGPoint(x: rect.midX, y: rect.minY - edges.top)
		let point3 = CGPoint(x: rect.maxX - corners.topRight, y: rect.minY)
		let point4 = CGPoint(x: rect.maxX, y: corners.topRight)
		let point5 = CGPoint(x: rect.maxX + edges.right, y: rect.midY)
		let point6 = CGPoint(x: rect.maxX, y: rect.maxY - corners.bottomRight)
		let point7 = CGPoint(x: rect.maxX - corners.bottomRight, y: rect.maxY)
		let point8 = CGPoint(x: rect.midX, y: rect.maxY + edges.bottom)
		let point9 = CGPoint(x: rect.minX + corners.bottomLeft, y: rect.maxY)
		let point10 = CGPoint(x: rect.minX, y: rect.maxY - corners.bottomLeft)
		let point11 = CGPoint(x: rect.minX - edges.left, y: rect.midY)
		let point12 = CGPoint(x: rect.minX, y: rect.minY + corners.topLeft)
		let lineA1 = Line(start: point1, end: point2)
		let lineA2 = Line(start: point2, end: point3)
		let lineB1 = Line(start: point4, end: point5)
		let lineB2 = Line(start: point5, end: point6)
		let lineC1 = Line(start: point7, end: point8)
		let lineC2 = Line(start: point8, end: point9)
		let lineD1 = Line(start: point10, end: point11)
		let lineD2 = Line(start: point11, end: point12)

		move(to: point1)
		addQuadCurve(to: point3, controlPoint: point2)
		addQuadCurve(to: point4, controlPoint: lineA2.intersection(of: lineB1) ?? Line(start: point3, end: point4).center)
		addQuadCurve(to: point6, controlPoint: point5)
		addQuadCurve(to: point7, controlPoint: lineB2.intersection(of: lineC1) ?? Line(start: point6, end: point7).center)
		addQuadCurve(to: point9, controlPoint: point8)
		addQuadCurve(to: point10, controlPoint: lineC2.intersection(of: lineD1) ?? Line(start: point9, end: point10).center)
		addQuadCurve(to: point12, controlPoint: point11)
		addQuadCurve(to: point1, controlPoint: lineD2.intersection(of: lineA1) ?? Line(start: point12, end: point1).center)
		close()
		
		guard aspectToFit else { return }
		fit(into: bounds)
	}
	
// MARK: - Exposed Methods
	
	/// Scales the path to fit inside a rectangle, then centers it there.
	///
	/// The path keeps its aspect ratio only if the scale is applied to both axes. This method scales each axis separately, so the aspect ratio can change.
	/// Use `UIBezierPath.scale(toFit:)` and `UIBezierPath.center(into:)` separately when you need to control each step.
	///
	/// ```swift
	/// path.fit(into: CGRect(x: 0, y: 0, width: 100, height: 40))
	/// ```
	///
	/// - Parameter rect: The rectangle to fit the path into.
	/// - Returns: The same path, for chaining.
	/// - Complexity: O(p), where p is the number of path elements, because the bounding box is computed.
	@discardableResult func fit(into rect: CGRect) -> Self {
		scale(toFit: rect).center(into: rect)
	}
	
	/// Scales the path so its bounding box matches the size of a rectangle.
	///
	/// The scale is applied to the x and y axes separately. A path with a zero width or height is returned unchanged, because it has no size to scale.
	///
	/// ```swift
	/// path.scale(toFit: CGRect(x: 0, y: 0, width: 200, height: 200))
	/// ```
	///
	/// - Parameter rect: The rectangle whose size the path is scaled to.
	/// - Returns: The same path, for chaining.
	/// - Complexity: O(p), where p is the number of path elements, because the bounding box is computed.
	@discardableResult func scale(toFit rect: CGRect) -> Self {
		let box = cgPath.boundingBox
		guard box.width != 0 && box.height != 0 else { return self }
		apply(.init(scaleX: rect.width / box.width, y: rect.height / box.height))
		return self
	}
	
	/// Moves the path so its bounding box is centered in a rectangle, without changing its size.
	///
	/// ```swift
	/// path.center(into: CGRect(x: 0, y: 0, width: 320, height: 200))
	/// ```
	///
	/// - Parameter rect: The rectangle to center the path in.
	/// - Returns: The same path, for chaining.
	/// - Complexity: O(p), where p is the number of path elements, because the bounding box is computed.
	@discardableResult func center(into rect: CGRect) -> Self {
		let box = cgPath.boundingBox
		let translationX = rect.midX - box.midX
		let translationY = rect.midY - box.midY
		apply(.init(translationX: translationX, y: translationY))
		return self
	}
}
#endif
