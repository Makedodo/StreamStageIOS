import Foundation

/// WebSocket-клиент для приёма событий с внешних площадок (TikTok / Twitch / YouTube).
final class EventBridgeClient: ObservableObject {
    @Published var serverURLString: String = "ws://192.168.1.100:8765"
    @Published var isConnected: Bool = false
    @Published var statusText: String = "Отключено"

    var onIncomingPayload: ((IncomingBridgePayload) -> Void)?

    private var webSocketTask: URLSessionWebSocketTask?
    private let session = URLSession(configuration: .default)

    func connect() {
        disconnect()
        guard let url = URL(string: serverURLString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "ws" || url.scheme == "wss" else {
            statusText = "Неверный WebSocket URL (нужен ws:// или wss://)"
            return
        }

        statusText = "Подключение..."
        let task = session.webSocketTask(with: url)
        webSocketTask = task
        task.resume()
        isConnected = true
        statusText = "Подключено к \(url.host ?? url.absoluteString)"
        receiveNext()
    }

    func disconnect() {
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        DispatchQueue.main.async {
            self.isConnected = false
            self.statusText = "Отключено"
        }
    }

    private func receiveNext() {
        webSocketTask?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    self.decodeAndDispatch(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        self.decodeAndDispatch(text)
                    }
                @unknown default:
                    break
                }
                self.receiveNext()
            case .failure(let error):
                DispatchQueue.main.async {
                    self.isConnected = false
                    self.statusText = "Ошибка: \(error.localizedDescription)"
                }
            }
        }
    }

    private func decodeAndDispatch(_ text: String) {
        guard let data = text.data(using: .utf8),
              let payload = try? JSONDecoder().decode(IncomingBridgePayload.self, from: data) else {
            return
        }
        DispatchQueue.main.async {
            self.onIncomingPayload?(payload)
        }
    }
}
