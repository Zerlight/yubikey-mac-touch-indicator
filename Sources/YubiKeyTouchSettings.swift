import AppKit
import SwiftUI
import ServiceManagement

enum TouchPosition: String, CaseIterable {
    case top, center, bottom
}

enum TouchSize: String, CaseIterable {
    case small, medium, large
}

struct TouchPreferences {
    var position: TouchPosition
    var size: TouchSize

    fileprivate static let positionKey = "YubiKeyTouchPosition"
    fileprivate static let sizeKey = "YubiKeyTouchSize"

    static var current: TouchPreferences {
        let defaults = UserDefaults.standard
        return TouchPreferences(
            position: defaults.string(forKey: positionKey).flatMap(TouchPosition.init(rawValue:)) ?? .center,
            size: defaults.string(forKey: sizeKey).flatMap(TouchSize.init(rawValue:)) ?? .medium
        )
    }
}

private struct TouchSettingsView: View {
    @AppStorage(TouchPreferences.positionKey, store: .standard) private var position = TouchPosition.center
    @AppStorage(TouchPreferences.sizeKey, store: .standard) private var size = TouchSize.medium
    @ObservedObject var monitor: YubiKeyTouchMonitor

    private var status: String {
        if monitor.listening { return String(localized: "touch.active", defaultValue: "Listening") }
        switch monitor.status {
        case .requiresApproval: return String(localized: "touch.approval", defaultValue: "Approval required")
        case .enabled: return String(localized: "touch.stopped", defaultValue: "Listening paused")
        default: return String(localized: "touch.inactive", defaultValue: "Not registered")
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 48, height: 48)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "touch.background", defaultValue: "Background monitoring and login"))
                        .font(.headline)
                    HStack(spacing: 6) {
                        Circle().fill(monitor.listening ? Color.green : Color.secondary).frame(width: 7, height: 7)
                        Text(status).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            Form {
                Picker(String(localized: "touch.settings.position", defaultValue: "Position"), selection: $position) {
                    Text(String(localized: "touch.settings.position.top", defaultValue: "Top")).tag(TouchPosition.top)
                    Text(String(localized: "touch.settings.position.center", defaultValue: "Center")).tag(TouchPosition.center)
                    Text(String(localized: "touch.settings.position.bottom", defaultValue: "Bottom")).tag(TouchPosition.bottom)
                }
                Picker(String(localized: "touch.settings.size", defaultValue: "Size"), selection: $size) {
                    Text(String(localized: "touch.settings.size.small", defaultValue: "Small")).tag(TouchSize.small)
                    Text(String(localized: "touch.settings.size.medium", defaultValue: "Medium")).tag(TouchSize.medium)
                    Text(String(localized: "touch.settings.size.large", defaultValue: "Large")).tag(TouchSize.large)
                }
            }
            .formStyle(.columns)
            .pickerStyle(.segmented)

            Divider()

            HStack {
                if monitor.registered {
                    Button(String(localized: "touch.remove", defaultValue: "Remove"), action: monitor.remove)
                } else {
                    Button(String(localized: "touch.register", defaultValue: "Register & Start"), action: monitor.register)
                }
                Spacer()
                if monitor.status == .requiresApproval {
                    Button(String(localized: "touch.allow", defaultValue: "Open Login Items")) {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
                Button(String(localized: "touch.settings.preview", defaultValue: "Preview"), action: monitor.preview)
            }
        }
        .frame(width: 356)
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
    }
}

private final class TouchSettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class YubiKeyTouchSettings {
    private static let window: TouchSettingsWindow = {
        let window = TouchSettingsWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                         backing: .buffered, defer: false)
        window.title = String(localized: "touch.settings.title", defaultValue: "YubiKey Touch Indicator")
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        return window
    }()

    static func show(monitor: YubiKeyTouchMonitor) {
        let view = NSHostingView(rootView: TouchSettingsView(monitor: monitor))
        window.contentView = view
        window.setContentSize(view.fittingSize)
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
