import Foundation
import Observation

/// Commands the experimenter dashboard can send. Add cases as the study grows.
enum ControlCommand: String, Codable, Sendable {
    case enterImmersive, exitImmersive, teleport, startTask, endTask, reset
}

/// Wire format shared with server.js / dashboard.html (plain JSON).
struct ControlMessage: Codable, Sendable {
    var type: String                 // "hello" | "command" | "ack" | "event"
    var role: String? = nil          // "host" | "guest" | "dashboard"
    var id: String? = nil            // unique per command; acks echo it
    var cmd: ControlCommand? = nil
    var arg: String? = nil           // viewpoint id, task name, etc.
    var target: String? = nil        // "host" | "guest" | "all"
    var name: String? = nil          // event name (for type == "event")
    var ok: Bool? = nil              // ack result
    var ts: Double? = nil            // client timestamp, ms since 1970
}

/// WebSocket client for the out-of-band experimenter control channel.
/// SharePlay still owns Personas and shared task state; this only carries
/// experimenter commands in and acks/events out.
@MainActor
@Observable
final class ControlChannel {
    private(set) var isConnected = false

    /// Latest command not yet executed. `ControlCommandRouter` consumes it.
    var pending: ControlMessage?

    var url: URL
    /// "host" or "guest" — set by the experimenter before handing over the headset.
    var role: String

    private var task: URLSessionWebSocketTask?
    private var executedIDs: Set<String> = []
    private var reconnectDelay: Duration = .seconds(1)

    init(url: URL, role: String) {
        self.url = url
        self.role = role
    }

    // MARK: Lifecycle

    func connect() {
        print("🔌 ControlChannel connecting to \(url) as \(role)")
        let old = task
        let t = URLSession.shared.webSocketTask(with: url)
        task = t                                   // set first so the old loop knows it was replaced
        old?.cancel(with: .goingAway, reason: nil)
        t.resume()
        Task { await run(t) }
    }

    func disconnect() {
        let t = task
        task = nil
        t?.cancel(with: .goingAway, reason: nil)
        isConnected = false
    }

    private func run(_ t: URLSessionWebSocketTask) async {
        do {
            try await t.send(.string(encode(ControlMessage(type: "hello", role: role, ts: now))))
            print("✅ ControlChannel hello sent")
            isConnected = true
            reconnectDelay = .seconds(1)

            while true {
                let message = try await t.receive()
                guard case .string(let text) = message,
                      let m = try? JSONDecoder().decode(ControlMessage.self, from: Data(text.utf8)),
                      m.type == "command",
                      let id = m.id,
                      !executedIDs.contains(id)          // never run the same command twice
                else { continue }

                if let target = m.target, target != "all", target != role { continue }

                executedIDs.insert(id)
                pending = m
            }
        } catch {
            print("❌ ControlChannel error: \(error)")
            guard task === t else { return }           // replaced or disconnected on purpose
            isConnected = false
            try? await Task.sleep(for: reconnectDelay)
            reconnectDelay = min(reconnectDelay * 2, .seconds(10))
            if task === t { connect() }                // auto-reconnect (e.g. headset woke up)
        }
    }

    // MARK: Outbound

    /// Report the result of a command back to the dashboard.
    func ack(_ m: ControlMessage, ok: Bool) {
        send(ControlMessage(type: "ack", role: role, id: m.id, cmd: m.cmd, arg: m.arg, ok: ok, ts: now))
    }

    /// Log a study event (task solved, isSpatial changed, etc.) to the relay's JSONL file.
    func event(_ name: String, _ detail: String? = nil) {
        send(ControlMessage(type: "event", role: role, arg: detail, name: name, ts: now))
    }

    private func send(_ m: ControlMessage) {
        guard let t = task, let s = try? encode(m) else { return }
        Task { try? await t.send(.string(s)) }
    }

    // MARK: Helpers

    private func encode(_ m: ControlMessage) throws -> String {
        String(decoding: try JSONEncoder().encode(m), as: UTF8.self)
    }

    private var now: Double { Date().timeIntervalSince1970 * 1000 }
}
