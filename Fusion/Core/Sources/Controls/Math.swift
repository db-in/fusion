//
//  Created by Diney Bomfim on 5/2/23.
//

import Foundation

// MARK: - Definitions -

/// The floating point type that Fusion uses for angles, coordinates, and other fractional values.
///
/// `FPoint` is an alias for `Double`, so every value keeps 64-bit precision. Fusion's constants and math helpers are declared with it, so the type can be changed in one place.
///
/// - SeeAlso: ``Constant``
public typealias FPoint = Double

/// Shared numeric constants, such as the color unit and approximations of pi.
public extension Constant {
	
	/// The size of one step of an 8-bit color channel on the 0.0–1.0 scale, which is `1 / 255`.
	///
	/// Multiply a channel value from 0 through 255 by this constant to get a value from 0.0 through 1.0.
	static let colorUnit: FPoint = 1.0 / 255.0
	
	/// An approximation of pi, `3.141592`.
	///
	/// The value is truncated to six decimal places, so it differs from the exact value of pi after the sixth decimal.
	static let pi: FPoint = 3.141592
	
	/// An approximation of 2 × pi, `6.283184`.
	///
	/// It is twice the stored value of ``pi``, so it differs from the exact value after the sixth decimal.
	static let piDouble: FPoint = 6.283184
	
	/// An approximation of pi / 2, `1.570796`.
	///
	/// The value is truncated to six decimal places, so it differs from the exact value after the sixth decimal.
	static let piHalf: FPoint = 1.570796
	
	/// Pre-calculated value of PI / 180. It's used to convert degrees to radians.
	///
	/// The value is `0.017453`, truncated, so conversions are approximate. Use `FPoint.radians` instead of multiplying by this constant directly.
	static let piOver180: FPoint = 0.017453
	
	/// Pre-calculated value of 180 / PI. It's used to convert radians to degrees.
	///
	/// Use `FPoint.degrees` instead of multiplying by this constant directly.
	static let piUnder180: FPoint = 57.295780
}

// MARK: - Extension - Float

/// Angle conversions and nearest-point lookup for ``FPoint``.
public extension FPoint {
	
	/// Converts the current number to radians (N * pi / 180), assuming it's in degrees.
	///
	/// For example, `180.0.radians` is `3.14154`, slightly below pi, because ``Constant/piOver180`` is truncated.
	/// - Complexity: O(1).
	var radians: Self { self * Constant.piOver180 }
	
	/// Converts the current number to degrees (N * 180 / pi), assuming it's in radians.
	///
	/// - Complexity: O(1).
	var degrees: Self { self * Constant.piUnder180 }
	
	/// Finds and returns the closest element in an array to the original number.
	///
	/// The distance is the absolute difference between the number and each element. When two elements are equally close, the first one in the array is kept. An empty array returns `0`.
	///
	/// - Parameter numbers: An array of numbers.
	/// - Returns: The closest element to the original number.
	/// - Complexity: O(*n*), where *n* is the number of elements in the array.
	func closest(to numbers: [Self]) -> Self {
		
		var closest = Self(0)
		var min = Self(Int.max)
			
		numbers.forEach { number in
			let distance = abs(distance(to: number))
			if distance < min {
				min = distance
				closest = number
			}
		}
		
		return closest
	}
}

// MARK: - Extension - FloatingPoint

/// Helpers that replace invalid floating-point values with finite ones.
public extension FloatingPoint {
	
	/// Returns 0 if the value is not a number. Other values, including infinities, are returned unchanged.
	///
	/// - Complexity: O(1).
	var zeroIfNaN: Self { isNaN ? 0 : self }
	
	/// Returns the number securely inside the range of finite numbers, so it is safe to use in layout and drawing code.
	///
	/// Finite values are returned unchanged. `NaN` and `-infinity` become `leastNormalMagnitude`, a small positive number, because the lower clamp is positive. `+infinity` becomes `greatestFiniteMagnitude`.
	/// - Complexity: O(1).
	var finite: Self { isFinite ? self : min(max(zeroIfNaN, .leastNormalMagnitude), .greatestFiniteMagnitude) }
}

// MARK: - Extension - ClosedRange

/// Clamping, looping, and percent helpers for closed ranges.
public extension ClosedRange {
	
	/// Clamps a value to the given range. Values above or below will be clamped to its bounds.
	///
	/// The value itself if inside the range, or the lower bound if below the range, or the upper bound if above the range.
	///
	/// For example, `(0...10).clamped(12)` is `10`, and `(0...10).clamped(-3)` is `0`.
	///
	/// - Parameter value: A value to be clamped.
	/// - Returns: The final result.
	/// - Complexity: O(1).
	func clamped(_ value: Bound) -> Bound { Swift.min(upperBound, Swift.max(lowerBound, value)) }
	
	/// Wraps a value once around the range: a value below the lower bound becomes the upper bound, and a value above the upper bound becomes the lower bound.
	///
	/// The value itself if inside the range, or the upper bound if below the range, or the lower bound if above the range. The wrap is a single step, not a repeated modulo, so a value that is more than one range length away is not wrapped again.
	///
	/// For example, `(0...10).looped(-1)` is `10`, and `(0...10).looped(11)` is `0`.
	///
	/// - Parameter value: A value to be wrapped.
	/// - Returns: The final result.
	/// - Complexity: O(1).
	func looped(_ value: Bound) -> Bound { value < lowerBound ? upperBound : (value > upperBound ? lowerBound : value) }
}

/// Maps a fraction onto a range of `CGFloat` values.
public extension ClosedRange where Bound == CGFloat {
	
	/// Converts a value within the range to a percentage based on its position relative to the lower and upper bounds.
	///
	/// The value is clamped to the range first, so the result is between 0 and 1. For a range whose bounds are equal, the result is `0`.
	///
	/// - Parameters:
	///   - value: The value within the range.
	///   - normalizeBelow: A threshold value below which the result is considered as 0 (optional, default is 0.001).
	/// - Returns: The percentage value of the input value within the range.
	/// - Complexity: O(1).
	func percent(_ value: Bound, normalizeBelow: CGFloat = 0.001) -> Bound {
		let percent = (clamped(value) - lowerBound) / (upperBound - lowerBound)
		return percent > normalizeBelow ? percent : 0
	}
	
	/// Converts a percentage value to the corresponding value within the range.
	///
	/// For example, `(100...200).value(from: 0.25)` is `125`. The percentage is not clamped, so values outside 0 through 1 extend past the bounds.
	///
	/// - Parameter percent: The percentage value.
	/// - Returns: The value within the range corresponding to the given percentage.
	/// - Complexity: O(1).
	func value(from percent: CGFloat) -> Bound {
		lowerBound + ((upperBound - lowerBound) * percent)
	}
}

// MARK: - Extension - CGPoint

/// Arithmetic operators for `CGPoint`, including the 2D cross product as `*`.
@available(macOS 11, iOS 13, watchOS 7, tvOS 13, *)
public extension CGPoint {
	
	/// Calculates the 2D cross product of two points, treating each point as a vector from the origin.
	///
	/// The result is `lhs.x * rhs.y - lhs.y * rhs.x`. Its sign gives the turn direction from `lhs` to `rhs`. In UIKit, where y grows downward, a positive value means a clockwise turn.
	///
	/// - Complexity: O(1).
	static func * (lhs: Self, rhs: Self) -> CGFloat { lhs.x * rhs.y - lhs.y * rhs.x }
	
	/// Adds two points component-wise.
	///
	/// - Complexity: O(1).
	static func + (lhs: Self, rhs: Self) -> Self { .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
	
	/// Subtracts two points component-wise.
	///
	/// - Complexity: O(1).
	static func - (lhs: Self, rhs: Self) -> Self { .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
}

// MARK: - Extension - CGSize

/// Size helpers for squared, expanded, and rescaled sizes, plus arithmetic operators.
public extension CGSize {
	
	/// The size where width and height are both set to the minimum of the original width and height.
	var squared: CGSize { .init(squared: min(width, height)) }
	
	/// The size where width and height are both set to the maximum of the original width and height.
	var squaredByMax: CGSize { .init(squared: max(width, height)) }
	
	/// Returns a size whose width is at least its height, for horizontal capsule and pill shapes.
	///
	/// If the width is smaller than the height, the result is a square with the height as its side. Otherwise the size is returned unchanged.
	/// - Complexity: O(1).
	var heightAsMinimum: CGSize { width < height ? CGSize(width: height, height: height) : self }
	
	/// Returns a size whose height is at least its width, for vertical capsule and pill shapes.
	///
	/// If the height is smaller than the width, the result is a square with the width as its side. Otherwise the size is returned unchanged.
	/// - Complexity: O(1).
	var widthAsMinimum: CGSize { height < width ? CGSize(width: width, height: width) : self }
	
	/// The size halved by dividing both width and height by 2.
	/// - Complexity: O(1).
	var half: CGSize { self * 0.5 }
	
	/// The size represented as a `CGPoint` where `x` is the width and `y` is the height.
	/// - Complexity: O(1).
	var point: CGPoint { .init(x: width, y: height) }
	
	/// Initializes a square `CGSize` with equal width and height.
	///
	/// - Parameter squared: The length of the sides of the square.
	init(squared: CGFloat) { self.init(width: squared, height: squared) }
	
	/// Scales the size proportionally based on the specified width or height.
	///
	/// - Parameters:
	///   - width: The target width. If provided without `height`, the height is scaled proportionally.
	///   - height: The target height. If provided without `width`, the width is scaled proportionally.
	/// - Returns: A new `CGSize` with the adjusted dimensions.
	func rescaled(width: CGFloat? = nil, height: CGFloat? = nil) -> CGSize {
		if let w = width { return .init(width: w, height: height ?? self.height * (w / self.width)) }
		if let h = height { return .init(width: self.width * (h / self.height), height: h) }
		return self
	}
	
	/// Returns a new size by expanding the current size.
	///
	/// - Parameters:
	///   - width: The delta width.
	///   - height: The delta height.
	/// - Returns: The new size.
	func expanded(width: CGFloat = 0, height: CGFloat = 0) -> CGSize { self + .init(width: width, height: height) }
	
	/// Expands the current size by a given width and height.
	///
	/// - Parameters:
	///   - width: The delta expansion.
	///   - height: The delta height.
	mutating func expand(width: CGFloat = 0, height: CGFloat = 0) {
		self.width += width
		self.height += height
	}
	
	/// Adds two sizes component-wise.
	///
	/// - Complexity: O(1).
	static func + (lhs: Self, rhs: Self) -> Self { .init(width: lhs.width + rhs.width, height: lhs.height + rhs.height) }
	
	/// Subtracts two sizes component-wise.
	///
	/// - Complexity: O(1).
	static func - (lhs: Self, rhs: Self) -> Self { .init(width: lhs.width - rhs.width, height: lhs.height - rhs.height) }
	
	/// Multiplies both dimensions of a size by a scalar.
	///
	/// - Complexity: O(1).
	static func * (lhs: Self, rhs: CGFloat) -> Self { .init(width: lhs.width * rhs, height: lhs.height * rhs) }
	
	/// Divides both dimensions of a size by a scalar.
	///
	/// - Complexity: O(1).
	static func / (lhs: Self, rhs: CGFloat) -> Self { .init(width: lhs.width / rhs, height: lhs.height / rhs) }
}

// MARK: - Extension - CGRect

/// Helpers that make rectangles finite and build them from a size or from dimensions.
public extension CGRect {
	
	/// The rectangle with its origin and size replaced by their finite values.
	///
	/// Each component uses `FloatingPoint.finite`, so no component is `NaN` or infinite afterwards.
	/// - Complexity: O(1).
	var finite: Self {
		.init(origin: .init(x: origin.x.finite, y: origin.y.finite), size: .init(width: size.width.finite, height: size.height.finite))
	}
	
	/// Creates a rectangle at the origin with the given size.
	///
	/// - Parameter size: The size of the rectangle.
	/// - Complexity: O(1).
	init(size: CGSize) {
		self.init(origin: .init(x: 0, y: 0), size: size)
	}
	
	/// Creates a rectangle at the origin with the given width and height.
	///
	/// - Parameters:
	///   - width: The width of the rectangle.
	///   - height: The height of the rectangle.
	/// - Complexity: O(1).
	init(width: CGFloat, height: CGFloat) {
		self.init(origin: .init(x: 0, y: 0), size: .init(width: width, height: height))
	}
	
	/// Scales the rectangle proportionally based on the specified width or height.
	///
	/// - Parameters:
	///   - width: The target width. If provided without `height`, the height is scaled proportionally.
	///   - height: The target height. If provided without `width`, the width is scaled proportionally.
	/// - Returns: A new `CGRect` with the scaled size while maintaining the original origin.
	func rescaled(width: CGFloat? = nil, height: CGFloat? = nil) -> CGRect {
		.init(origin: origin, size: size.rescaled(width: width, height: height))
	}
}
