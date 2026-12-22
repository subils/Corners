import AppKit

/// Private window-server functions, looked up at runtime. If a future macOS drops one, whatever
/// needs it is skipped.
enum SkyLight {
    nonisolated(unsafe) private static let handle =
        dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    static func function<T>(_ name: String, _: T.Type) -> T? {
        dlsym(handle, name).map { unsafeBitCast($0, to: T.self) }
    }

    static let connection = function("SLSMainConnectionID", (@convention(c) () -> Int32).self)?() ?? 0
}

/// The window server's spaces: the user's full-screen ones, and a private one above them all.
@MainActor
enum Spaces {
    private static let addWindows = SkyLight.function("SLSSpaceAddWindowsAndRemoveFromSpaces",
        (@convention(c) (Int32, UInt64, CFArray, Int32) -> Int32).self)
    private static let copyDisplaySpaces = SkyLight.function("SLSCopyManagedDisplaySpaces",
        (@convention(c) (Int32) -> Unmanaged<CFArray>?).self)
    private static let copyWindowSpaces = SkyLight.function("SLSCopySpacesForWindows",
        (@convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?).self)

    /// A space above every user space, the way the menu bar and the Dock work. Windows in it stay
    /// put while the user swipes between Spaces or enters full screen; a `.canJoinAllSpaces` window
    /// would slide away with the old space and reappear afterwards. Created once, on first use, and
    /// destroyed by the window server when the app exits.
    private static let top: UInt64 = {
        guard SkyLight.connection != 0,
              let create = SkyLight.function("SLSSpaceCreate", (@convention(c) (Int32, Int32, CFDictionary?) -> UInt64).self),
              let setLevel = SkyLight.function("SLSSpaceSetAbsoluteLevel", (@convention(c) (Int32, UInt64, Int32) -> Int32).self),
              let show = SkyLight.function("SLSShowSpaces", (@convention(c) (Int32, CFArray) -> Int32).self)
        else { return 0 }
        let id = create(SkyLight.connection, 1, nil)
        guard id != 0 else { return 0 }
        _ = setLevel(SkyLight.connection, id, 100)  // user spaces are at 0
        _ = show(SkyLight.connection, [id] as CFArray)
        return id
    }()

    /// Without the private space the window stays in the normal ones, thanks to `.canJoinAllSpaces`.
    static func raiseAboveAll(_ window: NSWindow) {
        if top != 0 { move(window, to: top) }
    }

    /// Moves a window to a space and out of any other. The call's return value isn't a status; use
    /// `contains` to check.
    static func move(_ window: NSWindow, to space: UInt64) {
        guard SkyLight.connection != 0, let addWindows else { return }
        _ = addWindows(SkyLight.connection, space, [window.windowNumber] as CFArray, 7)
    }

    /// Whether the window is in that space and in no other.
    static func contains(_ window: NSWindow, _ space: UInt64) -> Bool {
        let list = copyWindowSpaces?(SkyLight.connection, 7, [window.windowNumber] as CFArray)?.takeRetainedValue()
        return list as? [UInt64] == [space]
    }

    /// The full-screen spaces of each display, keyed by display UUID ("Main" when displays share spaces).
    static func fullScreen() -> [String: [UInt64]] {
        guard SkyLight.connection != 0,
              let displays = copyDisplaySpaces?(SkyLight.connection)?.takeRetainedValue() as? [[String: Any]]
        else { return [:] }
        var result: [String: [UInt64]] = [:]
        for display in displays {
            guard let id = display["Display Identifier"] as? String,
                  let spaces = display["Spaces"] as? [[String: Any]] else { continue }
            result[id] = spaces.filter { $0["type"] as? Int == 4 }.compactMap { $0["id64"] as? UInt64 }
        }
        return result
    }
}
