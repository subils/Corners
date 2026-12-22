import ServiceManagement
import SwiftUI

/// The only interface of the app: opened by launching Corners again while it's running.
struct SettingsView: View {
    @Bindable var settings: Settings
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("Rounded corners", isOn: $settings.enabled)
                }
                Section {
                    Toggle(isOn: $settings.fullScreen) {
                        Text("Full-screen apps")
                        Text("Rounds their top corners too, below the notch.")
                    }
                    LabeledContent("Corners") { CornerPicker(corners: $settings.corners) }
                }
                .disabled(!settings.enabled)
                Section {
                    Toggle(isOn: $settings.matchDisplay) {
                        Text("Match the display")
                        Text("Uses the exact radius of your Mac’s screen.")
                    }
                    LabeledContent("Radius") {
                        HStack(spacing: 10) {
                            Slider(value: radius, in: 0...Settings.maxRadius).labelsHidden().accessibilityLabel("Radius")
                            Text(String(format: "%.1f pt", radius.wrappedValue))
                                .monospacedDigit().foregroundStyle(.secondary)
                                .frame(width: 52, alignment: .trailing)
                        }
                        .frame(width: 230)
                    }
                }
                .disabled(!settings.enabled)
                Section {
                    Toggle(isOn: $settings.inScreenshots) {
                        Text("Show in screenshots")
                        Text("Turn on if your screenshot tool freezes the screen and the corners vanish.")
                    }
                    Toggle(isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin)) {
                        Text("Open at login")
                        if let loginError { Text(loginError).foregroundStyle(.red) }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("Corners keeps running when you close this window.\nOpen the app again to come back here.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize()
                Spacer()
                Button("Quit Corners") { NSApp.terminate(nil) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: 480)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin = SMAppService.mainApp.status == .enabled  // it can be changed in System Settings
        }
    }

    /// Shows the radius in use; dragging takes manual control, in whole points.
    private var radius: Binding<Double> {
        Binding(get: { settings.matchDisplay ? settings.displayRadius : settings.radius }, set: { value in
            let value = value.rounded()
            if value != settings.radius { settings.radius = value }
            if settings.matchDisplay { settings.matchDisplay = false }
        })
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// A small screen whose four corners are buttons.
private struct CornerPicker: View {
    @Binding var corners: CACornerMask

    private static let items: [(name: String, corner: CACornerMask, alignment: Alignment)] = [
        ("Top left", .layerMinXMaxYCorner, .topLeading), ("Top right", .layerMaxXMaxYCorner, .topTrailing),
        ("Bottom left", .layerMinXMinYCorner, .bottomLeading), ("Bottom right", .layerMaxXMinYCorner, .bottomTrailing),
    ]

    var body: some View {
        ZStack {
            shape.fill(.quaternary)
            shape.strokeBorder(.tertiary)
            ForEach(Self.items, id: \.name) { item in
                let on = corners.contains(item.corner)
                Button { corners.formSymmetricDifference(item.corner) } label: {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .font(.system(size: 14))
                        .frame(width: 32, height: 30)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(item.name)
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(on ? .isSelected : [])
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: item.alignment)
            }
        }
        .frame(width: 116, height: 74)
        .animation(.snappy(duration: 0.2), value: corners.rawValue)
    }

    private var shape: UnevenRoundedRectangle {
        func r(_ corner: CACornerMask) -> CGFloat { corners.contains(corner) ? 14 : 2 }
        return UnevenRoundedRectangle(topLeadingRadius: r(.layerMinXMaxYCorner), bottomLeadingRadius: r(.layerMinXMinYCorner),
                                      bottomTrailingRadius: r(.layerMaxXMinYCorner), topTrailingRadius: r(.layerMaxXMaxYCorner),
                                      style: .continuous)
    }
}
