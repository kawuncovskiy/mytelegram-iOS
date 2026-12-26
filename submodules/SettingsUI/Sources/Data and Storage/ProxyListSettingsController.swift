import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import MtProtoKit
import ItemListUI
import PresentationDataUtils
import AccountContext
import ShareController
import UrlEscaping

private final class ProxySettingsControllerArguments {
    let updateServerHost: (String) -> Void
    let updateServerPort: (String) -> Void
    let shiftServerOctet: (Int) -> Void
    let applyServerAddress: () -> Void
    let toggleEnabled: (Bool) -> Void
    let addNewServer: () -> Void
    let activateServer: (ProxyServerSettings) -> Void
    let editServer: (ProxyServerSettings) -> Void
    let removeServer: (ProxyServerSettings) -> Void
    let setServerWithRevealedOptions: (ProxyServerSettings?, ProxyServerSettings?) -> Void
    let toggleUseForCalls: (Bool) -> Void
    let shareProxyList: () -> Void
    
    init(updateServerHost: @escaping (String) -> Void, updateServerPort: @escaping (String) -> Void, shiftServerOctet: @escaping (Int) -> Void, applyServerAddress: @escaping () -> Void, toggleEnabled: @escaping (Bool) -> Void, addNewServer: @escaping () -> Void, activateServer: @escaping (ProxyServerSettings) -> Void, editServer: @escaping (ProxyServerSettings) -> Void, removeServer: @escaping (ProxyServerSettings) -> Void, setServerWithRevealedOptions: @escaping (ProxyServerSettings?, ProxyServerSettings?) -> Void, toggleUseForCalls: @escaping (Bool) -> Void, shareProxyList: @escaping () -> Void) {
        self.updateServerHost = updateServerHost
        self.updateServerPort = updateServerPort
        self.shiftServerOctet = shiftServerOctet
        self.applyServerAddress = applyServerAddress
        self.toggleEnabled = toggleEnabled
        self.addNewServer = addNewServer
        self.activateServer = activateServer
        self.editServer = editServer
        self.removeServer = removeServer
        self.setServerWithRevealedOptions = setServerWithRevealedOptions
        self.toggleUseForCalls = toggleUseForCalls
        self.shareProxyList = shareProxyList
    }
}

private enum ProxySettingsControllerSection: Int32 {
    case serverAddress
    case enabled
    case servers
    case share
    case calls
}

private enum ProxyServerAvailabilityStatus: Equatable {
    case checking
    case notAvailable
    case available(Int32)
}

private struct DisplayProxyServerStatus: Equatable {
    let activity: Bool
    let text: String
    let textActive: Bool
}

private enum ProxySettingsControllerEntryId: Equatable, Hashable {
    case index(Int)
    case server(String, Int32, ProxyServerConnection)
}

public enum ProxySettingsEntryTag: ItemListItemTag, Equatable {
    case edit
    case useProxy
    case shareList
    case useForCalls
    
    public func isEqual(to other: ItemListItemTag) -> Bool {
        if let other = other as? ProxySettingsEntryTag, self == other {
            return true
        } else {
            return false
        }
    }
}

private enum ProxySettingsControllerEntry: ItemListNodeEntry {
    case serverAddressHeader(PresentationTheme, String)
    case serverAddressHost(PresentationTheme, String, String, String)
    case serverAddressPort(PresentationTheme, String, String, String)
    case serverAddressPrevIp(PresentationTheme, String)
    case serverAddressNextIp(PresentationTheme, String)
    case serverAddressApply(PresentationTheme, String, Bool)
    case serverAddressInfo(PresentationTheme, String)
    case enabled(PresentationTheme, String, Bool, Bool)
    case serversHeader(PresentationTheme, String)
    case addServer(PresentationTheme, String, Bool)
    case server(Int, PresentationTheme, PresentationStrings, ProxyServerSettings, Bool, DisplayProxyServerStatus, ProxySettingsServerItemEditing, Bool)
    case shareProxyList(PresentationTheme, String)
    case useForCalls(PresentationTheme, String, Bool)
    case useForCallsInfo(PresentationTheme, String)
    
    var section: ItemListSectionId {
        switch self {
            case .serverAddressHeader, .serverAddressHost, .serverAddressPort, .serverAddressPrevIp, .serverAddressNextIp, .serverAddressApply, .serverAddressInfo:
                return ProxySettingsControllerSection.serverAddress.rawValue
            case .enabled:
                return ProxySettingsControllerSection.enabled.rawValue
            case .serversHeader, .addServer, .server:
                return ProxySettingsControllerSection.servers.rawValue
            case .shareProxyList:
                return ProxySettingsControllerSection.share.rawValue
            case .useForCalls, .useForCallsInfo:
                return ProxySettingsControllerSection.calls.rawValue
        }
    }
    
    var stableId: ProxySettingsControllerEntryId {
        switch self {
            case .serverAddressHeader:
                return .index(-10)
            case .serverAddressHost:
                return .index(-9)
            case .serverAddressPort:
                return .index(-8)
            case .serverAddressPrevIp:
                return .index(-7)
            case .serverAddressNextIp:
                return .index(-6)
            case .serverAddressApply:
                return .index(-5)
            case .serverAddressInfo:
                return .index(-4)
            case .enabled:
                return .index(0)
            case .serversHeader:
                return .index(1)
            case .addServer:
                return .index(2)
            case let .server(_, _, _, settings, _, _, _, _):
                return .server(settings.host, settings.port, settings.connection)
            case .shareProxyList:
                return .index(3)
            case .useForCalls:
                return .index(4)
            case .useForCallsInfo:
                return .index(5)
        }
    }
    
    static func ==(lhs: ProxySettingsControllerEntry, rhs: ProxySettingsControllerEntry) -> Bool {
        switch lhs {
            case let .serverAddressHeader(lhsTheme, lhsText):
                if case let .serverAddressHeader(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .serverAddressHost(lhsTheme, lhsTitle, lhsPlaceholder, lhsText):
                if case let .serverAddressHost(rhsTheme, rhsTitle, rhsPlaceholder, rhsText) = rhs, lhsTheme === rhsTheme, lhsTitle == rhsTitle, lhsPlaceholder == rhsPlaceholder, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .serverAddressPort(lhsTheme, lhsTitle, lhsPlaceholder, lhsText):
                if case let .serverAddressPort(rhsTheme, rhsTitle, rhsPlaceholder, rhsText) = rhs, lhsTheme === rhsTheme, lhsTitle == rhsTitle, lhsPlaceholder == rhsPlaceholder, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .serverAddressPrevIp(lhsTheme, lhsText):
                if case let .serverAddressPrevIp(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .serverAddressNextIp(lhsTheme, lhsText):
                if case let .serverAddressNextIp(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .serverAddressApply(lhsTheme, lhsText, lhsEnabled):
                if case let .serverAddressApply(rhsTheme, rhsText, rhsEnabled) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsEnabled == rhsEnabled {
                    return true
                } else {
                    return false
                }
            case let .serverAddressInfo(lhsTheme, lhsText):
                if case let .serverAddressInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .enabled(lhsTheme, lhsText, lhsValue, lhsCreatesNew):
                if case let .enabled(rhsTheme, rhsText, rhsValue, rhsCreatesNew) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue, lhsCreatesNew == rhsCreatesNew {
                    return true
                } else {
                    return false
                }
            case let .serversHeader(lhsTheme, lhsText):
                if case let .serversHeader(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .addServer(lhsTheme, lhsText, lhsEditing):
                if case let .addServer(rhsTheme, rhsText, rhsEditing) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsEditing == rhsEditing {
                    return true
                } else {
                    return false
                }
            case let .server(lhsIndex, lhsTheme, lhsStrings, lhsSettings, lhsActive, lhsStatus, lhsEditing, lhsEnabled):
                if case let .server(rhsIndex, rhsTheme, rhsStrings, rhsSettings, rhsActive, rhsStatus, rhsEditing, rhsEnabled) = rhs, lhsIndex == rhsIndex, lhsTheme === rhsTheme, lhsStrings === rhsStrings, lhsSettings == rhsSettings, lhsActive == rhsActive, lhsStatus == rhsStatus, lhsEditing == rhsEditing, lhsEnabled == rhsEnabled {
                    return true
                } else {
                    return false
                }
            case let .shareProxyList(lhsTheme, lhsText):
                if case let .shareProxyList(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
            case let .useForCalls(lhsTheme, lhsText, lhsValue):
                if case let .useForCalls(rhsTheme, rhsText, rhsValue) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue {
                    return true
                } else {
                    return false
                }
            case let .useForCallsInfo(lhsTheme, lhsText):
                if case let .useForCallsInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                    return true
                } else {
                    return false
                }
        }
    }
    
    private var sortOrder: (Int32, Int) {
        switch self {
            case .serverAddressHeader:
                return (0, 0)
            case .serverAddressHost:
                return (0, 1)
            case .serverAddressPort:
                return (0, 2)
            case .serverAddressPrevIp:
                return (0, 3)
            case .serverAddressNextIp:
                return (0, 4)
            case .serverAddressApply:
                return (0, 5)
            case .serverAddressInfo:
                return (0, 6)
            case .enabled:
                return (1, 0)
            case .serversHeader:
                return (2, 0)
            case .addServer:
                return (2, 1)
            case let .server(index, _, _, _, _, _, _, _):
                return (2, 2 + index)
            case .shareProxyList:
                return (3, 0)
            case .useForCalls:
                return (4, 0)
            case .useForCallsInfo:
                return (4, 1)
        }
    }
    
    static func <(lhs: ProxySettingsControllerEntry, rhs: ProxySettingsControllerEntry) -> Bool {
        let l = lhs.sortOrder
        let r = rhs.sortOrder
        if l.0 != r.0 {
            return l.0 < r.0
        }
        return l.1 < r.1
    }
    
    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! ProxySettingsControllerArguments
        switch self {
            case let .serverAddressHeader(_, text):
                return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
            case let .serverAddressHost(theme, title, placeholder, text):
                return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: theme.list.itemPrimaryTextColor), text: text, placeholder: placeholder, type: .regular(capitalization: false, autocorrection: false), returnKeyType: .done, spacing: 12.0, clearType: .onFocus, sectionId: self.section, textUpdated: { value in
                    arguments.updateServerHost(value)
                }, action: {
                    arguments.applyServerAddress()
                })
            case let .serverAddressPort(theme, title, placeholder, text):
                return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: theme.list.itemPrimaryTextColor), text: text, placeholder: placeholder, type: .number, returnKeyType: .done, spacing: 12.0, sectionId: self.section, textUpdated: { value in
                    arguments.updateServerPort(value)
                }, action: {
                    arguments.applyServerAddress()
                })
            case let .serverAddressPrevIp(_, text):
                return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                    arguments.shiftServerOctet(-1)
                })
            case let .serverAddressNextIp(_, text):
                return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                    arguments.shiftServerOctet(1)
                })
            case let .serverAddressApply(_, text, enabled):
                return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: enabled ? .generic : .disabled, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                    arguments.applyServerAddress()
                })
            case let .serverAddressInfo(_, text):
                return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
            case let .enabled(_, text, value, createsNew):
                return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, enableInteractiveChanges: !createsNew, enabled: true, sectionId: self.section, style: .blocks, updated: { value in
                    if createsNew {
                        arguments.addNewServer()
                    } else {
                        arguments.toggleEnabled(value)
                    }
                }, tag: ProxySettingsEntryTag.useProxy)
            case let .serversHeader(_, text):
                return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
            case let .addServer(_, text, _):
                return ProxySettingsActionItem(presentationData: presentationData, systemStyle: .glass, title: text, icon: .add, sectionId: self.section, editing: false, action: {
                    arguments.addNewServer()
                })
            case let .server(_, theme, strings, settings, active, status, editing, enabled):
                return ProxySettingsServerItem(theme: theme, strings: strings, systemStyle: .glass, server: settings, activity: status.activity, active: active, color: enabled ? .accent : .secondary, label: status.text, labelAccent: status.textActive, editing: editing, sectionId: self.section, action: {
                    arguments.activateServer(settings)
                }, infoAction: {
                    arguments.editServer(settings)
                }, setServerWithRevealedOptions: { lhs, rhs in
                    arguments.setServerWithRevealedOptions(lhs, rhs)
                }, removeServer: { _ in
                    arguments.removeServer(settings)
                })
            case let .shareProxyList(_, text):
                return ProxySettingsActionItem(presentationData: presentationData, systemStyle: .glass, title: text, sectionId: self.section, editing: false, action: {
                    arguments.shareProxyList()
                }, tag: ProxySettingsEntryTag.shareList)
            case let .useForCalls(_, text, value):
                return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, enableInteractiveChanges: true, enabled: true, sectionId: self.section, style: .blocks, updated: { value in
                    arguments.toggleUseForCalls(value)
                }, tag: ProxySettingsEntryTag.useForCalls)
            case let .useForCallsInfo(_, text):
                return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func proxySettingsControllerEntries(theme: PresentationTheme, strings: PresentationStrings, state: ProxySettingsControllerState, activeServerAddress: CustomServerAddress, proxySettings: ProxySettings, statuses: [ProxyServerSettings: ProxyServerStatus], connectionStatus: ConnectionStatus) -> [ProxySettingsControllerEntry] {
    var entries: [ProxySettingsControllerEntry] = []

    let isRussian = isRussianLanguageCode(strings.primaryComponent.languageCode)
    let normalizedDraftHost = CustomServerAddress.normalizedHost(state.serverHost)
    let validDraftPort = Int32(state.serverPort.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { ($0 > 0 && $0 <= 65535) ? $0 : nil }
    let draftPort = validDraftPort ?? activeServerAddress.port
    let draftAddress = CustomServerAddress(host: normalizedDraftHost, port: draftPort)
    let isApplyEnabled = !normalizedDraftHost.isEmpty && validDraftPort != nil

    entries.append(.serverAddressHeader(theme, isRussian ? "СЕРВЕР ПОДКЛЮЧЕНИЯ" : "SERVER ADDRESS"))
    entries.append(.serverAddressHost(theme, "IP", CustomServerAddress.defaultHost, state.serverHost))
    entries.append(.serverAddressPort(theme, isRussian ? "Порт" : "Port", "\(CustomServerAddress.defaultPort)", state.serverPort))

    if let prevIp = draftAddress.shiftedLastOctet(by: -1) {
        entries.append(.serverAddressPrevIp(theme, "−1  →  \(prevIp.host)"))
    }
    if let nextIp = draftAddress.shiftedLastOctet(by: 1) {
        entries.append(.serverAddressNextIp(theme, "+1  →  \(nextIp.host)"))
    }

    let applyTitle: String
    if isApplyEnabled {
        if draftAddress == activeServerAddress {
            applyTitle = isRussian ? "Переподключиться к \(draftAddress.host):\(draftAddress.port)" : "Reconnect to \(draftAddress.host):\(draftAddress.port)"
        } else {
            applyTitle = isRussian ? "Подключиться к \(draftAddress.host):\(draftAddress.port)" : "Connect to \(draftAddress.host):\(draftAddress.port)"
        }
    } else {
        applyTitle = isRussian ? "Применить IP и порт" : "Apply IP & Port"
    }
    entries.append(.serverAddressApply(theme, applyTitle, isApplyEnabled))

    let connectionStatusText: String
    switch connectionStatus {
        case .waitingForNetwork:
            connectionStatusText = isRussian ? "ожидание сети" : "waiting for network"
        case .connecting:
            connectionStatusText = isRussian ? "подключение..." : "connecting..."
        case .updating:
            connectionStatusText = isRussian ? "обновление..." : "updating..."
        case .online:
            connectionStatusText = isRussian ? "подключено" : "connected"
    }
    let serverInfoText: String
    if isRussian {
        serverInfoText = "Текущий сервер: \(activeServerAddress.host):\(activeServerAddress.port) (\(connectionStatusText)).\nМеняйте последнюю цифру кнопками −1 / +1 или введите любой IP вручную."
    } else {
        serverInfoText = "Current server: \(activeServerAddress.host):\(activeServerAddress.port) (\(connectionStatusText)).\nUse −1 / +1 to change the last IP digit or enter any IP manually."
    }
    entries.append(.serverAddressInfo(theme, serverInfoText))

    entries.append(.enabled(theme, strings.ChatSettings_ConnectionType_UseProxy, proxySettings.enabled, proxySettings.servers.isEmpty))
    entries.append(.serversHeader(theme, strings.SocksProxySetup_SavedProxies))
    entries.append(.addServer(theme, strings.SocksProxySetup_AddProxy, state.editing))
    var index = 0
    var existingServers = Set<ProxyServerSettings>()
    for server in proxySettings.servers {
        if !existingServers.insert(server).inserted {
            continue
        }
        let status: ProxyServerStatus = statuses[server] ?? .checking
        let displayStatus: DisplayProxyServerStatus
        if proxySettings.enabled && server == proxySettings.activeServer {
            switch connectionStatus {
                case .waitingForNetwork:
                    displayStatus = DisplayProxyServerStatus(activity: true, text: strings.State_WaitingForNetwork.lowercased(), textActive: false)
                case .connecting, .updating:
                    displayStatus = DisplayProxyServerStatus(activity: true, text: strings.SocksProxySetup_ProxyStatusConnecting, textActive: false)
                case .online:
                    var text = strings.SocksProxySetup_ProxyStatusConnected
                    if case let .available(rtt) = status {
                        let pingTime: Int = Int(rtt * 1000.0)
                        text = text + ", \(strings.SocksProxySetup_ProxyStatusPing("\(pingTime)").string)"
                    }
                    displayStatus = DisplayProxyServerStatus(activity: false, text: text, textActive: true)
            }
        } else if case .web = server.connection {
            // ProxyServersStatuses never pings WEB servers, so consulting `status` here
            // would leave the row reading "checking..." forever. Composed the same way as the
            // active row below, which appends its ping to the type the same way.
            displayStatus = DisplayProxyServerStatus(activity: false, text: "\(strings.SocksProxySetup_ProxyWeb), \(strings.SocksProxySetup_ProxyStatusNotTested)", textActive: false)
        } else {
            var text: String
            switch server.connection {
                case .socks5:
                    text = strings.ChatSettings_ConnectionType_UseSocks5
                case .mtp:
                    text = strings.SocksProxySetup_ProxyTelegram
                case .web:
                    // Unreachable - the branch above catches every WEB server - but naming it
                    // MTProto here would be wrong if that ordering ever changed.
                    text = strings.SocksProxySetup_ProxyWeb
            }
            switch status {
                case .notAvailable:
                    text = text + ", " + strings.SocksProxySetup_ProxyStatusUnavailable
                    displayStatus = DisplayProxyServerStatus(activity: false, text: text, textActive: false)
                case .checking:
                    text = text + ", " + strings.SocksProxySetup_ProxyStatusChecking
                    displayStatus = DisplayProxyServerStatus(activity: false, text: text, textActive: false)
                case let .available(rtt):
                    let pingTime: Int = Int(rtt * 1000.0)
                    text = text + ", \(strings.SocksProxySetup_ProxyStatusPing("\(pingTime)").string)"
                    displayStatus = DisplayProxyServerStatus(activity: false, text: text, textActive: false)
            }
        }
        entries.append(.server(index, theme, strings, server, server == proxySettings.activeServer, displayStatus, ProxySettingsServerItemEditing(editable: true, editing: state.editing, revealed: state.revealedServer == server), proxySettings.enabled))
        index += 1
    }
    if !existingServers.isEmpty {
        entries.append(.shareProxyList(theme, strings.SocksProxySetup_ShareProxyList))
    }
    
    if let activeServer = proxySettings.activeServer, case .socks5 = activeServer.connection {
        entries.append(.useForCalls(theme, strings.SocksProxySetup_UseForCalls, proxySettings.useForCalls))
        entries.append(.useForCallsInfo(theme, strings.SocksProxySetup_UseForCallsHelp))
    }
    
    return entries
}

private struct ProxySettingsControllerState: Equatable {
    var editing: Bool = false
    var revealedServer: ProxyServerSettings? = nil
    var serverHost: String = CustomServerAddressStore.current.host
    var serverPort: String = "\(CustomServerAddressStore.current.port)"
}

public enum ProxySettingsControllerMode {
    case `default`
    case modal
}

public func proxySettingsController(context: AccountContext, mode: ProxySettingsControllerMode = .default, focusOnItemTag: ProxySettingsEntryTag? = nil) -> ViewController {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    return proxySettingsController(accountManager: context.sharedContext.accountManager, sharedContext: context.sharedContext, context: context, network: context.account.network, mode: mode, presentationData: presentationData, updatedPresentationData: context.sharedContext.presentationData, focusOnItemTag: focusOnItemTag)
}

public func proxySettingsController(accountManager: AccountManager<TelegramAccountManagerTypes>, sharedContext: SharedAccountContext, context: AccountContext? = nil, network: Network, mode: ProxySettingsControllerMode, presentationData: PresentationData, updatedPresentationData: Signal<PresentationData, NoError>, focusOnItemTag: ProxySettingsEntryTag? = nil) -> ViewController {
    var pushControllerImpl: ((ViewController) -> Void)?
    var dismissImpl: (() -> Void)?
    let stateValue = Atomic(value: ProxySettingsControllerState())
    let statePromise = ValuePromise<ProxySettingsControllerState>(stateValue.with { $0 })
    let updateState: ((ProxySettingsControllerState) -> ProxySettingsControllerState) -> Void = { f in
        var changed = false
        let value = stateValue.modify { current in
            let updated = f(current)
            if updated != current {
                changed = true
            }
            return updated
        }
        if changed {
            statePromise.set(value)
        }
    }
    
    if focusOnItemTag == ProxySettingsEntryTag.edit {
        updateState { state in
            var state = state
            state.editing = true
            return state
        }
    }
    
    var shareProxyListImpl: (() -> Void)?
    
    let arguments = ProxySettingsControllerArguments(updateServerHost: { value in
        updateState { state in
            var state = state
            state.serverHost = value
            return state
        }
    }, updateServerPort: { value in
        updateState { state in
            var state = state
            state.serverPort = value
            return state
        }
    }, shiftServerOctet: { delta in
        let currentState = stateValue.with { $0 }
        let normalizedHost = CustomServerAddress.normalizedHost(currentState.serverHost)
        let validPort = Int32(currentState.serverPort.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { ($0 > 0 && $0 <= 65535) ? $0 : nil }
        let port = validPort ?? CustomServerAddressStore.current.port
        guard let next = CustomServerAddress(host: normalizedHost, port: port).shiftedLastOctet(by: delta) else {
            return
        }
        let previous = CustomServerAddressStore.current
        let updated = CustomServerAddressStore.update(host: next.host, port: next.port)
        updateState { state in
            var state = state
            state.serverHost = updated.host
            state.serverPort = "\(updated.port)"
            return state
        }
        if updated == previous {
            network.applyCustomServerAddress(updated)
        }
    }, applyServerAddress: {
        let currentState = stateValue.with { $0 }
        let normalizedHost = CustomServerAddress.normalizedHost(currentState.serverHost)
        guard !normalizedHost.isEmpty else {
            return
        }
        guard let parsedPort = Int32(currentState.serverPort.trimmingCharacters(in: .whitespacesAndNewlines)), parsedPort > 0 && parsedPort <= 65535 else {
            return
        }
        let previous = CustomServerAddressStore.current
        let updated = CustomServerAddressStore.update(host: normalizedHost, port: parsedPort)
        updateState { state in
            var state = state
            state.serverHost = updated.host
            state.serverPort = "\(updated.port)"
            return state
        }
        if updated == previous {
            network.applyCustomServerAddress(updated)
        }
    }, toggleEnabled: { value in
        let _ = updateProxySettingsInteractively(accountManager: accountManager, { current in
            var current = current
            current.enabled = value
            return current
        }).start()
    }, addNewServer: {
        pushControllerImpl?(proxyServerSettingsController(sharedContext: sharedContext, presentationData: presentationData, updatedPresentationData: updatedPresentationData, accountManager: accountManager, network: network, currentSettings: nil))
    }, activateServer: { server in
        let _ = updateProxySettingsInteractively(accountManager: accountManager, { current in
            var current = current
            if current.activeServer != server {
                if let _ = current.servers.firstIndex(of: server) {
                    current.activeServer = server
                    current.enabled = true
                }
            }
            return current
        }).start()
    }, editServer: { server in
        pushControllerImpl?(proxyServerSettingsController(sharedContext: sharedContext, presentationData: presentationData, updatedPresentationData: updatedPresentationData, accountManager: accountManager, network: network, currentSettings: server))
    }, removeServer: { server in
        let _ = updateProxySettingsInteractively(accountManager: accountManager, { current in
            var current = current
            if let index = current.servers.firstIndex(of: server) {
                current.servers.remove(at: index)
                if current.activeServer == server {
                    current.activeServer = nil
                    current.enabled = false
                }
            }
            return current
        }).start()
    }, setServerWithRevealedOptions: { server, fromServer in
        updateState { state in
            var state = state
            if (server == nil && fromServer == state.revealedServer) || (server != nil && fromServer == nil) {
                state.revealedServer = server
            }
            return state
        }
    }, toggleUseForCalls: { value in
        let _ = updateProxySettingsInteractively(accountManager: accountManager, { current in
            var current = current
            current.useForCalls = value
            return current
        }).start()
    }, shareProxyList: {
       shareProxyListImpl?()
    })
    
    let proxySettings = Promise<ProxySettings>()
    proxySettings.set(accountManager.sharedData(keys: [SharedDataKeys.proxySettings])
    |> map { sharedData -> ProxySettings in
        if let value = sharedData.entries[SharedDataKeys.proxySettings]?.get(ProxySettings.self) {
            return value
        } else {
            return ProxySettings.defaultSettings
        }
    })
    
    let statusesContext = ProxyServersStatuses(network: network, servers: proxySettings.get()
    |> map { proxySettings -> [ProxyServerSettings] in
        return proxySettings.servers
    })
    
    let signal = combineLatest(updatedPresentationData, statePromise.get(), CustomServerAddressStore.signal, proxySettings.get(), statusesContext.statuses(), network.connectionStatus)
    |> map { presentationData, state, activeServerAddress, proxySettings, statuses, connectionStatus -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var presentationData = presentationData
        let updatedTheme = presentationData.theme.withModalBlocksBackground()
        presentationData = presentationData.withUpdated(theme: updatedTheme)
        
        var leftNavigationButton: ItemListNavigationButton?
        if case .modal = mode {
            leftNavigationButton = ItemListNavigationButton(content: .icon(.close), style: .regular, enabled: true, action: {
                dismissImpl?()
            })
        }
        
        let rightNavigationButton: ItemListNavigationButton?
        if proxySettings.servers.isEmpty {
            rightNavigationButton = nil
        } else if state.editing {
            rightNavigationButton = ItemListNavigationButton(content: .icon(.done), style: .bold, enabled: true, staysInRow: true, action: {
                updateState { state in
                    var state = state
                    state.editing = false
                    return state
                }
            })
        } else {
            rightNavigationButton = ItemListNavigationButton(content: .text(presentationData.strings.Common_Edit), style: .regular, enabled: true, action: {
                updateState { state in
                    var state = state
                    state.editing = true
                    return state
                }
            })
        }
        
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(presentationData.strings.SocksProxySetup_Title), leftNavigationButton: leftNavigationButton, rightNavigationButton: rightNavigationButton, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: proxySettingsControllerEntries(theme: presentationData.theme, strings: presentationData.strings, state: state, activeServerAddress: activeServerAddress, proxySettings: proxySettings, statuses: statuses, connectionStatus: connectionStatus), style: .blocks, ensureVisibleItemTag: focusOnItemTag)
        
        return (controllerState, (listState, arguments))
    }
    
    let controller = ItemListController(presentationData: ItemListPresentationData(presentationData), updatedPresentationData: updatedPresentationData |> map(ItemListPresentationData.init(_:)), state: signal, tabBarItem: nil)
    controller.navigationPresentation = .modal
    pushControllerImpl = { [weak controller] c in
        (controller?.navigationController as? NavigationController)?.pushViewController(c)
    }
    dismissImpl = { [weak controller] in
        controller?.dismiss()
    }
    controller.setReorderEntry({ (fromIndex: Int, toIndex: Int, entries: [ProxySettingsControllerEntry]) -> Signal<Bool, NoError> in
        let fromEntry = entries[fromIndex]
        guard case let .server(_, _, _, fromServer, _, _, _, _) = fromEntry else {
            return .single(false)
        }
        var referenceServer: ProxyServerSettings?
        var beforeAll = false
        var afterAll = false
        if toIndex < entries.count {
            switch entries[toIndex] {
                case let .server(_, _, _, toServer, _, _, _, _):
                    referenceServer = toServer
                default:
                    if entries[toIndex] < fromEntry {
                        beforeAll = true
                    } else {
                        afterAll = true
                    }
            }
        } else {
            afterAll = true
        }

        return updateProxySettingsInteractively(accountManager: accountManager, { current in
            var current = current
            if let index = current.servers.firstIndex(of: fromServer) {
                current.servers.remove(at: index)
            }
            if let referenceServer = referenceServer {
                var inserted = false
                for i in 0 ..< current.servers.count {
                    if current.servers[i] == referenceServer {
                        if fromIndex < toIndex {
                            current.servers.insert(fromServer, at: i + 1)
                        } else {
                            current.servers.insert(fromServer, at: i)
                        }
                        inserted = true
                        break
                    }
                }
                if !inserted {
                    current.servers.append(fromServer)
                }
            } else if beforeAll {
                current.servers.insert(fromServer, at: 0)
            } else if afterAll {
                current.servers.append(fromServer)
            }
            return current
        })
    })
    
    shareProxyListImpl = { [weak controller] in
        guard let context = context, let strongController = controller else {
            return
        }
        let _ = (proxySettings.get()
            |> take(1)
            |> deliverOnMainQueue).start(next: { settings in
                var result = ""
                for server in settings.servers {
                    var string: String
                    switch server.connection {
                    case let .mtp(secret):
                        let secret = MTProxySecret.parseData(secret)?.serializeToString() ?? ""
                        string = "https://t.me/proxy?server=\(server.host)&port=\(server.port)"
                        string += "&secret=\((secret as NSString).addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryValueAllowed) ?? "")"
                    case let .socks5(username, password):
                        string = "https://t.me/socks?server=\(server.host)&port=\(server.port)"
                        if let username = username, let password = password {
                            string += "&user=\((username as NSString).addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryValueAllowed) ?? "")&pass=\((password as NSString).addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryValueAllowed) ?? "")"
                        }
                    case .web:
                        // nil when a stored server no longer canonicalizes. Skip it rather
                        // than contributing an empty entry and a stray blank line.
                        guard let link = webProxySettingsLink(server) else {
                            continue
                        }
                        string = link
                    }
                    
                    if !result.isEmpty {
                        result += "\n\n"
                    }
                    result += string
                }
                
                presentExternalShare(context: context, text: result, parentController: strongController)
            })
    }
    
    if let focusOnItemTag {
        var didFocusOnItem = false
        controller.afterTransactionCompleted = { [weak controller] in
            if !didFocusOnItem, let controller {
                controller.forEachItemNode { itemNode in
                    if let itemNode = itemNode as? ItemListItemNode, let tag = itemNode.tag, tag.isEqual(to: focusOnItemTag) {
                        didFocusOnItem = true
                        itemNode.displayHighlight()
                    }
                }
            }
        }
    }
    
    return controller
}
