import SwiftUI

struct BridgeSettingsView: View {
    @EnvironmentObject var bridgeClient: EventBridgeClient
    @EnvironmentObject var eventEngine: EventEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("WebSocket-мост (TikTok / Twitch / YouTube)") {
                    TextField("ws://192.168.1.100:8765", text: $bridgeClient.serverURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    HStack {
                        Circle()
                            .fill(bridgeClient.isConnected ? Color.green : Color.red)
                            .frame(width: 10, height: 10)
                        Text(bridgeClient.statusText)
                            .font(.subheadline)
                    }

                    Button(bridgeClient.isConnected ? "Отключиться" : "Подключиться") {
                        if bridgeClient.isConnected {
                            bridgeClient.disconnect()
                        } else {
                            bridgeClient.connect()
                        }
                    }
                }

                Section("Формат JSON для событий") {
                    Text("""
                    {"type":"gift","user":"alex","giftName":"rose","amount":1}
                    {"type":"like","user":"kate","amount":5}
                    {"type":"follow","user":"max"}
                    {"type":"comment","user":"ivan","comment":"!flash"}
                    """)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                }

                Section("Журнал событий") {
                    if eventEngine.recentLogs.isEmpty {
                        Text("Пока нет событий")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(eventEngine.recentLogs.prefix(20)) { entry in
                            Text(entry.text)
                                .font(.caption)
                                .foregroundStyle(entry.isError ? .red : .primary)
                        }
                    }
                }
            }
            .navigationTitle("Подключение площадок")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
