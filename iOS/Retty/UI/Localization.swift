import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case en = "en"
    case zhHans = "zh-Hans"
    case ko = "ko"
    case ja = "ja"

    var id: String { rawValue }

    /// Native display name shown in the Settings language picker.
    func displayName(in current: AppLanguage) -> String {
        switch self {
        case .system: return L10n.tr("settings.language_system", lang: current)
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .ko: return "한국어"
        case .ja: return "日本語"
        }
    }

    var resolvedCode: String {
        switch self {
        case .en: return "en"
        case .zhHans: return "zh-Hans"
        case .ko: return "ko"
        case .ja: return "ja"
        case .system:
            for pref in Locale.preferredLanguages {
                let lower = pref.lowercased()
                if lower.hasPrefix("zh") { return "zh-Hans" }
                if lower.hasPrefix("ko") { return "ko" }
                if lower.hasPrefix("ja") { return "ja" }
                if lower.hasPrefix("en") { return "en" }
            }
            return "en"
        }
    }

    var locale: Locale {
        switch self {
        case .system: return .autoupdatingCurrent
        default: return Locale(identifier: resolvedCode)
        }
    }
}

enum L10n {
    private static let defaultsKey = "retty.language"
    private static var cachedBundles: [String: Bundle] = [:]
    private static let lock = NSLock()

    static var currentLanguage: AppLanguage {
        get {
            guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
                  let lang = AppLanguage(rawValue: raw)
            else { return .system }
            return lang
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
        }
    }

    private static func bundle(for lang: AppLanguage) -> Bundle {
        let code = lang.resolvedCode
        lock.lock()
        defer { lock.unlock() }
        if let cached = cachedBundles[code] {
            return cached
        }
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let b = Bundle(path: path) {
            cachedBundles[code] = b
            return b
        }
        return Bundle.main
    }

    static func tr(_ key: String, lang: AppLanguage? = nil) -> String {
        let active = lang ?? currentLanguage
        let b = bundle(for: active)
        let val = b.localizedString(forKey: key, value: nil, table: nil)
        if val != key { return val }
        if active.resolvedCode != "en",
           let enPath = Bundle.main.path(forResource: "en", ofType: "lproj"),
           let enBundle = Bundle(path: enPath) {
            return enBundle.localizedString(forKey: key, value: key, table: nil)
        }
        return val
    }

    static func fmt(_ key: String, lang: AppLanguage? = nil, _ args: CVarArg...) -> String {
        let active = lang ?? currentLanguage
        let format = tr(key, lang: active)
        return String(format: format, locale: active.locale, arguments: args)
    }

    static func statusLabel(_ state: String, lang: AppLanguage? = nil) -> String {
        switch state {
        case "blocked": return tr("status.blocked", lang: lang)
        case "error": return tr("status.error", lang: lang)
        case "working": return tr("status.working", lang: lang)
        case "done": return tr("status.done", lang: lang)
        default: return state.uppercased()
        }
    }
}
