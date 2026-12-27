import AppKit
import Foundation

/// Supported UI languages for XYZLCU (12 major global markets).
enum AppLanguage: String, CaseIterable, Equatable, Sendable {
    case en = "en"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"
    case ptBR = "pt-BR"
    case it = "it"
    case ru = "ru"
    case ar = "ar"

    /// Native endonym displayed in the Language submenu.
    var endonym: String {
        switch self {
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .ptBR: return "Português (Brasil)"
        case .it: return "Italiano"
        case .ru: return "Русский"
        case .ar: return "العربية"
        }
    }

    var isRTL: Bool { self == .ar }
}

/// Central localization manager supporting system language resolution,
/// runtime language switching, RTL layout direction, and selftest parity checks.
@MainActor
enum L10n {
    static let defaultsKey = "xyzlcu.agent.language"
    static let systemSelection = "system"
    static let didChangeNotification = Notification.Name("XYZLCUAgentLanguageDidChange")

    private static var bundleCache: [AppLanguage: Bundle] = [:]
    private static let missingSentinel = "__XYZLCU_MISSING_L10N_KEY__"
    private static var testLanguage: AppLanguage?

    /// AppKit fixtures can share a preferences domain with a running app.
    /// Never persist the languages iterated by a self-test, even temporarily.
    static func useLanguageForTesting(_ language: AppLanguage?) {
        testLanguage = language
    }

    /// Stored preference: "system" or one of AppLanguage.rawValue.
    static var selection: String {
        get {
            if let testLanguage { return testLanguage.rawValue }
            guard let raw = UserDefaults.standard.string(forKey: defaultsKey), !raw.isEmpty else {
                return systemSelection
            }
            if raw == systemSelection || AppLanguage(rawValue: raw) != nil {
                return raw
            }
            return systemSelection
        }
        set {
            let normalized = (newValue == systemSelection || AppLanguage(rawValue: newValue) != nil)
                ? newValue : systemSelection
            UserDefaults.standard.set(normalized, forKey: defaultsKey)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// Active language resolved from user choice or macOS preferred languages.
    static var resolvedLanguage: AppLanguage {
        if let explicit = AppLanguage(rawValue: selection) {
            return explicit
        }
        return resolveLanguage(from: Locale.preferredLanguages)
    }

    static var isRTL: Bool { resolvedLanguage.isRTL }

    static var layoutDirection: NSUserInterfaceLayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    /// Pure language resolver from an ordered list of BCP-47 language tags.
    nonisolated static func resolveLanguage(from preferred: [String]) -> AppLanguage {
        for raw in preferred {
            let tag = raw.lowercased().replacingOccurrences(of: "_", with: "-")
            if tag == "zh-hant" || tag.hasPrefix("zh-hant-") || tag == "zh-tw" || tag.hasPrefix("zh-tw-")
                || tag == "zh-hk" || tag.hasPrefix("zh-hk-") || tag == "zh-mo" || tag.hasPrefix("zh-mo-") {
                return .zhHant
            }
            if tag == "zh-hans" || tag.hasPrefix("zh-hans-") || tag == "zh-cn" || tag.hasPrefix("zh-cn-")
                || tag == "zh-sg" || tag.hasPrefix("zh-sg-") || tag == "zh" {
                return .zhHans
            }
            if tag == "pt" || tag.hasPrefix("pt-") { return .ptBR }
            if tag == "en" || tag.hasPrefix("en-") { return .en }
            if tag == "ja" || tag.hasPrefix("ja-") { return .ja }
            if tag == "ko" || tag.hasPrefix("ko-") { return .ko }
            if tag == "de" || tag.hasPrefix("de-") { return .de }
            if tag == "fr" || tag.hasPrefix("fr-") { return .fr }
            if tag == "es" || tag.hasPrefix("es-") { return .es }
            if tag == "it" || tag.hasPrefix("it-") { return .it }
            if tag == "ru" || tag.hasPrefix("ru-") { return .ru }
            if tag == "ar" || tag.hasPrefix("ar-") { return .ar }
        }
        return .en
    }

    static func t(_ key: String) -> String {
        t(key, language: resolvedLanguage)
    }

    static func t(_ key: String, language: AppLanguage) -> String {
        if let bundle = bundle(for: language) {
            let value = bundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel { return value }
        }
        if language != .en, let fallback = bundle(for: .en) {
            let value = fallback.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel { return value }
        }
        return key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        let format = t(key)
        return String(format: format, locale: Locale(identifier: resolvedLanguage.rawValue), arguments: args)
    }

    private static func lprojPath(for language: AppLanguage) -> String? {
        if let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj") {
            return path
        }
        if let url = Bundle.main.resourceURL?.appendingPathComponent("\(language.rawValue).lproj"),
           FileManager.default.fileExists(atPath: url.path) {
            return url.path
        }
        return nil
    }

    private static func bundle(for language: AppLanguage) -> Bundle? {
        if let cached = bundleCache[language] { return cached }
        guard let path = lprojPath(for: language), let bundle = Bundle(path: path) else {
            return nil
        }
        bundleCache[language] = bundle
        return bundle
    }

    /// Extract printf-style format specifiers in order for placeholder parity checks.
    private static func formatSpecifiers(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:@|d|lld|ld|u|f|\\.\\d+f)") else {
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range)
        }
    }

    /// Selftest verification: all 12 bundles present, 100% key parity, non-empty values,
    /// matching format specifiers, and language resolution checks.
    static func verifyAllLocalizations() -> Bool {
        guard resolveLanguage(from: ["zh-TW"]) == .zhHant,
              resolveLanguage(from: ["zh-HK"]) == .zhHant,
              resolveLanguage(from: ["zh-Hans-CN"]) == .zhHans,
              resolveLanguage(from: ["pt-PT"]) == .ptBR,
              resolveLanguage(from: ["ja-JP"]) == .ja,
              resolveLanguage(from: ["ar-SA"]) == .ar,
              resolveLanguage(from: ["xx-ZZ"]) == .en,
              AppLanguage.ar.isRTL,
              !AppLanguage.en.isRTL else {
            return false
        }

        var dicts: [AppLanguage: [String: String]] = [:]
        for lang in AppLanguage.allCases {
            guard let dir = lprojPath(for: lang) else { return false }
            let file = (dir as NSString).appendingPathComponent("Localizable.strings")
            guard let raw = NSDictionary(contentsOfFile: file) as? [String: String], !raw.isEmpty else {
                return false
            }
            dicts[lang] = raw
        }
        guard let en = dicts[.en] else { return false }
        let enKeys = Set(en.keys)
        for lang in AppLanguage.allCases {
            guard let dict = dicts[lang] else { return false }
            if Set(dict.keys) != enKeys { return false }
            for (key, enVal) in en {
                guard let val = dict[key], !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return false
                }
                if formatSpecifiers(in: val) != formatSpecifiers(in: enVal) {
                    return false
                }
            }
        }
        return true
    }
}
