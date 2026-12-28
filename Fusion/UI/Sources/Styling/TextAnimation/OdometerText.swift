//
//  Created by Diney Bomfim.
//

#if canImport(UIKit) && canImport(SwiftUI) && !os(watchOS)
import SwiftUI

// MARK: - Type - OdometerMotion

struct OdometerMotion {
	
	let ease: Ease
	let duration: Double
	let stagger: Double
	
	private var bounce: CGFloat? {
		switch ease {
		case .elasticIn, .elasticOut, .elasticInOut: return 0.6
		case .bounceIn, .bounceOut, .bounceInOut: return 0.35
		default: return nil
		}
	}
	
	private var curve: CAMediaTimingFunction {
		let points: (Float, Float, Float, Float)
		switch ease {
		case .linear: return .init(name: .linear)
		case .smoothIn: points = (0.55, 0.085, 0.68, 0.53)
		case .smoothOut: points = (0.25, 0.46, 0.45, 0.94)
		case .smoothInOut: points = (0.455, 0.03, 0.515, 0.955)
		case .strongIn: points = (0.755, 0.05, 0.855, 0.06)
		case .strongOut: points = (0.23, 1, 0.32, 1)
		case .strongInOut: points = (0.86, 0, 0.07, 1)
		case .backIn: points = (0.6, -0.28, 0.735, 0.045)
		case .backOut: points = (0.175, 0.885, 0.32, 1.275)
		case .backInOut: points = (0.68, -0.55, 0.265, 1.55)
		default: return .init(name: .easeOut)
		}
		return .init(controlPoints: points.0, points.1, points.2, points.3)
	}
	
	func animation(_ keyPath: String, from: CGFloat, to: CGFloat = 0, delay: Double, in layer: CALayer) -> CABasicAnimation {
		let animation: CABasicAnimation
		if let bounce {
			let spring = CASpringAnimation(perceptualDuration: duration, bounce: bounce)
			spring.keyPath = keyPath
			spring.duration = spring.settlingDuration
			animation = spring
		} else {
			animation = CABasicAnimation(keyPath: keyPath)
			animation.duration = duration
			animation.timingFunction = curve
		}
		animation.fromValue = from
		animation.toValue = to
		animation.isAdditive = keyPath != "opacity"
		animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
		animation.fillMode = .backwards
		return animation
	}
}

// MARK: - Type - OdometerItem

struct OdometerItem {
	
	enum Key: Hashable {
		case prefix, glyph(Int), symbol(Int), suffix
		
		static func of(_ glyph: OdometerGlyph) -> Key {
			glyph.digit == nil ? .symbol(glyph.id) : .glyph(glyph.id)
		}
	}
	
	let key: Key
	let frame: CGRect
	let image: CGImage?
	let digit: Int?
	
	var contentsRect: CGRect {
		digit.map { CGRect(x: 0, y: CGFloat($0) / 10, width: 1, height: 0.1) } ?? CGRect(x: 0, y: 0, width: 1, height: 1)
	}
}

extension CGSize {
	
	func odometerScale(fitting proposed: CGFloat, minimum: CGFloat = 0) -> CGFloat {
		width > 0 ? min(1, max(minimum, proposed / width)) : 1
	}
}

// MARK: - Type - OdometerGlyphs

struct OdometerGlyphImage {
	let image: CGImage?
	let size: CGSize
	let width: CGFloat
	let baseline: CGFloat
}

struct OdometerGlyphStyle: Hashable {
	let attributes: AttributeContainer
	let scheme: ColorScheme
	let contrast: ColorSchemeContrast
	let dynamicType: DynamicTypeSize
	let weight: LegibilityWeight?
	let font: Font?
	let scale: CGFloat
	let direction: LayoutDirection
	let environment: String
	
	init(_ attributes: AttributeContainer, _ values: EnvironmentValues) {
		self.attributes = attributes
		scheme = values.colorScheme
		contrast = values.colorSchemeContrast
		dynamicType = values.dynamicTypeSize
		weight = values.legibilityWeight
		font = values.font
		scale = values.displayScale
		direction = values.layoutDirection
		environment = attributes.uiKit.foregroundColor == nil && attributes.swiftUI.foregroundColor == nil ? "\(values)" : ""
	}
}

@MainActor
enum OdometerGlyphs {
	
	private struct Key: Hashable {
		let text: AttributedString
		let style: OdometerGlyphStyle
		let phase: CGFloat
		let isStrip: Bool
	}
	
	private final class Baseline: @unchecked Sendable {
		var value: CGFloat = 0
	}
	
	private static var images: [Key: OdometerGlyphImage] = [:]
	
	static func pixel(_ position: CGFloat, _ environment: EnvironmentValues) -> (origin: CGFloat, phase: CGFloat) {
		let origin = (position * environment.displayScale + 0.001).rounded(.down) / environment.displayScale
		return (origin, max(0, ((position - origin) * 100).rounded() / 100))
	}
	
	static func text(_ text: AttributedString, _ environment: EnvironmentValues, phase: CGFloat = 0) -> OdometerGlyphImage {
		let style = OdometerGlyphStyle(text.runs.first?.attributes ?? .init(), environment)
		return cached(.init(text: text, style: style, phase: phase, isStrip: false)) {
			render(Text(text), environment, phase: phase)
		}
	}
	
	static func strip(_ attributes: AttributeContainer, _ environment: EnvironmentValues, phase: CGFloat = 0) -> OdometerGlyphImage {
		let style = OdometerGlyphStyle(attributes, environment)
		return cached(.init(text: .init(), style: style, phase: phase, isStrip: true)) {
			let zero = text(AttributedString("0", attributes: attributes), environment)
			let height = zero.size.height
			let column = VStack(spacing: 0) {
				ForEach(0..<10, id: \.self) { value in
					Text(AttributedString("\(value)", attributes: attributes))
						.frame(width: zero.width, height: height)
				}
			}
			let image = render(column, environment, phase: phase)
			return .init(image: image.image, size: .init(width: image.size.width, height: height), width: zero.width, baseline: zero.baseline)
		}
	}
	
	private static func cached(_ key: Key, _ make: () -> OdometerGlyphImage) -> OdometerGlyphImage {
		if let image = images[key] { return image }
		let image = make()
		if images.count > 512 { images = [:] }
		images[key] = image
		return image
	}
	
	private static func render(_ content: some View, _ environment: EnvironmentValues, phase: CGFloat) -> OdometerGlyphImage {
		let baseline = Baseline()
		let renderer = ImageRenderer(content: HStack(alignment: .firstTextBaseline, spacing: 0) {
			content.alignmentGuide(.firstTextBaseline) { dimensions in
				baseline.value = dimensions[.firstTextBaseline]
				return baseline.value
			}
			Color.clear.frame(width: 0, height: 0)
		}.padding(.leading, phase).environment(\.self, environment))
		renderer.scale = environment.displayScale
		var image: CGImage?
		var width: CGFloat = 0
		UITraitCollection(userInterfaceStyle: environment.colorScheme == .dark ? .dark : .light).performAsCurrent {
			renderer.render { size, _ in width = size.width - phase }
			image = renderer.cgImage
		}
		let scale = environment.displayScale
		let size = CGSize(width: CGFloat(image?.width ?? 0) / scale, height: CGFloat(image?.height ?? 0) / scale)
		return .init(image: image, size: size, width: width, baseline: baseline.value)
	}
}

// MARK: - Type - OdometerRow

struct OdometerRow {
	
	var items: [OdometerItem] = []
	var size = CGSize.zero
	var baseline: CGFloat = 0
	
	@MainActor
	init(_ segments: TextAnimationSegments, _ environment: EnvironmentValues) {
		let prefix = segments.prefix.characters.isEmpty ? [] : [(OdometerItem.Key.prefix, segments.prefix, nil as OdometerGlyph?)]
		let suffix = segments.suffix.characters.isEmpty ? [] : [(OdometerItem.Key.suffix, segments.suffix, nil as OdometerGlyph?)]
		let glyphs = segments.glyphs.map { (OdometerItem.Key.of($0), AttributedString(String($0.character), attributes: segments.numberAttributes), Optional($0)) }
		var position: CGFloat = 0
		let parts = (prefix + glyphs + suffix).map { key, text, glyph in
			let (origin, phase) = OdometerGlyphs.pixel(position, environment)
			let image = glyph?.digit == nil
				? OdometerGlyphs.text(text, environment, phase: phase)
				: OdometerGlyphs.strip(segments.numberAttributes, environment, phase: phase)
			position += image.width
			return (key: key, image: image, digit: glyph?.digit, origin: origin)
		}
		baseline = parts.map(\.image.baseline).max() ?? 0
		items = parts.map {
			.init(key: $0.key,
				  frame: .init(x: $0.origin, y: baseline - $0.image.baseline, width: $0.image.size.width, height: $0.image.size.height),
				  image: $0.image.image,
				  digit: $0.digit)
		}
		size = .init(width: position, height: items.map(\.frame.maxY).max() ?? 0)
	}
}

// MARK: - Type - OdometerLayersView

final class OdometerLayersView: UIView {
	
	private var items: [OdometerItem.Key: CALayer] = [:]
	private var text: String?
	private var serial = 0
	
	var naturalSize = CGSize.zero {
		didSet {
			if naturalSize != oldValue {
				setNeedsLayout()
			}
		}
	}
	
	override init(frame: CGRect) {
		super.init(frame: frame)
		isUserInteractionEnabled = false
		backgroundColor = .clear
	}
	
	required init?(coder: NSCoder) { nil }
	
	override func layoutSubviews() {
		super.layoutSubviews()
		let scale = naturalSize.odometerScale(fitting: bounds.width)
		let shift = (scale - 1) / 2
		layer.sublayerTransform = CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1),
													  CATransform3DMakeTranslation(bounds.width * shift, bounds.height * shift, 0))
	}
	
	func apply(_ row: [OdometerItem], text: String, motion: OdometerMotion) {
		let motion = self.text == nil || self.text == text ? nil : motion
		self.text = text
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		CATransaction.setCompletionBlock { [weak self] in self?.removeLeftovers() }
		var leaving = items
		for item in row {
			let existing = leaving.removeValue(forKey: item.key)
			let target = existing ?? CALayer()
			if existing == nil {
				layer.addSublayer(target)
				items[item.key] = target
			}
			let previous = (position: target.position, digit: target.contentsRect.minY)
			target.contents = item.image
			target.contentsRect = item.contentsRect
			target.frame = item.frame
			guard let motion else { continue }
			if existing == nil {
				add(motion.animation("position.y", from: item.frame.height, delay: 0, in: target), to: target)
				add(motion.animation("opacity", from: 0, to: 1, delay: 0, in: target), to: target)
				continue
			}
			let rolls = previous.digit != item.contentsRect.minY
			var delay = 0.0
			if rolls, case .glyph(let index) = item.key {
				delay = Double(index) * motion.stagger
			}
			if rolls {
				add(motion.animation("contentsRect.origin.y", from: previous.digit - item.contentsRect.minY, delay: delay, in: target), to: target)
			}
			if previous.position.x != target.position.x {
				add(motion.animation("position.x", from: previous.position.x - target.position.x, delay: delay, in: target), to: target)
			}
			if previous.position.y != target.position.y {
				add(motion.animation("position.y", from: previous.position.y - target.position.y, delay: delay, in: target), to: target)
			}
		}
		for (key, target) in leaving {
			items[key] = nil
			guard let motion else {
				target.removeFromSuperlayer()
				continue
			}
			target.position.y += target.bounds.height
			target.opacity = 0
			add(motion.animation("position.y", from: -target.bounds.height, delay: 0, in: target), to: target)
			add(motion.animation("opacity", from: 1, to: 0, delay: 0, in: target), to: target)
		}
		CATransaction.commit()
	}
	
	private func add(_ animation: CAAnimation, to target: CALayer) {
		serial += 1
		target.add(animation, forKey: "odometer\(serial)")
	}
	
	private func removeLeftovers() {
		let sublayers = layer.sublayers ?? []
		guard sublayers.allSatisfy({ $0.animationKeys()?.isEmpty != false }) else { return }
		sublayers.filter { !items.values.contains($0) }.forEach { $0.removeFromSuperlayer() }
	}
}

// MARK: - Type - OdometerLayers

struct OdometerLayers: UIViewRepresentable {
	
	let row: [OdometerItem]
	let text: String
	let motion: OdometerMotion
	let size: CGSize
	let minimumScale: CGFloat
	
	func sizeThatFits(_ proposal: ProposedViewSize, uiView: OdometerLayersView, context: Context) -> CGSize? {
		let scale = size.odometerScale(fitting: proposal.width ?? size.width, minimum: minimumScale)
		return .init(width: size.width * scale, height: size.height * scale)
	}
	
	func makeUIView(context: Context) -> OdometerLayersView {
		.init()
	}
	
	func updateUIView(_ view: OdometerLayersView, context: Context) {
		view.naturalSize = size
		view.apply(row, text: text, motion: motion)
	}
}

// MARK: - Type - OdometerText

struct OdometerText: View {
	
	let segments: TextAnimationSegments
	let motion: OdometerMotion
	
	@Environment(\.self) private var environment
	
	var body: some View {
		if segments.hasNumber && environment.redactionReasons.isEmpty {
			let row = OdometerRow(segments, environment)
			OdometerLayers(row: row.items, text: segments.string, motion: motion, size: row.size, minimumScale: environment.minimumScaleFactor)
				.alignmentGuide(.firstTextBaseline) { row.baseline * row.size.odometerScale(fitting: $0.width) }
				.alignmentGuide(.lastTextBaseline) { row.baseline * row.size.odometerScale(fitting: $0.width) }
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(segments.string)
		} else {
			Text(segments.full)
		}
	}
}

private struct OdometerPreview: View {
	
	@State private var value = 1_284
	
	var body: some View {
		VStack(spacing: 24) {
			OdometerText(segments: .init(NSAttributedString(string: "$\(value)", attributes: [.font: UIFont.systemFont(ofSize: 48, weight: .bold)])),
						 motion: .init(ease: .backOut, duration: 0.6, stagger: 0.05))
			Button("Random") { value = Int.random(in: 0...99_999) }
				.buttonStyle(.borderedProminent)
		}
	}
}

#Preview("Odometer text") {
	OdometerPreview()
}
#endif
