import Foundation

public enum AppLanguageOption: String, CaseIterable, Codable, Identifiable {
    case system
    case korean
    case english
    case japanese

    public var id: String { rawValue }

    public var languageCode: String? {
        switch self {
        case .system:
            return nil
        case .korean:
            return "ko"
        case .english:
            return "en"
        case .japanese:
            return "ja"
        }
    }

    public var titleKey: String {
        switch self {
        case .system:
            return "시스템 설정 사용"
        case .korean:
            return "한국어"
        case .english:
            return "English"
        case .japanese:
            return "日本語"
        }
    }

    public var displayName: String {
        AppLocalization.string(titleKey)
    }
}
