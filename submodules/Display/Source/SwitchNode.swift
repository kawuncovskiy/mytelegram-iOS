import Foundation
import UIKit
import AsyncDisplayKit

private final class SwitchNodeViewLayer: CALayer {
    override func setNeedsDisplay() {
    }
}

/// Authentic iOS 18 UISwitch implementation rendered with custom layers so iOS 26/27 Liquid Glass
/// (which ignores UIDesignRequiresCompatibility when built with the iOS 27 SDK) cannot override it.
/// Subclasses UISwitch so all existing `as? UISwitch` / `is UISwitch` checks continue to work.
open class ClassicSwitchView: UISwitch {
    private static let switchSize = CGSize(width: 51.0, height: 31.0)
    private static let thumbInset: CGFloat = 2.0
    private static let thumbDiameter: CGFloat = 27.0
    private static let thumbPressedWidth: CGFloat = 33.0

    private let classicContainerView: UIView
    private let trackView: UIView
    private let thumbView: UIView
    private let thumbOnIconView: UIImageView
    private let thumbOffIconView: UIImageView

    private var _classicIsOn: Bool = false
    private var _classicOnTintColor: UIColor?
    private var _classicOffTintColor: UIColor?
    private var _classicThumbTintColor: UIColor?

    private var touchStartPoint: CGPoint?
    private var isPressed: Bool = false
    private var isDraggingThumb: Bool = false
    private var dragPreviewIsOn: Bool = false
    private var impactFeedbackGenerator: UIImpactFeedbackGenerator?

    public var thumbOnIcon: UIImage? {
        didSet {
            self.thumbOnIconView.image = self.thumbOnIcon
            self.thumbOnIconView.isHidden = self.thumbOnIcon == nil
            self.updateThumbIcons(isOn: self.displayedIsOn, animated: false)
        }
    }

    public var thumbOffIcon: UIImage? {
        didSet {
            self.thumbOffIconView.image = self.thumbOffIcon
            self.thumbOffIconView.isHidden = self.thumbOffIcon == nil
            self.updateThumbIcons(isOn: self.displayedIsOn, animated: false)
        }
    }

    public var customOffTrackColor: UIColor? {
        didSet {
            if self.customOffTrackColor != oldValue {
                self.updateAppearance(animated: false)
            }
        }
    }

    private var displayedIsOn: Bool {
        return self.isDraggingThumb ? self.dragPreviewIsOn : self._classicIsOn
    }

    override public init(frame: CGRect) {
        self.classicContainerView = UIView(frame: CGRect(origin: .zero, size: ClassicSwitchView.switchSize))
        self.classicContainerView.isUserInteractionEnabled = false
        self.classicContainerView.clipsToBounds = false

        self.trackView = UIView(frame: CGRect(origin: .zero, size: ClassicSwitchView.switchSize))
        self.trackView.isUserInteractionEnabled = false
        self.trackView.layer.cornerRadius = ClassicSwitchView.switchSize.height * 0.5
        if #available(iOS 13.0, *) {
            self.trackView.layer.cornerCurve = .circular
        }

        self.thumbView = UIView(frame: CGRect(x: ClassicSwitchView.thumbInset, y: ClassicSwitchView.thumbInset, width: ClassicSwitchView.thumbDiameter, height: ClassicSwitchView.thumbDiameter))
        self.thumbView.isUserInteractionEnabled = false
        self.thumbView.backgroundColor = .white
        self.thumbView.layer.cornerRadius = ClassicSwitchView.thumbDiameter * 0.5
        if #available(iOS 13.0, *) {
            self.thumbView.layer.cornerCurve = .circular
        }
        self.thumbView.layer.borderWidth = 0.5
        self.thumbView.layer.borderColor = UIColor(white: 0.0, alpha: 0.04).cgColor
        self.thumbView.layer.shadowColor = UIColor.black.cgColor
        self.thumbView.layer.shadowOpacity = 0.15
        self.thumbView.layer.shadowOffset = CGSize(width: 0.0, height: 3.0)
        self.thumbView.layer.shadowRadius = 4.0

        self.thumbOnIconView = UIImageView()
        self.thumbOnIconView.contentMode = .center
        self.thumbOnIconView.isUserInteractionEnabled = false
        self.thumbOnIconView.isHidden = true

        self.thumbOffIconView = UIImageView()
        self.thumbOffIconView.contentMode = .center
        self.thumbOffIconView.isUserInteractionEnabled = false
        self.thumbOffIconView.isHidden = true

        let resolvedFrame = frame.size == .zero ? CGRect(origin: frame.origin, size: ClassicSwitchView.switchSize) : frame
        super.init(frame: resolvedFrame)

        self.clipsToBounds = false
        self.isExclusiveTouch = true

        self.classicContainerView.addSubview(self.trackView)
        self.thumbView.addSubview(self.thumbOnIconView)
        self.thumbView.addSubview(self.thumbOffIconView)
        self.classicContainerView.addSubview(self.thumbView)
        self.addSubview(self.classicContainerView)

        self.suppressNativeSwitchElements()
        self.updateAppearance(animated: false)
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override open var intrinsicContentSize: CGSize {
        return ClassicSwitchView.switchSize
    }

    override open func sizeThatFits(_ size: CGSize) -> CGSize {
        return ClassicSwitchView.switchSize
    }

    override open var isOn: Bool {
        get {
            return self._classicIsOn
        }
        set {
            self.setOn(newValue, animated: false)
        }
    }

    override open var onTintColor: UIColor? {
        get {
            return self._classicOnTintColor
        }
        set {
            self._classicOnTintColor = newValue
            self.updateAppearance(animated: false)
        }
    }

    override open var tintColor: UIColor! {
        get {
            return self._classicOffTintColor ?? super.tintColor
        }
        set {
            self._classicOffTintColor = newValue
            self.updateAppearance(animated: false)
        }
    }

    override open var thumbTintColor: UIColor? {
        get {
            return self._classicThumbTintColor
        }
        set {
            self._classicThumbTintColor = newValue
            self.updateAppearance(animated: false)
        }
    }

    override open var isEnabled: Bool {
        didSet {
            self.classicContainerView.alpha = self.isEnabled ? 1.0 : 0.5
        }
    }

    override open func setOn(_ on: Bool, animated: Bool) {
        let changed = self._classicIsOn != on
        self._classicIsOn = on
        super.setOn(on, animated: false)
        self.updateAppearance(animated: animated && changed)
    }

    override open func didAddSubview(_ subview: UIView) {
        super.didAddSubview(subview)
        if subview !== self.classicContainerView {
            subview.isHidden = true
            subview.alpha = 0.0
            subview.isUserInteractionEnabled = false
        }
    }

    override open func didMoveToWindow() {
        super.didMoveToWindow()
        self.suppressNativeSwitchElements()
        self.updateAppearance(animated: false)
    }

    override open func layoutSubviews() {
        super.layoutSubviews()
        self.suppressNativeSwitchElements()
        let originX = floor((self.bounds.width - ClassicSwitchView.switchSize.width) * 0.5)
        let originY = floor((self.bounds.height - ClassicSwitchView.switchSize.height) * 0.5)
        self.classicContainerView.frame = CGRect(origin: CGPoint(x: max(0.0, originX), y: max(0.0, originY)), size: ClassicSwitchView.switchSize)
        self.trackView.frame = CGRect(origin: .zero, size: ClassicSwitchView.switchSize)
        if self.thumbView.layer.animationKeys()?.isEmpty ?? true {
            self.updateAppearance(animated: false)
        }
    }

    override open func accessibilityActivate() -> Bool {
        guard self.isEnabled && self.isUserInteractionEnabled else {
            return false
        }
        self.setOn(!self._classicIsOn, animated: true)
        self.sendActions(for: .valueChanged)
        return true
    }

    private func suppressNativeSwitchElements() {
        for subview in self.subviews where subview !== self.classicContainerView {
            subview.isHidden = true
            subview.alpha = 0.0
            subview.isUserInteractionEnabled = false
        }
        if let recognizers = self.gestureRecognizers {
            for recognizer in recognizers {
                let name = NSStringFromClass(type(of: recognizer))
                if name.hasPrefix("_UI") || name.contains("Switch") || name.contains("Fluid") || name.contains("Flex") {
                    recognizer.isEnabled = false
                }
            }
        }
    }

    private func resolvedOffTrackColor() -> UIColor {
        if let customOffTrackColor = self.customOffTrackColor {
            return customOffTrackColor
        }
        if let offColor = self._classicOffTintColor, offColor != .clear {
            return offColor
        }
        if #available(iOS 13.0, *) {
            return UIColor { traitCollection in
                return traitCollection.userInterfaceStyle == .dark ? UIColor(rgb: 0x39393d) : UIColor(rgb: 0xe9e9ea)
            }
        }
        return UIColor(rgb: 0xe9e9ea)
    }

    private func resolvedOnTrackColor() -> UIColor {
        if let onColor = self._classicOnTintColor, onColor != .clear {
            return onColor
        }
        return UIColor(rgb: 0x34c759)
    }

    private func thumbFrame(isOn: Bool, pressed: Bool) -> CGRect {
        let width = pressed ? ClassicSwitchView.thumbPressedWidth : ClassicSwitchView.thumbDiameter
        let x: CGFloat
        if isOn {
            x = ClassicSwitchView.switchSize.width - ClassicSwitchView.thumbInset - width
        } else {
            x = ClassicSwitchView.thumbInset
        }
        return CGRect(x: x, y: ClassicSwitchView.thumbInset, width: width, height: ClassicSwitchView.thumbDiameter)
    }

    private func updateThumbIcons(isOn: Bool, animated: Bool) {
        let thumbSize = self.thumbView.bounds.size
        let center = CGPoint(x: thumbSize.width * 0.5, y: thumbSize.height * 0.5)
        if let onImage = self.thumbOnIconView.image {
            self.thumbOnIconView.bounds = CGRect(origin: .zero, size: onImage.size)
            self.thumbOnIconView.center = center
        }
        if let offImage = self.thumbOffIconView.image {
            self.thumbOffIconView.bounds = CGRect(origin: .zero, size: offImage.size)
            self.thumbOffIconView.center = center
        }
        let apply = {
            self.thumbOnIconView.alpha = isOn ? 1.0 : 0.0
            self.thumbOffIconView.alpha = isOn ? 0.0 : 1.0
        }
        if animated {
            UIView.animate(withDuration: 0.18, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: apply)
        } else {
            apply()
        }
    }

    private func updateAppearance(animated: Bool) {
        let isOn = self.displayedIsOn
        let trackColor = isOn ? self.resolvedOnTrackColor() : self.resolvedOffTrackColor()
        let targetThumbFrame = self.thumbFrame(isOn: isOn, pressed: self.isPressed)
        let thumbColor = self._classicThumbTintColor ?? .white

        let apply = {
            self.trackView.backgroundColor = trackColor
            self.thumbView.backgroundColor = thumbColor
            self.thumbView.frame = targetThumbFrame
            let center = CGPoint(x: targetThumbFrame.width * 0.5, y: targetThumbFrame.height * 0.5)
            self.thumbOnIconView.center = center
            self.thumbOffIconView.center = center
            self.thumbOnIconView.alpha = isOn ? 1.0 : 0.0
            self.thumbOffIconView.alpha = isOn ? 0.0 : 1.0
        }
        if animated {
            UIView.animate(withDuration: 0.22, delay: 0.0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: apply)
        } else {
            apply()
        }
    }

    override open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard self.isEnabled && self.isUserInteractionEnabled, let touch = touches.first else {
            return
        }
        self.touchStartPoint = touch.location(in: self)
        self.isPressed = true
        self.isDraggingThumb = false
        self.dragPreviewIsOn = self._classicIsOn
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        self.impactFeedbackGenerator = generator
        self.updateAppearance(animated: true)
    }

    override open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard self.isEnabled && self.isUserInteractionEnabled, let start = self.touchStartPoint, let touch = touches.first else {
            return
        }
        let point = touch.location(in: self)
        if !self.isDraggingThumb && abs(point.x - start.x) > 4.0 {
            self.isDraggingThumb = true
        }
        if self.isDraggingThumb {
            let targetOn = point.x >= self.bounds.width * 0.5
            if targetOn != self.dragPreviewIsOn {
                self.dragPreviewIsOn = targetOn
                self.impactFeedbackGenerator?.impactOccurred()
                self.updateAppearance(animated: true)
            }
        }
    }

    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard self.touchStartPoint != nil else {
            return
        }
        let wasDragging = self.isDraggingThumb
        let previewOn = self.dragPreviewIsOn
        let endPoint = touches.first?.location(in: self)
        self.touchStartPoint = nil
        self.isPressed = false
        self.isDraggingThumb = false

        if wasDragging {
            if previewOn != self._classicIsOn {
                self.setOn(previewOn, animated: true)
                self.sendActions(for: .valueChanged)
            } else {
                self.updateAppearance(animated: true)
            }
        } else if let endPoint, self.bounds.insetBy(dx: -12.0, dy: -12.0).contains(endPoint) {
            self.impactFeedbackGenerator?.impactOccurred()
            self.setOn(!self._classicIsOn, animated: true)
            self.sendActions(for: .valueChanged)
        } else {
            self.updateAppearance(animated: true)
        }
        self.impactFeedbackGenerator = nil
    }

    override open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        self.touchStartPoint = nil
        self.isPressed = false
        self.isDraggingThumb = false
        self.impactFeedbackGenerator = nil
        self.updateAppearance(animated: true)
    }
}

private final class SwitchNodeView: ClassicSwitchView {
    override class var layerClass: AnyClass {
        return SwitchNodeViewLayer.self
    }
}

open class SwitchNode: ASDisplayNode {
    public var valueUpdated: ((Bool) -> Void)?
    
    public var frameColor = UIColor(rgb: 0xe0e0e0) {
        didSet {
            if self.isNodeLoaded {
                if oldValue != self.frameColor {
                    (self.view as! ClassicSwitchView).tintColor = self.frameColor
                }
            }
        }
    }
    public var handleColor = UIColor(rgb: 0xffffff) {
        didSet {
            if self.isNodeLoaded {
                //(self.view as! UISwitch).thumbTintColor = self.handleColor
            }
        }
    }
    public var contentColor = UIColor(rgb: 0x42d451) {
        didSet {
            if self.isNodeLoaded {
                if oldValue != self.contentColor {
                    (self.view as! ClassicSwitchView).onTintColor = self.contentColor
                }
            }
        }
    }
    
    private var _isOn: Bool = false
    public var isOn: Bool {
        get {
            return self._isOn
        } set(value) {
            if (value != self._isOn) {
                self._isOn = value
                if self.isNodeLoaded {
                    (self.view as! ClassicSwitchView).setOn(value, animated: false)
                }
            }
        }
    }
    
    override public init() {
        super.init()
        
        self.setViewBlock({
            return SwitchNodeView()
        })
    }
    
    override open func didLoad() {
        super.didLoad()
        
        self.view.isAccessibilityElement = false
        
        let switchView = self.view as! ClassicSwitchView
        switchView.backgroundColor = self.backgroundColor
        switchView.tintColor = self.frameColor
        switchView.onTintColor = self.contentColor
        
        switchView.setOn(self._isOn, animated: false)
        
        switchView.addTarget(self, action: #selector(switchValueChanged(_:)), for: .valueChanged)
    }
    
    public func setOn(_ value: Bool, animated: Bool) {
        self._isOn = value
        if self.isNodeLoaded {
            (self.view as! ClassicSwitchView).setOn(value, animated: animated)
        }
    }
    
    override open func calculateSizeThatFits(_ constrainedSize: CGSize) -> CGSize {
        return CGSize(width: 51.0, height: 31.0)
    }
    
    @objc func switchValueChanged(_ view: UISwitch) {
        self._isOn = view.isOn
        self.valueUpdated?(view.isOn)
    }
}
