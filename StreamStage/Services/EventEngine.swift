import Foundation
import SwiftUI

final class EventEngine: ObservableObject {
    @Published var scenes: [SceneConfig] = []
    @Published var activeSceneId: String = ""
    @Published var goalProgress: Int = 0
    @Published var activeEvents: [ActiveEventInstance] = []
    @Published var recentLogs: [EventLogEntry] = []

    @Published var streamerOffsetY: CGFloat = 0
    @Published var streamerScale: CGFloat = 1.0
    @Published var streamerScaleX: CGFloat = 1.0
    @Published var streamerScaleY: CGFloat = 1.0
    @Published var streamerRotation: Double = 0
    @Published var streamerOpacity: Double = 1.0
    @Published var screenShakeX: CGFloat = 0
    @Published var screenShakeY: CGFloat = 0
    @Published var flashColor: Color? = nil

    @Published var showGlassSmash: Bool = false
    @Published var showMeteors: Bool = false
    @Published var showHearts: Bool = false
    @Published var showDustWave: Bool = false
    @Published var showEmperorSpotlight: Bool = false
    @Published var bannerText: String? = nil
    @Published var bannerAccent: Color = .white

    private let storageKey = "streamstage.saved.scenes.v1"

    var currentScene: SceneConfig {
        scenes.first(where: { $0.id == activeSceneId }) ?? scenes[0]
    }

    init() {
        loadScenes()
    }

    private func loadScenes() {
        if let saved = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([SceneConfig].self, from: saved),
           !decoded.isEmpty {
            scenes = decoded
            activeSceneId = decoded[0].id
            return
        }

        if let url = Bundle.main.url(forResource: "DefaultScenes", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([SceneConfig].self, from: data),
           !decoded.isEmpty {
            scenes = decoded
            activeSceneId = decoded[0].id
            return
        }

        let fallback = SceneConfig(
            id: "fallback",
            name: "Луна и кратер",
            backdrop: .moonCrater,
            goalLabel: "MEGA DROP",
            goalTarget: 50,
            goalBonusEventId: "hole",
            events: [
                StreamEventRule(
                    id: "hole",
                    label: "HOLE",
                    icon: "circle.dotted",
                    side: "left",
                    triggerType: .gift,
                    triggerKeyword: "rose",
                    action: .fallIntoHole,
                    duration: 2.2,
                    goalPoints: 10,
                    accentHex: "E5E7EB",
                    soundEnabled: true,
                    isEnabled: true
                ),
                StreamEventRule(
                    id: "glass",
                    label: "GLASS SMASH",
                    icon: "sparkles",
                    side: "right",
                    triggerType: .gift,
                    triggerKeyword: "gg",
                    action: .glassSmash,
                    duration: 2.5,
                    goalPoints: 15,
                    accentHex: "E5E7EB",
                    soundEnabled: true,
                    isEnabled: true
                )
            ]
        )
        scenes = [fallback]
        activeSceneId = fallback.id
    }

    func saveScenes() {
        if let data = try? JSONEncoder().encode(scenes) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func selectScene(_ scene: SceneConfig) {
        activeSceneId = scene.id
        goalProgress = 0
        appendLog("Сцена переключена: \(scene.name)")
    }

    func updateCurrentScene(_ updated: SceneConfig) {
        if let idx = scenes.firstIndex(where: { $0.id == updated.id }) {
            scenes[idx] = updated
            saveScenes()
        }
    }

    func exportCurrentSceneJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(currentScene),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    func importSceneJSON(_ json: String) -> Result<String, Error> {
        guard let data = json.data(using: .utf8) else {
            return .failure(NSError(domain: "StreamStage", code: 1, userInfo: [NSLocalizedDescriptionKey: "Некорректная кодировка UTF-8"]))
        }
        do {
            let scene = try JSONDecoder().decode(SceneConfig.self, from: data)
            if let idx = scenes.firstIndex(where: { $0.id == scene.id }) {
                scenes[idx] = scene
            } else {
                scenes.append(scene)
            }
            activeSceneId = scene.id
            saveScenes()
            appendLog("Импортирована сцена: \(scene.name)")
            return .success("Импортирована сцена «\(scene.name)»")
        } catch {
            return .failure(error)
        }
    }

    func handleIncoming(_ payload: IncomingBridgePayload) {
        let sender = payload.user ?? "viewer"
        let type = payload.type.lowercased()
        let count = max(1, payload.amount ?? 1)

        if let eventId = payload.eventId,
           let rule = currentScene.events.first(where: { $0.id == eventId && $0.isEnabled }) {
            trigger(rule: rule, sender: sender, multiplier: count)
            return
        }

        let enabled = currentScene.events.filter { $0.isEnabled }
        if type == "gift" {
            let gift = (payload.giftName ?? "").lowercased()
            if let match = enabled.first(where: {
                $0.triggerType == .gift && !$0.triggerKeyword.isEmpty && gift.contains($0.triggerKeyword.lowercased())
            }) {
                trigger(rule: match, sender: sender, multiplier: count)
                return
            }
        } else if type == "comment" {
            let comment = (payload.comment ?? "").lowercased()
            if let match = enabled.first(where: {
                $0.triggerType == .comment && !$0.triggerKeyword.isEmpty && comment.contains($0.triggerKeyword.lowercased())
            }) {
                trigger(rule: match, sender: sender, multiplier: 1)
                return
            }
        } else if type == "like" {
            if let match = enabled.first(where: { $0.triggerType == .like }) {
                trigger(rule: match, sender: sender, multiplier: count)
                return
            }
        } else if type == "follow" {
            if let match = enabled.first(where: { $0.triggerType == .follow }) {
                trigger(rule: match, sender: sender, multiplier: 1)
                return
            }
        }

        appendLog("Входящее событие без привязки: \(type) от @\(sender)")
    }

    func trigger(rule: StreamEventRule, sender: String = "TEST", multiplier: Int = 1) {
        let now = Date()
        let instance = ActiveEventInstance(
            rule: rule,
            sender: sender,
            startedAt: now,
            endsAt: now.addingTimeInterval(rule.duration)
        )
        activeEvents.append(instance)
        appendLog("\(sender) → \(rule.label) (x\(multiplier))")

        goalProgress += rule.goalPoints * multiplier
        if goalProgress >= currentScene.goalTarget {
            goalProgress = goalProgress % max(1, currentScene.goalTarget)
            appendLog("ЦЕЛЬ ДОСТИГНУТА: \(currentScene.goalLabel)!")
            if let bonusId = currentScene.goalBonusEventId,
               bonusId != rule.id,
               let bonusRule = currentScene.events.first(where: { $0.id == bonusId }) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    self.executeAction(rule: bonusRule, sender: "GOAL BONUS")
                }
            }
        }

        executeAction(rule: rule, sender: sender)

        DispatchQueue.main.asyncAfter(deadline: .now() + rule.duration) {
            self.activeEvents.removeAll { $0.id == instance.id }
        }
    }

    private func executeAction(rule: StreamEventRule, sender: String) {
        if rule.soundEnabled {
            SoundFXEngine.shared.play(for: rule.action)
        }

        switch rule.action {
        case .fallIntoHole:
            bannerText = "\(sender) · \(rule.label)"
            bannerAccent = .white
            // 1. Реальное падение за переднюю кромку кратера
            withAnimation(.timingCurve(0.55, 0.0, 1.0, 0.45, duration: 0.46)) {
                streamerOffsetY = 520
                streamerScale = 0.62
                streamerRotation = 26
            }
            // 2. Телепорт наверх и падение с неба
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                self.streamerOpacity = 1.0
                self.streamerOffsetY = -560
                self.streamerScale = 0.96
                self.streamerRotation = -14
                withAnimation(.easeIn(duration: 0.34)) {
                    self.streamerOffsetY = 0
                    self.streamerScale = 1.0
                    self.streamerRotation = 0
                }
            }
            // 3. Приземление: ударная волна пыли, тряска и squash-and-stretch
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.19) {
                self.showDustWave = true
                self.performShake(intensity: 11, repeats: 6)
                withAnimation(.easeOut(duration: 0.09)) {
                    self.streamerScaleX = 1.18
                    self.streamerScaleY = 0.84
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.56)) {
                        self.streamerScaleX = 1.0
                        self.streamerScaleY = 1.0
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    self.showDustWave = false
                }
            }
            clearBanner(after: rule.duration)

        case .glassSmash:
            showGlassSmash = true
            bannerText = "\(sender) · \(rule.label)"
            bannerAccent = .white
            performShake(intensity: 15, repeats: 8)
            DispatchQueue.main.asyncAfter(deadline: .now() + rule.duration) {
                withAnimation(.easeOut(duration: 0.32)) {
                    self.showGlassSmash = false
                }
            }
            clearBanner(after: rule.duration)

        case .meteorShower:
            showMeteors = true
            bannerText = "\(sender) · \(rule.label)"
            bannerAccent = .orange
            performShake(intensity: 10, repeats: 10)
            DispatchQueue.main.asyncAfter(deadline: .now() + rule.duration) {
                self.showMeteors = false
            }
            clearBanner(after: rule.duration)

        case .spinZoom:
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                streamerRotation += 360
                streamerScale = 1.24
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) {
                    self.streamerScale = 1.0
                    self.streamerRotation = 0
                }
            }

        case .colorFlash:
            flashColor = .white
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
                self.flashColor = nil
            }

        case .heartBurst:
            showHearts = true
            DispatchQueue.main.asyncAfter(deadline: .now() + rule.duration) {
                self.showHearts = false
            }

        case .emperorBanner:
            showEmperorSpotlight = true
            bannerText = "\(sender) · \(rule.label)"
            bannerAccent = Color(red: 1.0, green: 0.84, blue: 0.32)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                streamerScale = 1.08
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + rule.duration) {
                withAnimation(.easeOut(duration: 0.35)) {
                    self.showEmperorSpotlight = false
                    self.streamerScale = 1.0
                }
            }
            clearBanner(after: rule.duration)

        case .shake:
            performShake(intensity: 16, repeats: 9)
            bannerText = "\(sender) · \(rule.label)"
            bannerAccent = .white
            clearBanner(after: rule.duration)
        }
    }

    private func performShake(intensity: CGFloat, repeats: Int) {
        for i in 0..<repeats {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.05) {
                withAnimation(.linear(duration: 0.045)) {
                    let decay = CGFloat(repeats - i) / CGFloat(repeats)
                    self.screenShakeX = (i % 2 == 0 ? 1 : -1) * intensity * decay
                    self.screenShakeY = CGFloat.random(in: -intensity * 0.35...intensity * 0.35) * decay
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(repeats) * 0.05 + 0.05) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                self.screenShakeX = 0
                self.screenShakeY = 0
            }
        }
    }

    private func clearBanner(after seconds: Double) {
        let current = bannerText
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if self.bannerText == current {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.bannerText = nil
                }
            }
        }
    }

    func appendLog(_ text: String, isError: Bool = false) {
        let entry = EventLogEntry(timestamp: Date(), text: text, isError: isError)
        recentLogs.insert(entry, at: 0)
        if recentLogs.count > 40 {
            recentLogs.removeLast(recentLogs.count - 40)
        }
    }
}