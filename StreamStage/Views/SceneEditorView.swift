import SwiftUI

struct SceneEditorView: View {
    @EnvironmentObject var eventEngine: EventEngine
    @Environment(\.dismiss) private var dismiss

    @State private var draftScene: SceneConfig
    @State private var showJSONSheet = false
    @State private var jsonText = ""
    @State private var importMessage: String?

    init(scene: SceneConfig) {
        _draftScene = State(initialValue: scene)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Сцена") {
                    TextField("Название сцены", text: $draftScene.name)
                    Picker("Фон", selection: $draftScene.backdrop) {
                        ForEach(SceneBackdropStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    TextField("Текст цели", text: $draftScene.goalLabel)
                    Stepper("Цель (очков): \(draftScene.goalTarget)", value: $draftScene.goalTarget, in: 10...10000, step: 10)
                }

                Section("Интерактивные эвенты") {
                    ForEach($draftScene.events) { $rule in
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(isOn: $rule.isEnabled) {
                                TextField("Название", text: $rule.label)
                                    .font(.headline)
                            }
                            HStack {
                                Picker("Триггер", selection: $rule.triggerType) {
                                    ForEach(EventTriggerType.allCases) { t in
                                        Text(t.displayName).tag(t)
                                    }
                                }
                                .pickerStyle(.menu)

                                if rule.triggerType == .gift || rule.triggerType == .comment {
                                    TextField("Ключевое слово", text: $rule.triggerKeyword)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .padding(6)
                                        .background(Color.secondary.opacity(0.15))
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                }
                            }
                            Picker("Действие", selection: $rule.action) {
                                ForEach(EventActionType.allCases) { action in
                                    Text(action.displayName).tag(action)
                                }
                            }
                            .pickerStyle(.menu)

                            HStack {
                                Picker("Сторона HUD", selection: $rule.side) {
                                    Text("Слева").tag("left")
                                    Text("Справа").tag("right")
                                }
                                .pickerStyle(.segmented)
                                Stepper("+\(rule.goalPoints)", value: $rule.goalPoints, in: 0...500)
                                    .frame(maxWidth: 130)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        draftScene.events.remove(atOffsets: offsets)
                    }

                    Button {
                        let id = "evt_\(Int(Date().timeIntervalSince1970))"
                        draftScene.events.append(
                            StreamEventRule(
                                id: id,
                                label: "NEW EVENT",
                                icon: "sparkles",
                                side: "left",
                                triggerType: .gift,
                                triggerKeyword: "star",
                                action: .colorFlash,
                                duration: 1.5,
                                goalPoints: 5,
                                accentHex: "38BDF8",
                                soundEnabled: true,
                                isEnabled: true
                            )
                        )
                    } label: {
                        Label("Добавить эвент", systemImage: "plus.circle.fill")
                    }
                }

                Section("Программирование / JSON") {
                    Button {
                        jsonText = eventEngine.exportCurrentSceneJSON()
                        showJSONSheet = true
                    } label: {
                        Label("Экспорт / Импорт JSON", systemImage: "curlybraces")
                    }
                    if let importMessage {
                        Text(importMessage)
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle("Редактор сцены")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        eventEngine.updateCurrentScene(draftScene)
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showJSONSheet) {
                NavigationStack {
                    VStack(spacing: 12) {
                        Text("Отредактируйте JSON-конфиг сцены и нажмите «Применить». Это позволяет программировать любые свои сценарии и делиться ими.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)

                        TextEditor(text: $jsonText)
                            .font(.system(.caption, design: .monospaced))
                            .padding(8)
                            .background(Color.black.opacity(0.4))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .padding(.horizontal)

                        Button("Применить JSON") {
                            switch eventEngine.importSceneJSON(jsonText) {
                            case .success(let msg):
                                draftScene = eventEngine.currentScene
                                importMessage = msg
                                showJSONSheet = false
                            case .failure(let err):
                                importMessage = "Ошибка: \(err.localizedDescription)"
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.bottom)
                    }
                    .navigationTitle("JSON сценарий")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Закрыть") { showJSONSheet = false }
                        }
                    }
                }
            }
        }
    }
}
