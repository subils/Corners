import AppKit
import Observation

/// User settings, saved in UserDefaults. Any change calls `onChange`.
@MainActor @Observable
final class Settings {
    nonisolated static let maxRadius = 40.0

    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let defaults = UserDefaults.standard

    var enabled: Bool { didSet { save(enabled, "enabled") } }
    var matchDisplay: Bool { didSet { save(matchDisplay, "matchDisplay") } }
    var radius: Double { didSet { save(radius, "radius") } }  // used when not matching the display
    var corners: CACornerMask { didSet { save(Int(corners.rawValue), "corners") } }
    var fullScreen: Bool { didSet { save(fullScreen, "fullScreen") } }
    var inScreenshots: Bool { didSet { save(inScreenshots, "inScreenshots") } }

    /// Radius of the first screen's own corners, for display. Set by the app, never saved.
    var displayRadius = 0.0

    init() {
        defaults.register(defaults: ["enabled": true, "matchDisplay": true, "radius": 20.0, "corners": 15,
                                     "fullScreen": true])
        enabled = defaults.bool(forKey: "enabled")
        matchDisplay = defaults.bool(forKey: "matchDisplay")
        radius = defaults.double(forKey: "radius")
        corners = CACornerMask(rawValue: UInt(defaults.integer(forKey: "corners")))
        fullScreen = defaults.bool(forKey: "fullScreen")
        inScreenshots = defaults.bool(forKey: "inScreenshots")  // off by default
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange()
    }

    /// True the first time it's called with each key, ever.
    func once(_ key: String) -> Bool {
        guard !defaults.bool(forKey: key) else { return false }
        defaults.set(true, forKey: key)
        return true
    }
}
