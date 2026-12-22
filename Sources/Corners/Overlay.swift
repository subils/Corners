import AppKit

/// Click-through borderless window covering one corner of one area of the screen.
///
/// The window covers only the corner, not the whole screen. A full-screen window, even a
/// click-through one, is always under the cursor, and the window server wakes its owner on
/// every mouse move (measured: ~3,300 wakeups in 30 s of normal use, against ~30 for a
/// corner-sized window).
///
/// The corner is drawn by Core Animation itself, with Apple's continuous ("squircle") curve:
/// a layer as big as the area with a thick black border. Its outer edge sits out of sight and its
/// inner edge, `cornerRadius - borderWidth` = `radius`, is the rounded outline of the area. The
/// render server draws it on the GPU; the layer is only touched when something changes.
final class Overlay: NSWindow {
    static let allCorners: [CACornerMask] = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner,
                                             .layerMinXMinYCorner, .layerMaxXMinYCorner]
    static let topCorners = Array(allCorners.prefix(2))

    /// Where the window lives in the window server.
    enum Home: Equatable {
        case aboveSpaces         // fixed to the glass, over everything
        case fullScreen(UInt64)  // inside one full-screen space: slides with it, under the menu bar
    }

    let corner: CACornerMask
    private let home: Home
    private let edge = CALayer()
    private var settling: DispatchWorkItem?

    init(corner: CACornerMask, home: Home) {
        self.corner = corner
        self.home = home
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        sharingType = .none
        isReleasedWhenClosed = false
        animationBehavior = .none
        switch home {
        case .aboveSpaces:
            level = .screenSaver
            collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        case .fullScreen:
            level = NSWindow.Level(1)  // over the app (0), under the menu bar (24)
            collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        }
        edge.borderColor = .black
        edge.cornerCurve = .continuous
        edge.maskedCorners = corner
        let view = NSView()
        view.wantsLayer = true
        view.layer?.addSublayer(edge)
        contentView = view
    }

    /// Rounds this window's corner of `area` (in screen coordinates).
    func show(in area: NSRect, radius: CGFloat) {
        // The continuous curve meets the edges at ~1.53 r. Sized for the largest radius in the settings,
        // so changing it only touches the layer and never the window.
        let size = (max(radius, Settings.maxRadius) * 1.6).rounded(.up) + 2
        let left = !corner.isDisjoint(with: [.layerMinXMinYCorner, .layerMinXMaxYCorner])
        let bottom = !corner.isDisjoint(with: [.layerMinXMinYCorner, .layerMaxXMinYCorner])
        let box = NSRect(x: left ? area.minX : area.maxX - size, y: bottom ? area.minY : area.maxY - size,
                         width: size, height: size)
        let pad = radius * 2  // enough to push the layer's own outer rounding out of the window
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let moved = frame != box
        if moved { setFrame(box, display: false) }
        edge.frame = CGRect(x: area.minX - box.minX, y: area.minY - box.minY, width: area.width, height: area.height)
            .insetBy(dx: -pad, dy: -pad)
        edge.borderWidth = pad
        edge.cornerRadius = radius + pad
        CATransaction.commit()
        switch home {
        case .aboveSpaces:
            guard !isVisible else { return }
            orderFrontRegardless()
            Spaces.raiseAboveAll(self)
        case .fullScreen(let space):
            guard !isVisible || moved || !Spaces.contains(self, space) else { return }
            settling?.cancel()
            alphaValue = 0
            orderFrontRegardless()
            settle(in: space)
        }
    }

    /// Ordering a window in puts it in the current space, and AppKit only does so on a later turn of
    /// the run loop. So the window stays invisible, gets moved after that, and is shown once it's
    /// still in its space a moment later.
    private func settle(in space: UInt64, moves: Int = 0) {
        let step = DispatchWorkItem { [weak self] in
            guard let self, isVisible else { return }
            if moves > 0, Spaces.contains(self, space) {
                NSAnimationContext.runAnimationGroup { context in  // the app has just finished expanding: don't pop
                    context.duration = 0.12
                    self.animator().alphaValue = 1
                }
            } else if moves < 5 {
                Spaces.move(self, to: space)
                settle(in: space, moves: moves + 1)
            } else {
                orderOut(nil)
            }
        }
        settling = step
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: step)
    }

    // AppKit would otherwise push windows down to clear the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension NSScreen {
    private typealias GetCornerRadii = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Double>?,
        UnsafeMutablePointer<Double>?, UnsafeMutablePointer<Double>?, UnsafeMutablePointer<Double>?) -> Int32

    private static let getCornerRadii = SkyLight.function("SLSDisplayGetCornerRadii", GetCornerRadii.self)

    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// SkyLight's own record of the panel's physical corner radius (35.44 px on a MacBook Air M3),
    /// in points of the current display mode. 0 if the display has none (external monitors,
    /// letterboxed modes) or the system doesn't report it.
    var hardwareCornerRadius: CGFloat {
        guard let get = Self.getCornerRadii, let id = displayID else { return 0 }
        var a = 0.0, b = 0.0, c = 0.0, d = 0.0
        return get(id, &a, &b, &c, &d) == 0 ? max(a, b, c, d) : 0
    }

    /// What a full-screen app gets on a display with a notch: everything below the black band.
    /// Nil without a notch, where full-screen apps already reach the rounded corners of the screen.
    var fullScreenArea: NSRect? {
        guard safeAreaInsets.top > 0 else { return nil }
        var area = frame
        area.size.height = (area.height - safeAreaInsets.top).rounded(.down)  // windows sit on whole points
        return area
    }
}
