import UIKit
import Display

public final class SidegramRoleNameShimmer {
    private let overlay = CALayer()
    private let gradient = CAGradientLayer()
    private let textMask = CALayer()
    private weak var renderedLayout: TextNodeLayout?
    private var renderedSize = CGSize.zero

    public init() {
        self.overlay.mask = self.textMask
        self.overlay.masksToBounds = true
        self.overlay.addSublayer(self.gradient)
        self.gradient.startPoint = CGPoint(x: 0.0, y: 0.5)
        self.gradient.endPoint = CGPoint(x: 1.0, y: 0.5)
    }

    public func update(in node: TextNode, size: CGSize, highlight: UIColor = .white, gradientColors: [UIColor] = []) {
        guard (!gradientColors.isEmpty || !UIAccessibility.isReduceMotionEnabled), size.width > 0.0, size.height > 0.0,
              size.width.isFinite, size.height.isFinite, let layout = node.cachedLayout else {
            self.remove()
            return
        }

        let bounds = CGRect(origin: .zero, size: size)
        let sizeChanged = self.renderedSize != size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if self.renderedLayout !== layout || sizeChanged {
            let parameters = TextNode.DrawingParameters(cachedLayout: layout, renderContentTypes: .text)
            let image = UIGraphicsImageRenderer(size: size).image { _ in
                TextNode.draw(bounds, withParameters: parameters, isCancelled: { false }, isRasterizing: false)
            }
            self.textMask.contents = image.cgImage
            self.textMask.contentsScale = image.scale
            self.renderedLayout = layout
            self.renderedSize = size
        }

        self.overlay.frame = bounds
        self.textMask.frame = bounds
        if self.overlay.superlayer !== node.layer {
            node.layer.addSublayer(self.overlay)
        }
        if !gradientColors.isEmpty {
            self.gradient.removeAnimation(forKey: "shimmer")
            sidegramConfigureNameGradient(self.gradient, colors: gradientColors, span: size.width, height: size.height)
            return
        }
        self.gradient.removeAnimation(forKey: "sidegramNameGradient")

        self.gradient.colors = [0.0, 0.35, 1.0, 0.35, 0.0].map {
            highlight.withAlphaComponent($0).cgColor
        }
        let bandWidth = max(14.0, size.width * 0.32)
        self.gradient.frame = CGRect(x: -bandWidth, y: 0.0, width: bandWidth, height: size.height)
        if sizeChanged || self.gradient.animation(forKey: "shimmer") == nil {
            let movement = CABasicAnimation(keyPath: "position.x")
            movement.fromValue = -bandWidth / 2.0
            movement.toValue = size.width + bandWidth / 2.0
            movement.duration = 2.2
            movement.timingFunction = CAMediaTimingFunction(name: .linear)
            movement.repeatCount = .infinity
            self.gradient.add(movement, forKey: "shimmer")
        }
    }

    public func remove() {
        self.gradient.removeAllAnimations()
        self.overlay.removeFromSuperlayer()
        self.textMask.contents = nil
        self.renderedLayout = nil
    }
}
