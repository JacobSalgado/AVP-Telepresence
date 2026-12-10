import SwiftUI

/// Executes experimenter commands.
///
/// This must be a view modifier, not model code: `openImmersiveSpace` and
/// `dismissImmersiveSpace` are SwiftUI environment actions and are only
/// reachable from inside a view.
///
/// Attach it ONCE, to a window that stays open for the whole session
/// (e.g. your lobby window). Attaching it in two places runs commands twice.
struct ControlCommandRouter: ViewModifier {
    @Environment(ControlChannel.self) private var control
    @Environment(AppModel.self) private var appModel
    @Environment(SessionManager.self) private var sessionManager

    func body(content: Content) -> some View {
        content.onChange(of: control.pending?.id) { _, _ in
            guard let m = control.pending else { return }
            control.pending = nil
            Task { await execute(m) }
        }
    }

    private func execute(_ m: ControlMessage) async {
            var ok = true

            switch m.cmd {
            case .enterImmersive:
                if appModel.immersiveSpaceState == .open { break }
                sessionManager.requestImmersion()
                ok = await waitUntil { appModel.immersiveSpaceState == .open }

            case .exitImmersive:
                if appModel.immersiveSpaceState == .closed { break }
                sessionManager.requestExitImmersion()
                ok = await waitUntil { appModel.immersiveSpaceState == .closed }

            case .startTask:
                // Same path as the in-app "Continue" button: set section + broadcast.
                // ImmersiveView's .onChange(of: section) moves each person to their seat.
                guard let name = m.arg, let section = StudySection(rawValue: name) else { ok = false; break }
                if appModel.section != section {
                    appModel.section = section
                    sessionManager.send(.advanceSection(section.rawValue))
                }
                // Only confirm the move if the space is open; otherwise the seat applies on entry.
                if appModel.immersiveSpaceState == .open {
                    ok = await waitUntil { appModel.currentViewpointID == appModel.mySeat }
                }

            case .teleport:
                // Experimenter override to a specific viewpoint (a–d). Debug/solo use.
                guard let id = m.arg, Viewpoint.all.contains(where: { $0.id == id }),
                      appModel.immersiveSpaceState == .open else { ok = false; break }
                appModel.requestedViewpointID = id
                ok = await waitUntil { appModel.currentViewpointID == id }

            case .endTask, .reset:
                // No matching app function yet — acknowledged as a no-op.
                break

            case .none:
                ok = false
            }

            control.ack(m, ok: ok)
        }
    
    /// Polls until `condition` is true or the timeout passes.
        private func waitUntil(timeout: Duration = .seconds(8), _ condition: () -> Bool) async -> Bool {
            let deadline = ContinuousClock.now + timeout
            while ContinuousClock.now < deadline {
                if condition() { return true }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return condition()
        }
}

extension View {
    func controlCommandRouter() -> some View {
        modifier(ControlCommandRouter())
    }
}
