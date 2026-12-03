import Foundation
import Observation

/// How the computer's mouse drives the BBC's AMX mouse, shared by all
/// windows and saved: captured by a click, or left free with the BBC's
/// pointer following it.
@MainActor
@Observable
final class MouseSettings {
    static let shared = MouseSettings()

    enum Mode: String, CaseIterable, Identifiable {
        case capture, follow
        var id: Self { self }

        var name: String {
            switch self {
            case .capture: "Capture the Mouse"
            case .follow: "Follow the Pointer"
            }
        }
    }

    var mode: Mode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey) }
    }

    private static let modeKey = "MacBeebMouseMode"

    private init() {
        mode = UserDefaults.standard.string(forKey: Self.modeKey).flatMap(Mode.init(rawValue:)) ?? .capture
    }
}
