//  
//  Created by Diney Bomfim on 5/1/23.
//

import Foundation

// MARK: - Definitions -

/// A closure that takes no arguments and returns nothing. Use it for completion handlers that only signal that work finished.
public typealias Callback = () -> Void

/// A closure that receives a `Bool` answer, such as `true` when the user confirms an action and `false` when they decline.
public typealias ConfirmationCallback = (Bool) -> Void

/// A namespace for the shared constants used across Fusion: data type tags, byte sizes, limits, timing, and build mode.
///
/// `Constant` has no instances. Every member is a static value, so refer to them through the type, for example `Constant.maxFps`.
/// Most values are fixed. The only mutable member is ``duration``.
///
/// ## Usage
///
/// ```swift
/// let frameInterval = 1 / Constant.maxFps
/// let vertexBytes = Constant.sizeVec3
/// let isDevelopmentBuild = Constant.isDebug
/// ```
///
/// ## Behind the scenes
///
/// 1. Each group of constants lives in its own `public extension Constant` block, so the groups are easy to scan.
/// 2. Size constants are computed from `MemoryLayout` for scalar types and from multiples of those sizes for vectors and matrices.
/// 3. Timing constants derive from ``maxFps``: ``cycle`` is `1 / maxFps`, and the `cycleUsec` and `cycleNsec` values are its truncated integer forms.
///
/// ## Thread safety
///
/// All members except ``duration`` are immutable `let` values and can be read from any thread. ``duration`` is a plain `static var`
/// without any synchronization, so set it once during setup and not while animations read it.
///
/// ## Performance
///
/// Each member is a stored static value, so reading it costs a single load. No benchmark in the baseline covers these constants.
///
/// - Important: ``duration`` is mutable global state. Change it before any animation starts.
public struct Constant { }

// MARK: - Extension - Constant DataType

/// Type tags for shader-style data types, from `float` (`0x01`) through `samplerCube` (`0x11`).
///
/// Fusion's own code does not reference these tags. They are provided for code that describes data layouts
/// and needs a stable numeric identifier for each type.
public extension Constant {
	
	/// The type tag for "no type" (`0x00`).
	static let null: UInt32 = 0x00
	
	/// The type tag for a single `float` value (`0x01`).
	static let float: UInt32 = 0x01
	
	/// The type tag for a single `int` value (`0x02`).
	static let int: UInt32 = 0x02
	
	/// The type tag for a single `bool` value (`0x03`).
	static let bool: UInt32 = 0x03
	
	/// The type tag for a two-component float vector (`0x04`).
	static let vec2: UInt32 = 0x04
	
	/// The type tag for a three-component float vector (`0x05`).
	static let vec3: UInt32 = 0x05
	
	/// The type tag for a four-component float vector (`0x06`).
	static let vec4: UInt32 = 0x06
	
	/// The type tag for a two-component integer vector (`0x07`).
	static let ivec2: UInt32 = 0x07
	
	/// The type tag for a three-component integer vector (`0x08`).
	static let ivec3: UInt32 = 0x08
	
	/// The type tag for a four-component integer vector (`0x09`).
	static let ivec4: UInt32 = 0x09
	
	/// The type tag for a two-component boolean vector (`0x0A`).
	static let bvec2: UInt32 = 0x0A
	
	/// The type tag for a three-component boolean vector (`0x0B`).
	static let bvec3: UInt32 = 0x0B
	
	/// The type tag for a four-component boolean vector (`0x0C`).
	static let bvec4: UInt32 = 0x0C
	
	/// The type tag for a 2×2 float matrix (`0x0D`).
	static let mat2: UInt32 = 0x0D
	
	/// The type tag for a 3×3 float matrix (`0x0E`).
	static let mat3: UInt32 = 0x0E
	
	/// The type tag for a 4×4 float matrix (`0x0F`).
	static let mat4: UInt32 = 0x0F
	
	/// The type tag for a 2D texture sampler (`0x10`).
	static let sampler2D: UInt32 = 0x10
	
	/// The type tag for a cube texture sampler (`0x11`).
	static let samplerCube: UInt32 = 0x11
	
	/// The blank character, a single space.
	static let blankChar: Character = " "
}

// MARK: - Extension - Constant Size

/// Byte sizes of common scalar, vector, and matrix types, as reported by `MemoryLayout` on the current platform.
///
/// Vector and matrix sizes are computed from their component sizes without alignment padding.
public extension Constant {
	
	/// The size in bytes of a pointer on the current platform (8 on 64-bit systems).
	static let sizePointer: Int = MemoryLayout<UnsafeRawPointer>.size
	
	/// The size in bytes of a `Float` (4).
	static let sizeFloat: Int = MemoryLayout<Float>.size
	
	/// The size in bytes of a 32-bit signed integer (4).
	static let sizeInt: Int = MemoryLayout<Int32>.size
	
	/// The size in bytes of a 32-bit unsigned integer (4).
	static let sizeUInt: Int = MemoryLayout<UInt32>.size
	
	/// The size in bytes of a 16-bit signed integer (2).
	static let sizeShort: Int = MemoryLayout<Int16>.size
	
	/// The size in bytes of a 16-bit unsigned integer (2).
	static let sizeUShort: Int = MemoryLayout<UInt16>.size
	
	/// The size in bytes of an 8-bit signed integer (1).
	static let sizeChar: Int = MemoryLayout<Int8>.size
	
	/// The size in bytes of an 8-bit unsigned integer (1).
	static let sizeUChar: Int = MemoryLayout<UInt8>.size
	
	/// The size in bytes of a `Bool` (1).
	static let sizeBool: Int = MemoryLayout<Bool>.size
	
	/// The size in bytes of a two-component float vector (8).
	static let sizeVec2: Int = sizeFloat * 2
	
	/// The size in bytes of a three-component float vector (12).
	static let sizeVec3: Int = sizeFloat * 3
	
	/// The size in bytes of a four-component float vector (16).
	static let sizeVec4: Int = sizeFloat * 4
	
	/// The size in bytes of a two-component integer vector (8).
	static let sizeIVec2: Int = sizeInt * 2
	
	/// The size in bytes of a three-component integer vector (12).
	static let sizeIVec3: Int = sizeInt * 3
	
	/// The size in bytes of a four-component integer vector (16).
	static let sizeIVec4: Int = sizeInt * 4
	
	/// The size in bytes of a two-component boolean vector (2).
	static let sizeBVec2: Int = sizeBool * 2
	
	/// The size in bytes of a three-component boolean vector (3).
	static let sizeBVec3: Int = sizeBool * 3
	
	/// The size in bytes of a four-component boolean vector (4).
	static let sizeBVec4: Int = sizeBool * 4
	
	/// The size in bytes of a 2×2 float matrix (16).
	static let sizeMat2: Int = sizeFloat * 4
	
	/// The size in bytes of a 3×3 float matrix (36).
	static let sizeMat3: Int = sizeFloat * 9
	
	/// The size in bytes of a 4×4 float matrix (64).
	static let sizeMat4: Int = sizeFloat * 16
	
	/// The size in bytes of eight three-component float vectors (96), such as the eight corners of a box.
	static let sizeBox: Int = sizeVec3 * 8
}

// MARK: - Extension - Constant Limits

/// Maximum values of the unsigned integer types, and a sentinel for "not found".
public extension Constant {
	
	/// The largest value of an 8-bit unsigned integer (255), stored as `UInt`.
	static let max8: UInt = UInt(UInt8.max)
	
	/// The largest value of a 16-bit unsigned integer (65535), stored as `UInt`.
	static let max16: UInt = UInt(UInt16.max)
	
	/// The largest value of a 32-bit unsigned integer (4294967295), stored as `UInt`.
	static let max32: UInt = UInt(UInt32.max)
	
	/// The largest value of a 64-bit unsigned integer, stored as `UInt`.
	static let max64: UInt = UInt(UInt64.max)
	
	/// A sentinel that means "no index was found". It has the same value as ``max32``.
	static let notFound: UInt = max32
}

// MARK: - Extension - Constant Timing

/// Animation duration and frame timing values.
public extension Constant {
	
	/// The default animation duration in seconds (`0.33`).
	///
	/// - Important: This is a mutable `static var` with no synchronization. Set it during setup, before animations start.
	static var duration: TimeInterval = 0.33
	
	/// The target frame rate of timers and animation loops, in frames per second (`60`).
	///
	/// ``TimerControl`` uses this value as its tick rate.
	static let maxFps: FPoint = 60.0
	
	/// The length of one frame at ``maxFps``, in seconds (about `0.0167`).
	static let cycle: FPoint = 1.0 / maxFps
	
	/// The length of one frame at ``maxFps``, in microseconds, truncated to an integer (`16666`).
	static let cycleUsec: UInt64 = UInt64(cycle * 1000000.0)
	
	/// The length of one frame at ``maxFps``, in nanoseconds, truncated to an integer (`16666666`).
	static let cycleNsec: UInt64 = UInt64(cycle * 1000000000.0)
}

// MARK: - Extension - Constant Mode

/// Build configuration flags.
public extension Constant {
#if DEBUG
	
	/// `true` when the code is compiled with the `DEBUG` flag, which is the case for debug builds.
	///
	/// Use it to switch behavior between debug and release builds, for example the default of ``Logger/global``.
	static let isDebug: Bool = true
#else
	
	/// `false` in release builds. It is `true` when the code is compiled with the `DEBUG` flag.
	///
	/// Use it to switch behavior between debug and release builds, for example the default of ``Logger/global``.
	static let isDebug: Bool = false
#endif
}
