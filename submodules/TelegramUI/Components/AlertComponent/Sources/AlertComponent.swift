import Foundation
import UIKit
import AsyncDisplayKit
import Display
import ComponentFlow
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import MultilineTextComponent
import ViewControllerComponent
import ComponentDisplayAdapters

public final class AlertComponentEnvironment: Equatable {
    public let theme: PresentationTheme
    public let strings: PresentationStrings
    public let isActionSheet: Bool
    
    public init(
        theme: PresentationTheme,
        strings: PresentationStrings,
        isActionSheet: Bool = false
    ) {
        self.theme = theme
        self.strings = strings
        self.isActionSheet = isActionSheet
    }
    
    public static func ==(lhs: AlertComponentEnvironment, rhs: AlertComponentEnvironment) -> Bool {
        if lhs.theme !== rhs.theme {
            return false
        }
        if lhs.strings !== rhs.strings {
            return false
        }
        if lhs.isActionSheet != rhs.isActionSheet {
            return false
        }
        return true
    }
}

private final class AlertScreenComponent: Component {
    typealias EnvironmentType = ViewControllerComponentContainer.Environment
    
    let configuration: AlertScreen.Configuration
    let content: Signal<[AnyComponentWithIdentity<AlertComponentEnvironment>], NoError>
    let actions: Signal<[AlertScreen.Action], NoError>
    let ready: Promise<Bool>
    
    init(
        configuration: AlertScreen.Configuration,
        content: Signal<[AnyComponentWithIdentity<AlertComponentEnvironment>], NoError>,
        actions: Signal<[AlertScreen.Action], NoError>,
        ready: Promise<Bool>
    ) {
        self.configuration = configuration
        self.content = content
        self.actions = actions
        self.ready = ready
    }
    
    static func ==(lhs: AlertScreenComponent, rhs: AlertScreenComponent) -> Bool {
        return true
    }
    
    enum KeyCommand {
        case up
        case down
        case left
        case right
        case escape
        case enter
    }
    
    final class View: UIView, UIGestureRecognizerDelegate {
        private let dimView = UIView()
        private let sheetContainerView = UIView()
        
        private let mainCardView = UIView()
        private let mainBlurView = UIVisualEffectView(effect: nil)
        private let mainTintView = UIView()
        private let mainContentView = UIView()
        private var separatorLayers: [SimpleLayer] = []
        
        private let cancelCardView = UIView()
        private let cancelBlurView = UIVisualEffectView(effect: nil)
        private let cancelTintView = UIView()
        private let cancelContentView = UIView()
        
        private var lastBackgroundType: PresentationThemeActionSheetBackgroundType?
        private var isActionSheetMode: Bool = false
        private var currentSheetTravelDistance: CGFloat = 0.0
        
        private var disposable: Disposable?
        private var content: [AnyComponentWithIdentity<AlertComponentEnvironment>]?
        private var actions: [AlertScreen.Action]?
        
        private var contentItems: [AnyHashable: ComponentView<AlertComponentEnvironment>] = [:]
        private var actionItems: [AnyHashable: ComponentView<AlertComponentEnvironment>] = [:]
        
        private var highlightedAction: AnyHashable?
        private let hapticFeedback = HapticFeedback()
                
        private enum ActionLayout {
            case horizontal
            case vertical
            case verticalReversed
            
            var isVertical: Bool {
                switch self {
                case .vertical, .verticalReversed:
                    return true
                default:
                    return false
                }
            }
        }
        private var effectiveActionLayout: ActionLayout = .horizontal
        
        fileprivate var dismissedByTapOutside = false
        
        private var isUpdating: Bool = false
        private var component: AlertScreenComponent?
        private var environment: EnvironmentType?
        private weak var state: EmptyComponentState?
                
        override init(frame: CGRect) {
            super.init(frame: frame)
            
            self.dimView.alpha = 0.0
            self.dimView.backgroundColor = UIColor(white: 0.0, alpha: 0.5)
            
            self.mainCardView.clipsToBounds = true
            self.mainCardView.layer.cornerRadius = 14.0
            if #available(iOS 13.0, *) {
                self.mainCardView.layer.cornerCurve = .continuous
            }
            self.mainBlurView.isUserInteractionEnabled = false
            self.mainTintView.isUserInteractionEnabled = false
            self.mainCardView.addSubview(self.mainBlurView)
            self.mainCardView.addSubview(self.mainTintView)
            self.mainCardView.addSubview(self.mainContentView)
            
            self.cancelCardView.clipsToBounds = true
            self.cancelCardView.layer.cornerRadius = 13.0
            if #available(iOS 13.0, *) {
                self.cancelCardView.layer.cornerCurve = .continuous
            }
            self.cancelCardView.isHidden = true
            self.cancelBlurView.isUserInteractionEnabled = false
            self.cancelTintView.isUserInteractionEnabled = false
            self.cancelCardView.addSubview(self.cancelBlurView)
            self.cancelCardView.addSubview(self.cancelTintView)
            self.cancelCardView.addSubview(self.cancelContentView)
            
            self.addSubview(self.dimView)
            self.addSubview(self.sheetContainerView)
            self.sheetContainerView.addSubview(self.mainCardView)
            self.sheetContainerView.addSubview(self.cancelCardView)
            
            self.dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.dimTapped)))
            
            let tapRecognizer = ActionSelectionGestureRecognizer(target: self, action: #selector(self.actionTapped(_:)))
            tapRecognizer.delegate = self
            self.sheetContainerView.addGestureRecognizer(tapRecognizer)
        }
        
        required init?(coder: NSCoder) {
            preconditionFailure()
        }
        
        deinit {
            self.disposable?.dispose()
        }
        
        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if gestureRecognizer is ActionSelectionGestureRecognizer {
                let location = gestureRecognizer.location(in: self.sheetContainerView)
                for (_, action) in self.actionItems {
                    if let actionView = action.view, actionView.superview != nil {
                        let actionFrame = actionView.convert(actionView.bounds, to: self.sheetContainerView)
                        if actionFrame.contains(location) {
                            return true
                        }
                    }
                }
                return false
            } else {
                return super.gestureRecognizerShouldBegin(gestureRecognizer)
            }
        }
        
        @objc private func actionTapped(_ gestureRecognizer: ActionSelectionGestureRecognizer) {
            let location = gestureRecognizer.location(in: self.sheetContainerView)
            switch gestureRecognizer.state {
            case .began, .changed:
                var highlightedActionId: AnyHashable?
                for (actionId, action) in self.actionItems {
                    if let actionView = action.view, actionView.superview != nil {
                        let actionFrame = actionView.convert(actionView.bounds, to: self.sheetContainerView)
                        if actionFrame.contains(location) {
                            highlightedActionId = actionId
                            break
                        }
                    }
                }
                if self.highlightedAction != highlightedActionId {
                    self.highlightedAction = highlightedActionId
                    self.state?.updated(transition: .easeInOut(duration: 0.12))
                    
                    if case .changed = gestureRecognizer.state, highlightedActionId != nil {
                        self.hapticFeedback.tap()
                    }
                }
            case .ended:
                if let _ = self.highlightedAction {
                    self.performHighlightedAction()
                    self.highlightedAction = nil
                    self.state?.updated(transition: .easeInOut(duration: 0.15))
                }
            case .cancelled:
                self.highlightedAction = nil
                self.state?.updated(transition: .easeInOut(duration: 0.15))
            default:
                break
            }
        }
        
        @objc private func dimTapped() {
            let _ = self.dismissWithoutAction()
        }
        
        /// A dismissal that is not one of the alert's actions — a tap outside, the Escape key, VoiceOver's escape
        /// gesture — follows the outside-tap rule: allowed only when the configuration allows it, and reported as
        /// "by outside tap" (hosts such as web `alert`/`confirm` panels finish their request only then).
        private func dismissWithoutAction() -> Bool {
            guard let component = self.component else {
                return false
            }
            return AlertOutsideDismissal.perform(configuration: component.configuration, markDismissedByOutsideTap: { [weak self] in
                self?.dismissedByTapOutside = true
            }, dismiss: { [weak self] in
                self?.requestDismiss()
            })
        }
        
        func animateIn() {
            if self.isActionSheetMode {
                let alphaTransition = ComponentTransition(animation: .curve(duration: 0.3, curve: .linear))
                alphaTransition.setAlpha(view: self.dimView, alpha: 1.0)
                let offset = max(200.0, self.currentSheetTravelDistance)
                self.sheetContainerView.layer.animatePosition(from: CGPoint(x: 0.0, y: offset), to: CGPoint(), duration: 0.5, timingFunction: kCAMediaTimingFunctionSpring, additive: true)
            } else {
                let alphaTransition = ComponentTransition(animation: .curve(duration: 0.25, curve: .linear))
                let scaleTransition = ComponentTransition(animation: .curve(duration: 0.5, curve: .spring))
                alphaTransition.setAlpha(view: self.dimView, alpha: 1.0)
                scaleTransition.animateScale(view: self.sheetContainerView, from: 0.8, to: 1.0)
                alphaTransition.animateAlpha(view: self.sheetContainerView, from: 0.0, to: 1.0)
            }
        }
        
        func animateOut(completion: @escaping () -> Void) {
            if self.isActionSheetMode {
                let transition = ComponentTransition(animation: .curve(duration: 0.25, curve: .linear))
                transition.setAlpha(view: self.dimView, alpha: 0.0)
                let offset = max(200.0, self.currentSheetTravelDistance)
                self.sheetContainerView.layer.animatePosition(from: CGPoint(), to: CGPoint(x: 0.0, y: offset), duration: 0.3, timingFunction: CAMediaTimingFunctionName.easeOut.rawValue, removeOnCompletion: false, additive: true, completion: { _ in
                    completion()
                })
            } else {
                let transition = ComponentTransition(animation: .curve(duration: 0.25, curve: .linear))
                transition.setAlpha(view: self.dimView, alpha: 0.0, completion: { _ in
                    completion()
                })
                var initialAlpha: CGFloat = 1.0
                if let presentationLayer = self.sheetContainerView.layer.presentation() {
                    initialAlpha = CGFloat(presentationLayer.opacity)
                }
                self.sheetContainerView.layer.animateAlpha(from: initialAlpha, to: 0.0, duration: 0.25, removeOnCompletion: false)
                self.sheetContainerView.layer.animateScale(from: 1.0, to: 0.8, duration: 0.3, removeOnCompletion: false)
            }
        }
        
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let result = super.hitTest(point, with: event)
            if result === self.sheetContainerView {
                return self.dimView
            }
            return result
        }
        
        /// VoiceOver's escape gesture: as a tap outside the alert.
        override func accessibilityPerformEscape() -> Bool {
            return self.dismissWithoutAction()
        }
        
        func requestDismiss() {
            guard let controller = self.environment?.controller() as? AlertScreen else {
                return
            }
            controller.dismiss(completion: nil)
        }
        
        func handleKeyCommand(_ command: KeyCommand) {
            switch command {
            case .up:
                guard self.effectiveActionLayout.isVertical else {
                    return
                }
                self.updateActionHighlight(previous: false)
            case .down:
                guard self.effectiveActionLayout.isVertical else {
                    return
                }
                self.updateActionHighlight(previous: true)
            case .left:
                guard !self.effectiveActionLayout.isVertical else {
                    return
                }
                self.updateActionHighlight(previous: true)
            case .right:
                guard !self.effectiveActionLayout.isVertical else {
                    return
                }
                self.updateActionHighlight(previous: false)
            case .escape:
                let _ = self.dismissWithoutAction()
            case .enter:
                self.performHighlightedAction()
            }
        }
        
        func updateActionHighlight(previous: Bool) {
            guard let actions = self.actions else {
                return
            }
            guard let highlightedAction = self.highlightedAction else {
                if let action = actions.first(where: { $0.type == .default }) {
                    self.highlightedAction = action.id
                } else if let action = actions.first(where: { $0.type == .defaultDestructive }) {
                    self.highlightedAction = action.id
                } else if case .verticalReversed = self.effectiveActionLayout, let action = actions.last {
                    self.highlightedAction = action.id
                } else if let action = actions.first {
                    self.highlightedAction = action.id
                }
                self.state?.updated(transition: .easeInOut(duration: 0.2))
                return
            }
            
            let sequence = previous ? actions.reversed() : actions
            var selectNext = false
            var newHighlightedAction: AnyHashable?
            
            for action in sequence {
                let id = AnyHashable(action.id)
                if selectNext {
                    newHighlightedAction = id
                    break
                } else if id == highlightedAction {
                    selectNext = true
                }
            }
            guard let newHighlightedAction else {
                return
            }
            self.highlightedAction = newHighlightedAction
            self.state?.updated(transition: .easeInOut(duration: 0.2))
        }
        
        func performHighlightedAction() {
            guard let actions = self.actions else {
                return
            }
            guard let highlightedAction = self.highlightedAction else {
                return
            }
            guard let action = actions.first(where: { AnyHashable($0.id) == highlightedAction }) else {
                return
            }
            action.action()
            if action.autoDismiss {
                self.requestDismiss()
            }
        }
                        
        func update(component: AlertScreenComponent, availableSize: CGSize, state: EmptyComponentState, environment: Environment<ViewControllerComponentContainer.Environment>, transition: ComponentTransition) -> CGSize {
            self.isUpdating = true
            defer {
                self.isUpdating = false
            }
            
            let environment = environment[ViewControllerComponentContainer.Environment.self].value
            self.environment = environment
            self.state = state
            
            if self.component == nil {
                self.disposable = (combineLatest(
                    queue: Queue.mainQueue(),
                    component.content,
                    component.actions
                ) |> deliverOnMainQueue).start(next: { [weak self] content, actions in
                    guard let self else {
                        return
                    }
                    self.content = content
                    self.actions = actions
                    
                    if !self.isUpdating {
                        self.state?.updated(transition: .easeInOut(duration: 0.25))
                    }
                })
            }
            
            self.component = component
            
            var isActionSheetContent = true
            var hasWideRichContent = false
            if let content = self.content {
                for item in content {
                    let wrapped = item.component.wrapped
                    let typeName = String(describing: type(of: wrapped))
                    if !(wrapped is AlertTitleComponent || wrapped is AlertTextComponent || typeName.contains("AlertHeaderComponent")) {
                        isActionSheetContent = false
                    }
                    if typeName.contains("Table") || typeName.contains("WebpagePreview") || typeName.contains("TransferHeader") {
                        hasWideRichContent = true
                    }
                }
            }
            let actionsCount = self.actions?.count ?? 0
            let isActionSheetMode: Bool
            if case .vertical = component.configuration.actionAlignment, component.configuration.dismissOnOutsideTap, isActionSheetContent, actionsCount >= 2 {
                isActionSheetMode = true
            } else {
                isActionSheetMode = false
            }
            self.isActionSheetMode = isActionSheetMode
            
            let actionSheetTheme = environment.theme.actionSheet
            self.dimView.backgroundColor = isActionSheetMode ? actionSheetTheme.dimColor : UIColor(white: 0.0, alpha: 0.5)
            if self.lastBackgroundType != actionSheetTheme.backgroundType {
                self.lastBackgroundType = actionSheetTheme.backgroundType
                let blurStyle: UIBlurEffect.Style = actionSheetTheme.backgroundType == .light ? .light : .dark
                self.mainBlurView.effect = UIBlurEffect(style: blurStyle)
                self.cancelBlurView.effect = UIBlurEffect(style: blurStyle)
            }
            self.mainTintView.backgroundColor = actionSheetTheme.itemBackgroundColor
            self.cancelTintView.backgroundColor = actionSheetTheme.itemBackgroundColor
            
            let cardCornerRadius: CGFloat = isActionSheetMode ? 13.0 : 14.0
            self.mainCardView.layer.cornerRadius = cardCornerRadius
            self.cancelCardView.layer.cornerRadius = cardCornerRadius
            
            let sheetSideInset: CGFloat = 10.0
            let alertWidth: CGFloat = isActionSheetMode ? min(availableSize.width - sheetSideInset * 2.0, 394.0) : (hasWideRichContent ? 284.0 : 270.0)
            let contentTopInset: CGFloat = isActionSheetMode ? 16.0 : 18.0
            let contentBottomInset: CGFloat = isActionSheetMode ? 16.0 : 18.0
            let contentSideInset: CGFloat = isActionSheetMode ? 16.0 : 18.0
            let contentSpacing: CGFloat = 6.0
            let actionHeight: CGFloat = isActionSheetMode ? AlertActionComponent.actionSheetActionHeight : AlertActionComponent.actionHeight
            let fullWidthActionSize = CGSize(width: alertWidth, height: actionHeight)
            let halfWidthLeft = floor(alertWidth / 2.0)
            let halfWidthActionSize = CGSize(width: halfWidthLeft, height: actionHeight)
    
            let alertEnvironment = AlertComponentEnvironment(theme: environment.theme, strings: environment.strings, isActionSheet: isActionSheetMode)
            
            var alertHeight: CGFloat = 0.0
            var contentOriginY: CGFloat = 0.0
            var validContentIds: Set<AnyHashable> = Set()
            if let content = self.content {
                for content in content {
                    if contentOriginY.isZero {
                        contentOriginY += contentTopInset
                    } else {
                        contentOriginY += contentSpacing
                    }
                    validContentIds.insert(content.id)
                    
                    let item: ComponentView<AlertComponentEnvironment>
                    var itemTransition = transition
                    if let current = self.contentItems[content.id] {
                        item = current
                    } else {
                        item = ComponentView()
                        if !transition.animation.isImmediate {
                            itemTransition = .immediate
                        }
                        self.contentItems[content.id] = item
                    }
                    
                    let itemSize = item.update(
                        transition: itemTransition,
                        component: content.component,
                        environment: { alertEnvironment },
                        containerSize: CGSize(width: alertWidth - contentSideInset * 2.0, height: availableSize.height)
                    )
                    let itemFrame = CGRect(origin: CGPoint(x: contentSideInset, y: contentOriginY), size: itemSize)
                    if let itemView = item.view {
                        if itemView.superview !== self.mainContentView {
                            self.mainContentView.addSubview(itemView)
                            item.parentState = state
                            transition.animateAlpha(view: itemView, from: 0.0, to: 1.0)
                        }
                        itemTransition.setFrame(view: itemView, frame: itemFrame)
                    }
                    contentOriginY += itemSize.height
                }
            }
            
            var removeKeys: [AnyHashable] = []
            for key in self.contentItems.keys {
                if !validContentIds.contains(key) {
                    removeKeys.append(key) 
                    if let itemView = self.contentItems[key]?.view {
                        transition.setAlpha(view: itemView, alpha: 0.0, completion: { _ in
                            itemView.removeFromSuperview()
                        })
                    }
                }
            }
            for key in removeKeys {
                self.contentItems.removeValue(forKey: key)
            }
            
            if !contentOriginY.isZero {
                alertHeight += contentOriginY
                alertHeight += contentBottomInset
            }
            
            var separatorFrames: [CGRect] = []
            var separatedCancelAction: AlertScreen.Action?
            
            if let actions = self.actions {
                let highlightBackground = actionSheetTheme.itemHighlightedBackgroundColor
                
                let primaryActions: [AlertScreen.Action]
                if isActionSheetMode, actions.count >= 2, let cancelIndex = actions.lastIndex(where: { action in
                    guard action.type == .generic else {
                        return false
                    }
                    return action.title == environment.strings.Common_Cancel || action.title == environment.strings.Common_Close
                }) {
                    separatedCancelAction = actions[cancelIndex]
                    var remaining = actions
                    remaining.remove(at: cancelIndex)
                    primaryActions = remaining
                } else {
                    primaryActions = actions
                    separatedCancelAction = nil
                }
                
                var effectiveActionLayout: ActionLayout = .horizontal
                if isActionSheetMode {
                    effectiveActionLayout = .vertical
                } else if case .vertical = component.configuration.actionAlignment {
                    effectiveActionLayout = .vertical
                } else if primaryActions.count != 2 {
                    effectiveActionLayout = .vertical
                }
                
                var actionTransitions: [AnyHashable: ComponentTransition] = [:]
                var validActionIds: Set<AnyHashable> = Set()
                for action in actions {
                    validActionIds.insert(action.id)
                    
                    let item: ComponentView<AlertComponentEnvironment>
                    var itemTransition = transition
                    if let current = self.actionItems[action.id] {
                        item = current
                    } else {
                        item = ComponentView()
                        if !transition.animation.isImmediate {
                            itemTransition = .immediate
                        }
                        self.actionItems[action.id] = item
                    }
                    actionTransitions[action.id] = itemTransition
                    
                    let isSeparatedCancel = separatedCancelAction?.id == action.id
                    let actionTheme: AlertActionComponent.Theme
                    if isActionSheetMode {
                        let foreground: UIColor
                        let secondary: UIColor
                        let font: AlertActionComponent.Theme.Font
                        switch action.type {
                        case .destructive, .defaultDestructive:
                            foreground = actionSheetTheme.destructiveActionTextColor
                            secondary = actionSheetTheme.destructiveActionTextColor.withMultipliedAlpha(0.6)
                            font = .actionSheetRegular
                        case .generic, .default:
                            foreground = actionSheetTheme.standardActionTextColor
                            secondary = actionSheetTheme.secondaryTextColor
                            font = isSeparatedCancel ? .actionSheetBold : .actionSheetRegular
                        }
                        actionTheme = AlertActionComponent.Theme(
                            background: highlightBackground,
                            foreground: foreground,
                            secondary: secondary,
                            font: font
                        )
                    } else {
                        switch action.type {
                        case .generic:
                            actionTheme = AlertActionComponent.Theme(
                                background: highlightBackground,
                                foreground: actionSheetTheme.controlAccentColor,
                                secondary: actionSheetTheme.secondaryTextColor,
                                font: .regular
                            )
                        case .default:
                            actionTheme = AlertActionComponent.Theme(
                                background: highlightBackground,
                                foreground: actionSheetTheme.controlAccentColor,
                                secondary: actionSheetTheme.secondaryTextColor,
                                font: .bold
                            )
                        case .destructive:
                            actionTheme = AlertActionComponent.Theme(
                                background: highlightBackground,
                                foreground: actionSheetTheme.destructiveActionTextColor,
                                secondary: actionSheetTheme.destructiveActionTextColor.withMultipliedAlpha(0.6),
                                font: .regular
                            )
                        case .defaultDestructive:
                            actionTheme = AlertActionComponent.Theme(
                                background: highlightBackground,
                                foreground: actionSheetTheme.destructiveActionTextColor,
                                secondary: actionSheetTheme.destructiveActionTextColor.withMultipliedAlpha(0.6),
                                font: .bold
                            )
                        }
                    }
                    
                    let itemSize = item.update(
                        transition: itemTransition,
                        component: AnyComponent(AlertActionComponent(
                            theme: actionTheme,
                            title: action.title,
                            isHighlighted: AnyHashable(action.id) == self.highlightedAction,
                            isEnabled: action.isEnabled,
                            progress: action.progress
                        )),
                        environment: { alertEnvironment },
                        containerSize: fullWidthActionSize
                    )
                    let targetHostView = isSeparatedCancel ? self.cancelContentView : self.mainContentView
                    if let itemView = item.view {
                        if itemView.superview !== targetHostView {
                            targetHostView.addSubview(itemView)
                        }
                    }
                    
                    if case .horizontal = effectiveActionLayout, itemSize.width > halfWidthActionSize.width {
                        effectiveActionLayout = .verticalReversed
                    }
                }
                self.effectiveActionLayout = effectiveActionLayout
                
                let actionsTopY = alertHeight
                if !primaryActions.isEmpty {
                    if !contentOriginY.isZero {
                        separatorFrames.append(CGRect(x: 0.0, y: actionsTopY - UIScreenPixel, width: alertWidth, height: UIScreenPixel))
                    }
                    let actionsHeight: CGFloat
                    if self.effectiveActionLayout.isVertical {
                        actionsHeight = actionHeight * CGFloat(primaryActions.count)
                    } else {
                        actionsHeight = actionHeight
                    }
                    alertHeight += actionsHeight
                }
                
                var actionOriginX: CGFloat = 0.0
                var actionOriginY: CGFloat
                switch self.effectiveActionLayout {
                case .horizontal:
                    actionOriginY = actionsTopY
                case .vertical:
                    actionOriginY = actionsTopY
                case .verticalReversed:
                    actionOriginY = alertHeight - actionHeight
                }
                for (index, action) in primaryActions.enumerated() {
                    guard let item = self.actionItems[action.id], let itemView = item.view as? AlertActionComponent.View else {
                        continue
                    }
                    let itemTransition = actionTransitions[action.id] ?? transition
                    let itemFrame: CGRect
                    switch self.effectiveActionLayout {
                    case .horizontal:
                        let width = (index == primaryActions.count - 1) ? (alertWidth - actionOriginX) : halfWidthLeft
                        itemFrame = CGRect(origin: CGPoint(x: actionOriginX, y: actionOriginY), size: CGSize(width: width, height: actionHeight))
                        if index > 0 {
                            separatorFrames.append(CGRect(x: actionOriginX - UIScreenPixel, y: actionsTopY, width: UIScreenPixel, height: actionHeight))
                        }
                        actionOriginX += width
                    case .vertical:
                        itemFrame = CGRect(origin: CGPoint(x: 0.0, y: actionOriginY), size: fullWidthActionSize)
                        if index > 0 {
                            separatorFrames.append(CGRect(x: 0.0, y: actionOriginY - UIScreenPixel, width: alertWidth, height: UIScreenPixel))
                        }
                        actionOriginY += actionHeight
                    case .verticalReversed:
                        itemFrame = CGRect(origin: CGPoint(x: 0.0, y: actionOriginY), size: fullWidthActionSize)
                        if index > 0 {
                            separatorFrames.append(CGRect(x: 0.0, y: actionOriginY + actionHeight - UIScreenPixel, width: alertWidth, height: UIScreenPixel))
                        }
                        actionOriginY -= actionHeight
                    }
                    itemView.applySize(size: itemFrame.size, transition: itemTransition)
                    itemTransition.setFrame(view: itemView, frame: itemFrame)
                    let actionId = AnyHashable(action.id)
                    itemView.accessibilityPerform = { [weak self] in
                        guard let self else {
                            return
                        }
                        self.highlightedAction = actionId
                        self.performHighlightedAction()
                        self.highlightedAction = nil
                    }
                }
                
                if let cancelAction = separatedCancelAction, let item = self.actionItems[cancelAction.id], let itemView = item.view as? AlertActionComponent.View {
                    let itemTransition = actionTransitions[cancelAction.id] ?? transition
                    let itemFrame = CGRect(origin: .zero, size: fullWidthActionSize)
                    itemView.applySize(size: itemFrame.size, transition: itemTransition)
                    itemTransition.setFrame(view: itemView, frame: itemFrame)
                    let actionId = AnyHashable(cancelAction.id)
                    itemView.accessibilityPerform = { [weak self] in
                        guard let self else {
                            return
                        }
                        self.highlightedAction = actionId
                        self.performHighlightedAction()
                        self.highlightedAction = nil
                    }
                }
                
                var removeActionIds: [AnyHashable] = []
                for (id, item) in self.actionItems {
                    if !validActionIds.contains(id) {
                        removeActionIds.append(id)
                        if let itemView = item.view {
                            if !transition.animation.isImmediate {
                                itemView.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.2, removeOnCompletion: false, completion: { _ in
                                    itemView.removeFromSuperview()
                                })
                            } else {
                                itemView.removeFromSuperview()
                            }
                        }
                    }
                }
                for id in removeActionIds {
                    self.actionItems.removeValue(forKey: id)
                }
            }
            
            while self.separatorLayers.count < separatorFrames.count {
                let layer = SimpleLayer()
                self.mainCardView.layer.addSublayer(layer)
                self.separatorLayers.append(layer)
            }
            while self.separatorLayers.count > separatorFrames.count {
                self.separatorLayers.removeLast().removeFromSuperlayer()
            }
            let separatorColor = actionSheetTheme.itemHighlightedBackgroundColor.cgColor
            for (index, frame) in separatorFrames.enumerated() {
                let layer = self.separatorLayers[index]
                layer.backgroundColor = separatorColor
                transition.setFrame(layer: layer, frame: frame)
            }
            
            let bounds = CGRect(origin: .zero, size: availableSize)
            transition.setFrame(view: self.dimView, frame: bounds)
            
            let mainCardSize = CGSize(width: alertWidth, height: alertHeight)
            let mainCardFrame = CGRect(origin: .zero, size: mainCardSize)
            transition.setFrame(view: self.mainCardView, frame: mainCardFrame)
            transition.setFrame(view: self.mainBlurView, frame: mainCardFrame)
            transition.setFrame(view: self.mainTintView, frame: mainCardFrame)
            transition.setFrame(view: self.mainContentView, frame: mainCardFrame)
            
            if isActionSheetMode {
                let groupSpacing: CGFloat = 8.0
                let cancelHeight: CGFloat = separatedCancelAction != nil ? actionHeight : 0.0
                let totalHeight = alertHeight + (separatedCancelAction != nil ? (groupSpacing + cancelHeight) : 0.0)
                if separatedCancelAction != nil {
                    self.cancelCardView.isHidden = false
                    let cancelCardFrame = CGRect(x: 0.0, y: alertHeight + groupSpacing, width: alertWidth, height: cancelHeight)
                    let cancelLocalBounds = CGRect(origin: .zero, size: cancelCardFrame.size)
                    transition.setFrame(view: self.cancelCardView, frame: cancelCardFrame)
                    transition.setFrame(view: self.cancelBlurView, frame: cancelLocalBounds)
                    transition.setFrame(view: self.cancelTintView, frame: cancelLocalBounds)
                    transition.setFrame(view: self.cancelContentView, frame: cancelLocalBounds)
                } else {
                    self.cancelCardView.isHidden = true
                }
                
                var bottomInset = max(10.0, environment.safeInsets.bottom)
                if !environment.safeInsets.bottom.isZero {
                    bottomInset = max(10.0, environment.safeInsets.bottom - 2.0)
                }
                if component.configuration.allowInputInset, environment.inputHeight > 0.0 {
                    bottomInset = environment.inputHeight + 10.0
                }
                let sheetX = floorToScreenPixels((availableSize.width - alertWidth) / 2.0)
                let sheetY = max(environment.statusBarHeight + 10.0, availableSize.height - bottomInset - totalHeight)
                self.currentSheetTravelDistance = totalHeight + bottomInset
                transition.setFrame(view: self.sheetContainerView, frame: CGRect(x: sheetX, y: sheetY, width: alertWidth, height: totalHeight))
            } else {
                self.cancelCardView.isHidden = true
                var availableHeight = availableSize.height
                availableHeight -= environment.statusBarHeight
                if component.configuration.allowInputInset, environment.inputHeight > 0.0 {
                    availableHeight -= environment.inputHeight
                }
                let alertY = environment.statusBarHeight + floorToScreenPixels((availableHeight - alertHeight) / 2.0)
                let sideInsets = centeredAlertSideInsets(alertWidth: alertWidth, alertMinY: alertY, alertMaxY: alertY + alertHeight, containerSize: availableSize, safeInsets: environment.safeInsets, reservedCorners: environment.reservedCorners)
                let alertX = sideInsets.left + floorToScreenPixels((availableSize.width - sideInsets.left - sideInsets.right - alertWidth) / 2.0)
                transition.setFrame(view: self.sheetContainerView, frame: CGRect(x: alertX, y: alertY, width: alertWidth, height: alertHeight))
            }
            
            return availableSize
        }
    }
    
    func makeView() -> View {
        return View(frame: CGRect())
    }
    
    func update(view: View, availableSize: CGSize, state: EmptyComponentState, environment: Environment<ViewControllerComponentContainer.Environment>, transition: ComponentTransition) -> CGSize {
        return view.update(component: self, availableSize: availableSize, state: state, environment: environment, transition: transition)
    }
}

open class AlertScreen: ViewControllerComponentContainer, KeyShortcutResponder {
    public enum ActionAligmnent: Equatable {
        case `default`
        case vertical
    }
    
    public struct Configuration: Equatable {
        let actionAlignment: ActionAligmnent
        let dismissOnOutsideTap: Bool
        let allowInputInset: Bool
        
        public init(
            actionAlignment: ActionAligmnent = .default,
            dismissOnOutsideTap: Bool = true,
            allowInputInset: Bool = false
        ) {
            self.actionAlignment = actionAlignment
            self.dismissOnOutsideTap = dismissOnOutsideTap
            self.allowInputInset = allowInputInset
        }
    }
    
    public struct Action: Equatable {
        public enum ActionType: Equatable {
            case generic
            case `default`
            case destructive
            case defaultDestructive
        }
        public let title: String
        public let type: ActionType
        public let action: () -> Void
        public let autoDismiss: Bool
        public let isEnabled: Signal<Bool, NoError>
        public let progress: Signal<Bool, NoError>
        
        public init(
            id: AnyHashable? = nil,
            title: String,
            type: ActionType = .generic,
            action: @escaping () -> Void = {},
            autoDismiss: Bool = true,
            isEnabled: Signal<Bool, NoError> = .single(true),
            progress: Signal<Bool, NoError> = .single(false)
        ) {
            self.type = type
            self.title = title
            self.action = action
            self.autoDismiss = autoDismiss
            self.isEnabled = isEnabled
            self.progress = progress
            
            if let id {
                self.id = id
            } else {
                self.id = title
            }
        }
        
        public static func ==(lhs: Action, rhs: Action) -> Bool {
            if lhs.title != rhs.title {
                return false
            }
            if lhs.type != rhs.type {
                return false
            }
            if lhs.autoDismiss != rhs.autoDismiss {
                return false
            }
            return true
        }
        
        fileprivate let id: AnyHashable
    }
    
    private var processedDidAppear: Bool = false
    private var processedDidDisappear: Bool = false
    
    private let readyValue = Promise<Bool>(true)
    override public var ready: Promise<Bool> {
        return self.readyValue
    }
    
    public var dismissed: ((Bool) -> Void)?
    
    public init(
        configuration: Configuration = Configuration(),
        contentSignal: Signal<[AnyComponentWithIdentity<AlertComponentEnvironment>], NoError>,
        actionsSignal: Signal<[Action], NoError>,
        updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)
    ) {
        let componentReady = Promise<Bool>()
        
        super.init(
            component: AlertScreenComponent(
                configuration: configuration,
                content: contentSignal,
                actions: actionsSignal,
                ready: componentReady
            ),
            navigationBarAppearance: .none,
            statusBarStyle: .ignore,
            presentationMode: .default,
            updatedPresentationData: updatedPresentationData
        )
        self.navigationPresentation = .flatModal
        // VoiceOver reads only the alert while it shows, as UIKit does for an alert (the screens under it are hidden).
        self.blocksBackgroundWhenInOverlay = true
        
        //self.readyValue.set(componentReady.get() |> timeout(1.0, queue: .mainQueue(), alternate: .single(true)))
    }
    
    public convenience init(
        configuration: Configuration = Configuration(),
        content: [AnyComponentWithIdentity<AlertComponentEnvironment>],
        actions: [Action],
        updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)
    ) {
        self.init(
            configuration: configuration,
            contentSignal: .single(content),
            actionsSignal: .single(actions),
            updatedPresentationData: updatedPresentationData
        )
    }
    
    public convenience init(
        context: AccountContext,
        configuration: Configuration = Configuration(),
        content: [AnyComponentWithIdentity<AlertComponentEnvironment>],
        actions: [Action]
    ) {
        self.init(
            sharedContext: context.sharedContext,
            configuration: configuration,
            content: content,
            actions: actions,
        )
    }
    
    public convenience init(
        sharedContext: SharedAccountContext,
        configuration: Configuration = Configuration(),
        content: [AnyComponentWithIdentity<AlertComponentEnvironment>],
        actions: [Action]
    ) {
        let presentationData = sharedContext.currentPresentationData.with { $0 }
        let updatedPresentationDataSignal = sharedContext.presentationData
        self.init(
            configuration: configuration,
            content: content,
            actions: actions,
            updatedPresentationData: (initial: presentationData, signal: updatedPresentationDataSignal)
        )
    }
    
    public convenience init(
        configuration: Configuration = Configuration(),
        title: String? = nil,
        text: String,
        textAction: @escaping ([NSAttributedString.Key: Any]) -> Void = { _ in },
        actions: [Action],
        updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)
    ) {
        var content: [AnyComponentWithIdentity<AlertComponentEnvironment>] = []
        if let title {
            content.append(AnyComponentWithIdentity(
                id: "title",
                component: AnyComponent(
                    AlertTitleComponent(title: title)
                )
            ))
        }
        if !text.isEmpty {
            content.append(AnyComponentWithIdentity(
                id: "text",
                component: AnyComponent(
                    AlertTextComponent(content: .plain(text), action: textAction)
                )
            ))
        }
        
        if content.isEmpty {
            content.append(AnyComponentWithIdentity(
                id: "text",
                component: AnyComponent(
                    AlertTextComponent(content: .plain(" "), action: textAction)
                )
            ))
        }
        
        self.init(
            configuration: configuration,
            content: content,
            actions: actions,
            updatedPresentationData: updatedPresentationData
        )
    }
    
    public convenience init(
        context: AccountContext,
        configuration: Configuration = Configuration(),
        title: String? = nil,
        text: String,
        actions: [Action]
    ) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let updatedPresentationDataSignal = context.sharedContext.presentationData
        self.init(
            configuration: configuration,
            title: title,
            text: text,
            actions: actions,
            updatedPresentationData: (initial: presentationData, signal: updatedPresentationDataSignal)
        )
    }
    
    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
    }
    
    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        if !self.processedDidAppear {
            self.processedDidAppear = true
            if let componentView = self.node.hostView.componentView as? AlertScreenComponent.View {
                componentView.animateIn()
            }
        }
    }
    
    private func superDismiss() {
        super.dismiss()
    }
    
    override open func dismiss(completion: (() -> Void)? = nil) {
        if !self.processedDidDisappear {
            self.processedDidDisappear = true
            
            self.view.window?.endEditing(true)
            
            if let componentView = self.node.hostView.componentView as? AlertScreenComponent.View {
                let dismissedByTapOutside = componentView.dismissedByTapOutside
                componentView.animateOut(completion: { [weak self] in
                    if let self {
                        self.dismissed?(dismissedByTapOutside)
                        self.superDismiss()
                    }
                    completion?()
                })
            } else {
                super.dismiss(completion: completion)
            }
        }
    }
    
    public var keyShortcuts: [KeyShortcut] {
        return [
            KeyShortcut(
                input: UIKeyCommand.inputEscape,
                modifiers: [],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.escape)
                    }
                }
            ),
            KeyShortcut(
                input: "W",
                modifiers: [.command],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.escape)
                    }
                }
            ),
            KeyShortcut(
                input: "\r",
                modifiers: [],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.enter)
                    }
                }
            ),
            KeyShortcut(
                input: UIKeyCommand.inputUpArrow,
                modifiers: [],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.up)
                    }
                }
            ),
            KeyShortcut(
                input: UIKeyCommand.inputDownArrow,
                modifiers: [],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.down)
                    }
                }
            ),
            KeyShortcut(
                input: UIKeyCommand.inputLeftArrow,
                modifiers: [],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.left)
                    }
                }
            ),
            KeyShortcut(
                input: UIKeyCommand.inputRightArrow,
                modifiers: [],
                action: { [weak self] in
                    if let componentView = self?.node.hostView.componentView as? AlertScreenComponent.View {
                        componentView.handleKeyCommand(.right)
                    }
                }
            )
        ]
    }
}

public final class ActionSelectionGestureRecognizer: UIGestureRecognizer {
    private var initialLocation: CGPoint?
    private var currentLocation: CGPoint?
    
    public override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
    }
    
    public override func reset() {
        super.reset()
        
        self.initialLocation = nil
    }
    
    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        
        if self.initialLocation == nil {
            self.initialLocation = touches.first?.location(in: self.view)
        }
        self.currentLocation = self.initialLocation
        
        self.state = .began
    }
    
    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        
        self.state = .ended
    }
    
    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        
        self.state = .cancelled
    }
    
    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        
        self.currentLocation = touches.first?.location(in: self.view)
        
        self.state = .changed
    }
    
    public func translation(in: UIView?) -> CGPoint {
        if let initialLocation = self.initialLocation, let currentLocation = self.currentLocation {
            return CGPoint(x: currentLocation.x - initialLocation.x, y: currentLocation.y - initialLocation.y)
        }
        return CGPoint()
    }
}

/// The rule for dismissing an alert without choosing one of its actions (outside tap, Escape key, VoiceOver escape).
enum AlertOutsideDismissal {
    static func perform(configuration: AlertScreen.Configuration, markDismissedByOutsideTap: () -> Void, dismiss: () -> Void) -> Bool {
        guard configuration.dismissOnOutsideTap else {
            return false
        }
        markDismissedByOutsideTap()
        dismiss()
        return true
    }
}
