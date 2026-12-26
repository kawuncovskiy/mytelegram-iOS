import Foundation
import UIKit
import AsyncDisplayKit
import Display
import ComponentFlow
import AppBundle

/// The glass bar's back arrow (or a modal stack's close X): a 44pt-wide tap target that dims to 0.6 while
/// highlighted, widened for an unread badge, with an optional long-press menu.
final class NavigationBarBackButtonView: ContextControllerSourceView {
    enum Kind: Equatable {
        case back
        case close
    }

    private let onPressed: () -> Void
    private let button: HighlightableButton
    let arrowView: UIImageView
    private let titleLabel: UILabel
    private var badgeNode: NavigationBarBadgeNode?

    private var currentColor: UIColor?
    private var currentKind: Kind?
    private var contextAction: ((UIView, ContextGesture) -> Void)?

    init(onPressed: @escaping () -> Void) {
        self.onPressed = onPressed

        self.button = HighlightableButton()
        self.arrowView = UIImageView()
        self.titleLabel = UILabel()
        self.titleLabel.font = Font.regular(17.0)
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.isGestureEnabled = false
        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button]
        self.button.isAccessibilityElement = false

        self.addSubview(self.button)
        self.button.addSubview(self.arrowView)
        self.button.addSubview(self.titleLabel)

        self.button.highligthedChanged = { [weak self] highlighted in
            guard let self else {
                return
            }
            if highlighted {
                self.button.alpha = 0.4
            } else {
                self.button.alpha = 1.0
                self.button.layer.animateAlpha(from: 0.4, to: 1.0, duration: 0.2)
            }
        }
        self.button.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)

        self.activated = { [weak self] gesture, _ in
            guard let self, let contextAction = self.contextAction else {
                gesture.cancel()
                return
            }
            contextAction(self, gesture)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func pressed() {
        self.onPressed()
    }

    override func accessibilityActivate() -> Bool {
        self.onPressed()
        return true
    }

    func update(kind: Kind, badge: String?, contextAction: ((UIView, ContextGesture) -> Void)?, theme: NavigationBarTheme, strings: NavigationBarStrings, availableSize: CGSize, transition: ComponentTransition) -> CGSize {
        self.contextAction = contextAction
        self.isGestureEnabled = contextAction != nil
        self.accessibilityLabel = kind == .close ? strings.close : strings.back

        if self.currentColor != theme.buttonColor || self.currentKind != kind {
            self.currentColor = theme.buttonColor
            self.currentKind = kind
            switch kind {
            case .back:
                self.arrowView.image = generateImage(CGSize(width: 13.0, height: 22.0), rotatedContext: { size, context in
                    context.clear(CGRect(origin: CGPoint(), size: size))
                    context.setFillColor(UIColor.white.cgColor)
                    context.translateBy(x: 0.0, y: -UIScreenPixel)
                    let _ = try? drawSvgPath(context, path: "M3.60751322,11.5 L11.5468531,3.56066017 C12.1326395,2.97487373 12.1326395,2.02512627 11.5468531,1.43933983 C10.9610666,0.853553391 10.0113191,0.853553391 9.42553271,1.43933983 L0.449102936,10.4157696 C-0.149700979,11.0145735 -0.149700979,11.9854265 0.449102936,12.5842304 L9.42553271,21.5606602 C10.0113191,22.1464466 10.9610666,22.1464466 11.5468531,21.5606602 C12.1326395,20.9748737 12.1326395,20.0251263 11.5468531,19.4393398 L3.60751322,11.5 Z ")
                })?.withRenderingMode(.alwaysTemplate)
                self.arrowView.tintColor = theme.buttonColor
                self.arrowView.isHidden = false
            case .close:
                self.arrowView.image = nil
                self.arrowView.isHidden = true
            }
        }

        let hasBadge = badge != nil && !(badge?.isEmpty ?? true)
        self.titleLabel.textColor = theme.buttonColor
        var width: CGFloat = 0.0
        switch kind {
        case .back:
            let arrowSize = self.arrowView.image?.size ?? CGSize(width: 13.0, height: 22.0)
            let arrowFrame = CGRect(origin: CGPoint(x: 0.0, y: floor((availableSize.height - arrowSize.height) * 0.5)), size: arrowSize)
            transition.setPosition(view: self.arrowView, position: arrowFrame.center)
            transition.setBounds(view: self.arrowView, bounds: CGRect(origin: CGPoint(), size: arrowFrame.size))

            if hasBadge, let badge {
                self.titleLabel.isHidden = true
                let badgeNode: NavigationBarBadgeNode
                if let current = self.badgeNode {
                    badgeNode = current
                } else {
                    badgeNode = NavigationBarBadgeNode(fillColor: theme.buttonColor, strokeColor: theme.buttonColor, textColor: theme.badgeTextColor)
                    badgeNode.isUserInteractionEnabled = false
                    self.badgeNode = badgeNode
                    self.button.addSubnode(badgeNode)
                }
                badgeNode.updateTheme(fillColor: theme.buttonColor, strokeColor: theme.buttonColor, textColor: theme.badgeTextColor)
                badgeNode.text = badge
                let badgeSize = badgeNode.measure(CGSize(width: 200.0, height: 100.0))
                badgeNode.frame = CGRect(origin: CGPoint(x: 16.0, y: floor((availableSize.height - badgeSize.height) * 0.5)), size: badgeSize)
                width = max(44.0, 16.0 + badgeSize.width + 4.0)
            } else {
                if let badgeNode = self.badgeNode {
                    self.badgeNode = nil
                    badgeNode.removeFromSupernode()
                }
                self.titleLabel.text = strings.back
                self.titleLabel.isHidden = false
                let titleSize = self.titleLabel.sizeThatFits(CGSize(width: 120.0, height: availableSize.height))
                let titleFrame = CGRect(origin: CGPoint(x: 19.0, y: floor((availableSize.height - titleSize.height) * 0.5)), size: titleSize)
                self.titleLabel.frame = titleFrame
                width = max(44.0, titleFrame.maxX + 4.0)
            }
        case .close:
            if let badgeNode = self.badgeNode {
                self.badgeNode = nil
                badgeNode.removeFromSupernode()
            }
            self.titleLabel.text = strings.close
            self.titleLabel.isHidden = false
            let titleSize = self.titleLabel.sizeThatFits(CGSize(width: 140.0, height: availableSize.height))
            let titleFrame = CGRect(origin: CGPoint(x: 8.0, y: floor((availableSize.height - titleSize.height) * 0.5)), size: titleSize)
            self.titleLabel.frame = titleFrame
            width = max(44.0, titleFrame.maxX + 4.0)
        }

        let size = CGSize(width: width, height: availableSize.height)
        transition.setFrame(view: self.button, frame: CGRect(origin: CGPoint(), size: size))
        return size
    }
}
