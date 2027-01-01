import Foundation
import SwiftUI

enum EventTriggerType: String, Codable, CaseIterable, Identifiable {
    case gift = "gift"
    case like = "like"
    case follow = "follow"
    case comment = "comment"
    case manual = "manual"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gift: return "Донат / Подарок"
        case .like: return "Лайк"
        case .follow: return "Подписка"
        case .comment: return "Команда в чате"
        case .manual: return "Вручную"
        }
    }
}

enum EventActionType: String, Codable, CaseIterable, Identifiable {
    case fallIntoHole = "fall_into_hole"
    case glassSmash = "glass_smash"
    case meteorShower = "meteor_shower"
    case spinZoom = "spin_zoom"
    case colorFlash = "color_flash"
    case heartBurst = "heart_burst"
    case emperorBanner = "emperor_banner"
    case shake = "shake"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fallIntoHole: return "Падение в дыру"
        case .glassSmash: return "Разбитие стекла"
        case .meteorShower: return "Метеоритный дождь"
        case .spinZoom: return "Вращение и зум"
        case .colorFlash: return "Цветовая вспышка"
        case .heartBurst: return "Взрыв сердечек"
        case .emperorBanner: return "Появление босса / баннер"
        case .shake: return "Тряска экрана"
        }
    }
}

enum SceneBackdropStyle: String, Codable, CaseIterable, Identifiable {
    case moonCrater = "moon_crater"
    case neonStudio = "neon_studio"
    case cyberGrid = "cyber_grid"
    case sunsetRetro = "sunset_retro"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .moonCrater: return "Луна и кратер"
        case .neonStudio: return "Неоновая студия"
        case .cyberGrid: return "Кибер-сетка"
        case .sunsetRetro: return "Ретро-закат"
        }
    }
}

struct StreamEventRule: Identifiable, Codable, Hashable {
    var id: String
    var label: String
    var icon: String
    var side: String // "left" or "right"
    var triggerType: EventTriggerType
    var triggerKeyword: String
    var action: EventActionType
    var duration: Double
    var goalPoints: Int
    var accentHex: String
    var soundEnabled: Bool
    var isEnabled: Bool

    var accentColor: Color {
        Color(hex: accentHex) ?? .cyan
    }
}

struct SceneConfig: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var backdrop: SceneBackdropStyle
    var goalLabel: String
    var goalTarget: Int
    var goalBonusEventId: String?
    var events: [StreamEventRule]
}

struct IncomingBridgePayload: Codable {
    var type: String
    var user: String?
    var giftName: String?
    var comment: String?
    var amount: Int?
    var eventId: String?
}

struct ActiveEventInstance: Identifiable {
    let id = UUID()
    let rule: StreamEventRule
    let sender: String
    let startedAt: Date
    let endsAt: Date
}

struct EventLogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let text: String
    let isError: Bool
}

extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&value) else { return nil }
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b)
        } else {
            return nil
        }
    }
}
