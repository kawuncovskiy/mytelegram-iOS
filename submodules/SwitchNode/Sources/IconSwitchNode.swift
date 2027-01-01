import Foundation
import Display
import UIKit
import AsyncDisplayKit

private final class IconSwitchNodeViewLayer: CALayer {
    override func setNeedsDisplay() {
    }
}

private func generateCheckIcon(color: UIColor) -> UIImage? {
    return generateImage(CGSize(width: 14.0, height: 14.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(2.0)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: CGPoint(x: 2.5, y: 7.5))
        context.addLine(to: CGPoint(x: 5.5, y: 10.5))
        context.addLine(to: CGPoint(x: 11.5, y: 3.5))
        context.strokePath()
    })
}

private func generateCrossIcon(color: UIColor) -> UIImage? {
    return generateImage(CGSize(width: 12.0, height: 12.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(2.0)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 2.5, y: 2.5))
        context.addLine(to: CGPoint(x: 9.5, y: 9.5))
        context.move(to: CGPoint(x: 9.5, y: 2.5))
        context.addLine(to: CGPoint(x: 2.5, y: 9.5))
        context.strokePath()
    })
}

private func generateLockIcon(color: UIColor) -> UIImage? {
    return generateImage(CGSize(width: 12.0, height: 14.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        context.setStrokeColor(color.cgColor)
        context.setFillColor(color.cgColor)
        context.setLineWidth(1.6)
        context.addArc(center: CGPoint(x: 6.0, y: 5.6), radius: 2.7, startAngle: .pi, endAngle: 0.0, clockwise: false)
        context.strokePath()
        let bodyRect = CGRect(x: 2.0, y: 5.5, width: 8.0, height: 6.5)
        context.addPath(UIBezierPath(roundedRect: bodyRect, cornerRadius: 1.8).cgPath)
        context.fillPath()
    })
}

private final class IconSwitchNodeView: ClassicSwitchView {
    override class var layerClass: AnyClass {
        return IconSwitchNodeViewLayer.self
    }
}

open class IconSwitchNode: ASDisplayNode {
    public var valueUpdated: ((Bool) -> Void)?
    
    public var frameColor = UIColor(rgb: 0xe0e0e0) {
        didSet {
            if self.isNodeLoaded {
                (self.view as! IconSwitchNodeView).tintColor = self.frameColor
            }
        }
    }
    public var handleColor = UIColor(rgb: 0xffffff) {
        didSet {
        }
    }
    public var contentColor = UIColor(rgb: 0x42d451) {
        didSet {
            if self.isNodeLoaded {
                (self.view as! IconSwitchNodeView).onTintColor = self.contentColor
            }
        }
    }
    public var positiveContentColor = UIColor(rgb: 0x00ff00) {
        didSet {
            if self.isNodeLoaded {
                self.updateIconsAndColors()
            }
        }
    }
    public var negativeContentColor = UIColor(rgb: 0xff0000) {
        didSet {
            if self.isNodeLoaded {
                self.updateIconsAndColors()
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
                    (self.view as! IconSwitchNodeView).setOn(value, animated: false)
                }
            }
        }
    }
    
    private var _isLocked: Bool = false
    
    override public init() {
        super.init()
        
        self.setViewBlock({
            return IconSwitchNodeView()
        })
    }
    
    override open func didLoad() {
        super.didLoad()
        
        let switchView = self.view as! IconSwitchNodeView
        switchView.backgroundColor = self.backgroundColor
        switchView.tintColor = self.frameColor
        switchView.onTintColor = self.contentColor
        self.updateIconsAndColors()
        switchView.setOn(self._isOn, animated: false)
        switchView.addTarget(self, action: #selector(switchValueChanged(_:)), for: .valueChanged)
    }

    private func updateIconsAndColors() {
        guard self.isNodeLoaded, let switchView = self.view as? IconSwitchNodeView else {
            return
        }
        let isLockOnlyMode = self.positiveContentColor.isEqual(UIColor.clear)
        if isLockOnlyMode {
            switchView.customOffTrackColor = nil
            switchView.thumbOnIcon = nil
            switchView.thumbOffIcon = self._isLocked ? generateLockIcon(color: self.negativeContentColor) : nil
        } else {
            switchView.customOffTrackColor = self.negativeContentColor
            switchView.thumbOnIcon = generateCheckIcon(color: self.positiveContentColor)
            switchView.thumbOffIcon = self._isLocked ? generateLockIcon(color: self.negativeContentColor) : generateCrossIcon(color: self.negativeContentColor)
        }
    }
    
    public func setOn(_ value: Bool, animated: Bool) {
        self._isOn = value
        if self.isNodeLoaded {
            (self.view as! IconSwitchNodeView).setOn(value, animated: animated)
        }
    }
    
    public func updateIsLocked(_ value: Bool) {
        if self._isLocked == value {
            return
        }
        self._isLocked = value
        if self.isNodeLoaded {
            self.updateIconsAndColors()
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
