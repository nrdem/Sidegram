import Foundation
import UIKit

/// A text drawn in two layers, as `MultiScaleTextNode`'s states are: `tintView` draws everything but emoji, in white, and
/// takes its colour from its layer's multiply colour (`textColor`), so a transition can run that colour on the render
/// server; `emojiView` draws only the emoji, untinted. A tint therefore never reaches the emoji.
open class SplitTintTextView: UIView {
    public let tintView: ImmediateTextView
    public let emojiView: ImmediateTextView

    /// The text: its fonts and attributes; its colour is `textColor`.
    public var attributedText: NSAttributedString?

    public var textColor: UIColor = .black {
        didSet {
            self.tintView.layer.layerTintColor = self.textColor.cgColor
        }
    }

    public var maximumNumberOfLines: Int = 1 {
        didSet {
            self.tintView.maximumNumberOfLines = self.maximumNumberOfLines
            self.emojiView.maximumNumberOfLines = self.maximumNumberOfLines
        }
    }

    public var truncationType: CTLineTruncationType = .end {
        didSet {
            self.tintView.truncationType = self.truncationType
            self.emojiView.truncationType = self.truncationType
        }
    }

    private var shimmerOverlay: CALayer?
    private weak var shimmerLayout: TextNodeLayout?
    private var shimmerColors: [UIColor] = []
    private var shimmerSpan: CGFloat = 0
    private var shimmerOffset: CGFloat = 0
    private var shimmerAnimated = false

    public func setShimmerColors(_ colors: [UIColor], span: CGFloat, offset: CGFloat) {
        guard !colors.isEmpty, let layout = self.tintView.cachedLayout,
              self.tintView.bounds.width > 0, self.tintView.bounds.height > 0 else {
            self.shimmerOverlay?.removeFromSuperlayer()
            self.shimmerOverlay = nil
            self.shimmerLayout = nil
            self.shimmerColors = []
            return
        }
        let bounds = CGRect(origin: .zero, size: self.tintView.bounds.size)
        let animated = !UIAccessibility.isReduceMotionEnabled
        if let overlay = self.shimmerOverlay, self.shimmerLayout === layout, overlay.bounds.size == bounds.size,
           self.shimmerColors == colors, self.shimmerSpan == span, self.shimmerOffset == offset, self.shimmerAnimated == animated {
            return
        }

        self.shimmerOverlay?.removeFromSuperlayer()
        let maskImage = UIGraphicsImageRenderer(size: bounds.size).image { _ in
            let parameters = TextNode.DrawingParameters(cachedLayout: layout, renderContentTypes: .text)
            TextNode.draw(bounds, withParameters: parameters, isCancelled: { false }, isRasterizing: false)
        }
        let mask = CALayer()
        mask.frame = bounds
        mask.contents = maskImage.cgImage
        mask.contentsScale = maskImage.scale

        let overlay = CALayer()
        overlay.frame = bounds
        overlay.mask = mask
        overlay.masksToBounds = true

        let band = CAGradientLayer()
        band.startPoint = CGPoint(x: 0.0, y: 0.5)
        band.endPoint = CGPoint(x: 1.0, y: 0.5)
        sidegramConfigureNameGradient(band, colors: colors, span: span, offset: offset, height: bounds.height)
        overlay.addSublayer(band)
        self.layer.addSublayer(overlay)

        self.shimmerOverlay = overlay
        self.shimmerLayout = layout
        self.shimmerColors = colors
        self.shimmerSpan = span
        self.shimmerOffset = offset
        self.shimmerAnimated = animated
    }

    override public init(frame: CGRect) {
        self.tintView = ImmediateTextView()
        self.tintView.renderContentTypes = TextNode.RenderContentTypes.all.subtracting(.emoji)
        self.tintView.layer.layerTintColor = UIColor.black.cgColor
        self.emojiView = ImmediateTextView()
        self.emojiView.renderContentTypes = .emoji

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.addSubview(self.tintView)
        self.addSubview(self.emojiView)
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func updateLayout(_ constrainedSize: CGSize) -> CGSize {
        var text: NSAttributedString?
        if let attributedText = self.attributedText {
            let white = NSMutableAttributedString(attributedString: attributedText)
            white.addAttribute(.foregroundColor, value: UIColor.white, range: NSRange(location: 0, length: white.length))
            text = white
        }
        self.tintView.attributedText = text
        self.emojiView.attributedText = text
        let size = self.tintView.updateLayout(constrainedSize)
        let _ = self.emojiView.updateLayout(constrainedSize)
        self.tintView.frame = CGRect(origin: CGPoint(), size: size)
        self.emojiView.frame = CGRect(origin: CGPoint(), size: size)
        return size
    }
}


public func sidegramConfigureNameGradient(_ layer: CAGradientLayer, colors: [UIColor], span: CGFloat, offset: CGFloat = 0, height: CGFloat) {
    guard !colors.isEmpty, span.isFinite, span > 0 else { return }
    let period = colors + Array(colors.dropLast().reversed())
    layer.colors = (period + Array(period.dropFirst())).map(\.cgColor)
    layer.frame = CGRect(x: -span - offset, y: 0, width: 2 * span, height: height)
    if UIAccessibility.isReduceMotionEnabled {
        layer.removeAnimation(forKey: "sidegramNameGradient")
    } else if (layer.animation(forKey: "sidegramNameGradient") as? CABasicAnimation)?.toValue as? CGFloat != span {
        let movement = CABasicAnimation(keyPath: "transform.translation.x")
        movement.fromValue = 0
        movement.toValue = span
        movement.duration = 3.4
        let now = CACurrentMediaTime()
        movement.beginTime = layer.convertTime(now - now.truncatingRemainder(dividingBy: 3.4), from: nil)
        movement.repeatCount = .infinity
        movement.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(movement, forKey: "sidegramNameGradient")
    }
}
