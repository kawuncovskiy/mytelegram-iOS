import Foundation
import TelegramPresentationData

private let systemLocaleRegionSuffix: String = {
    let identifier = Locale.current.identifier
    if let range = identifier.range(of: "_") {
        return String(identifier[range.lowerBound...])
    } else {
        return ""
    }
}()

public let usEnglishLocale = Locale(identifier: "en_US")

public func localeWithStrings(_ strings: PresentationStrings) -> Locale {
    let primaryCode = strings.primaryComponent.languageCode
    let normalizedCode = primaryCode.hasSuffix("-raw") ? String(primaryCode.dropLast(4)) : primaryCode
    let languageCode = normalizedCode.isEmpty ? strings.baseLanguageCode : normalizedCode
    let code = languageCode + systemLocaleRegionSuffix
    return Locale(identifier: code)
}
