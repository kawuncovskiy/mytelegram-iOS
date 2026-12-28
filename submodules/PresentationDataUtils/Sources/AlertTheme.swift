import Foundation
import Display
import AlertUI
import AccountContext
import SwiftSignalKit
import TelegramPresentationData
import AlertComponent

public func textAlertController(
    context: AccountContext,
    updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)? = nil,
    forceTheme: PresentationTheme? = nil,
    title: String?,
    text: String,
    actions: [TextAlertAction],
    actionLayout: TextAlertContentActionLayout = .horizontal,
    allowInputInset: Bool = true,
    parseMarkdown: Bool = false,
    dismissOnOutsideTap: Bool = true,
    linkAction: (([NSAttributedString.Key: Any], Int) -> Void)? = nil
) -> ViewController {
    return textAlertController(sharedContext: context.sharedContext, updatedPresentationData: updatedPresentationData, forceTheme: forceTheme, title: title, text: text, actions: actions, actionLayout: actionLayout, allowInputInset: allowInputInset, parseMarkdown: parseMarkdown, dismissOnOutsideTap: dismissOnOutsideTap, linkAction: linkAction)
}

public func textAlertController(
    sharedContext: SharedAccountContext,
    updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)? = nil,
    forceTheme: PresentationTheme? = nil,
    title: String?,
    text: String,
    actions: [TextAlertAction],
    actionLayout: TextAlertContentActionLayout = .horizontal,
    allowInputInset: Bool = true,
    parseMarkdown: Bool = false,
    dismissOnOutsideTap: Bool = true,
    linkAction: (([NSAttributedString.Key: Any], Int) -> Void)? = nil
) -> ViewController {
    var presentationData = updatedPresentationData?.initial ?? sharedContext.currentPresentationData.with { $0 }
    if let forceTheme {
        presentationData = presentationData.withUpdated(theme: forceTheme)
    }
    let updatedPresentationDataSignal = (updatedPresentationData?.signal ?? sharedContext.presentationData) |> map {
        presentationData in
        var presentationData = presentationData
        if let forceTheme = forceTheme {
            presentationData = presentationData.withUpdated(theme: forceTheme)
        }
        return presentationData
    }
    
    let alertTheme = AlertControllerTheme(presentationData: presentationData)
    let alertThemeSignal = updatedPresentationDataSignal |> map { presentationData in
        return AlertControllerTheme(presentationData: presentationData)
    }
    return AlertUI.textAlertController(
        alertContext: AlertControllerContext(theme: alertTheme, themeSignal: alertThemeSignal),
        title: title,
        text: text,
        actions: actions,
        actionLayout: actionLayout,
        allowInputInset: allowInputInset,
        parseMarkdown: parseMarkdown,
        dismissOnOutsideTap: dismissOnOutsideTap,
        linkAction: linkAction
    )
}

public func richTextAlertController(
    context: AccountContext,
    title: NSAttributedString?,
    text: NSAttributedString,
    actions: [TextAlertAction],
    actionLayout: TextAlertContentActionLayout = .horizontal,
    allowInputInset: Bool = true,
    dismissAutomatically: Bool = true
) -> AlertController {
    return richTextAlertController(alertContext: AlertControllerContext(theme: AlertControllerTheme(presentationData: context.sharedContext.currentPresentationData.with { $0 }), themeSignal: context.sharedContext.presentationData |> map { presentationData in AlertControllerTheme(presentationData: presentationData) }), title: title, text: text, actions: actions, actionLayout: actionLayout, allowInputInset: allowInputInset, dismissAutomatically: dismissAutomatically)
}

public func textWithEntitiesAlertController(
    context: AccountContext,
    title: NSAttributedString?,
    text: NSAttributedString,
    actions: [TextAlertAction],
    actionLayout: TextAlertContentActionLayout = .horizontal,
    allowInputInset: Bool = true,
    dismissAutomatically: Bool = true
) -> AlertController {
    return textWithEntitiesAlertController(
        alertContext: AlertControllerContext(
            theme: AlertControllerTheme(presentationData: context.sharedContext.currentPresentationData.with { $0 }),
            themeSignal: context.sharedContext.presentationData |> map { presentationData in AlertControllerTheme(presentationData: presentationData) }
        ),
        title: title,
        text: text,
        actions: actions,
        actionLayout: actionLayout,
        allowInputInset: allowInputInset,
        dismissAutomatically: dismissAutomatically
    )
}

