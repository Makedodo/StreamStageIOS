import SwiftUI

struct StreamSettingsView: View {
    @EnvironmentObject var streamManager: RTMPStreamManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Пресеты площадок") {
                    HStack(spacing: 8) {
                        presetButton("Twitch", url: "rtmp://live.twitch.tv/app")
                        presetButton("YouTube", url: "rtmp://a.rtmp.youtube.com/live2")
                        presetButton("Restream", url: "rtmp://live.restream.io/live")
                    }
                }

                Section("RTMP-подключение") {
                    TextField("RTMP URL", text: $streamManager.rtmpURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    SecureField("Stream Key", text: $streamManager.streamKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Picker("Битрейт", selection: $streamManager.bitrateKbps) {
                        Text("2500 кбит/с").tag(2500)
                        Text("3500 кбит/с").tag(3500)
                        Text("4500 кбит/с").tag(4500)
                    }
                }

                Section("Статус") {
                    HStack {
                        Circle()
                            .fill(streamManager.isLive ? Color.red : (streamManager.isConnecting ? Color.orange : Color.gray))
                            .frame(width: 9, height: 9)
                        Text(streamManager.statusText)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if streamManager.isLive {
                            Text(formattedDuration)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        streamManager.toggleStream()
                    } label: {
                        Text(streamManager.isLive || streamManager.isConnecting ? "Остановить эфир" : "Начать эфир (720×1280)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .tint(streamManager.isLive ? .red : .green)
                }
            }
            .navigationTitle("Прямой эфир RTMP")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }

    private var formattedDuration: String {
        let m = streamManager.liveSeconds / 60
        let s = streamManager.liveSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    private func presetButton(_ title: String, url: String) -> some View {
        Button(title) {
            streamManager.rtmpURL = url
        }
        .buttonStyle(.bordered)
        .font(.caption.weight(.semibold))
    }
}