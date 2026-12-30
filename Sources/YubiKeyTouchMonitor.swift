import AppKit
import IOKit
import SwiftUI
import ServiceManagement

@MainActor
final class YubiKeyTouchMonitor: NSObject, NSApplicationDelegate, ObservableObject {
    private var reader: Process?
    // Only an active hardware request can skip the device check on later pulses.
    private var panel: NSPanel?
    private var transientPanel: NSPanel? // Preview or fading out.
    private var expiry: Task<Void, Never>?

    private static let extensionMessage = "Time extension received"
    private static let predicate = """
    processImagePath == "/System/Library/CryptoTokenKit/usbsmartcardreaderd.slotd/Contents/MacOS/usbsmartcardreaderd" AND \
    subsystem == "com.apple.CryptoTokenKit" AND eventMessage == "\(extensionMessage)"
    """

    @Published private(set) var status: SMAppService.Status = .notRegistered
    @Published private(set) var listening = false
    private lazy var loginItem = SMAppService.mainApp
    private var bundleWatcher: BundleWatcher?

    static func launchedAtLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
            || event?.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let login = Self.launchedAtLogin(NSAppleEventManager.shared().currentAppleEvent)
        bundleWatcher = BundleWatcher(Bundle.main.bundleURL) { [weak self] in
            guard let self else { return }
            if self.registered {
                do { try self.loginItem.unregister() }
                catch { fputs("Cannot remove the login item.\n", stderr) }
            }
            NSApp.terminate(nil)
        }
        refresh()
        if !login { YubiKeyTouchSettings.show(monitor: self) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        refresh()
        YubiKeyTouchSettings.show(monitor: self)
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        refresh()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !registered
    }

    func applicationWillTerminate(_ notification: Notification) {
        stop()
    }

    var registered: Bool { status == .enabled || status == .requiresApproval }

    func register() {
        do {
            if !registered { try loginItem.register() }
        } catch {
            if loginItem.status != .requiresApproval { NSAlert(error: error).runModal() }
        }
        refresh()
        if status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    func remove() {
        do {
            try loginItem.unregister()
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
    }

    private func refresh() {
        status = loginItem.status
        guard status == .enabled else { stop(); return }
        guard reader == nil else { return }
        let stream = Process()
        let pipe = Pipe()
        stream.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        stream.arguments = ["stream", "--style", "ndjson", "--level", "debug", "--predicate", Self.predicate]
        stream.standardInput = FileHandle.nullDevice
        stream.standardOutput = pipe
        do {
            try stream.run()
        } catch {
            NSAlert(error: error).runModal()
            return
        }
        reader = stream
        listening = true
        Task { [weak self] in
            do {
                for try await line in pipe.fileHandleForReading.bytes.lines where Self.isTimeExtension(line) {
                    guard let self, self.reader === stream else { return }
                    if self.panel != nil || Self.hasYubiKey() { self.pulse() }
                }
            } catch {
                fputs("Cannot read smart card events.\n", stderr)
            }
            guard let self, self.reader === stream else { return }
            self.listening = false
            // Throttle restarts if the system log stream becomes unavailable.
            try? await Task.sleep(for: .seconds(5))
            guard self.reader === stream else { return }
            self.stop()
            self.refresh()
        }
    }

    private func stop() {
        guard let stream = reader else { return }
        reader = nil
        listening = false
        if stream.isRunning { stream.terminate() }
        expiry?.cancel()
        panel?.close()
        panel = nil
        transientPanel?.close()
        transientPanel = nil
    }

    private static func hasYubiKey() -> Bool {
        let match = ["IOProviderClass": "IOUSBHostDevice", "IOPropertyMatch": ["idVendor": 0x1050]] as CFDictionary
        let device = IOServiceGetMatchingService(kIOMainPortDefault, match)
        guard device != IO_OBJECT_NULL else { return false }
        IOObjectRelease(device)
        return true
    }

    static func isTimeExtension(_ line: String) -> Bool {
        struct Event: Decodable { let eventMessage: String }
        let event = try? JSONDecoder().decode(Event.self, from: Data(line.utf8))
        return event?.eventMessage == extensionMessage
    }

    func pulse() {
        if panel == nil { panel = show(isPreview: false) }
        // Allow two reader intervals (~287 ms each) before hiding a pending request.
        dismiss(after: .milliseconds(600))
    }

    func preview() {
        guard panel == nil else { return }
        transientPanel = show(isPreview: true)
        dismiss(after: .milliseconds(2500))
    }

    private func dismiss(after delay: Duration) {
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: delay, tolerance: .milliseconds(20))
            guard !Task.isCancelled, let self, let window = self.panel ?? self.transientPanel else { return }
            self.panel = nil
            self.transientPanel = window
            window.animationBehavior = .none
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                await NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.12
                    window.animator().alphaValue = 0
                }
            }
            guard !Task.isCancelled else { return }
            window.close()
            self.transientPanel = nil
        }
    }

    nonisolated static func panelFrame(for size: NSSize, in area: NSRect, position: TouchPosition,
                                       systemCenterY: CGFloat? = nil) -> NSRect {
        let width = min(size.width, area.width)
        let height = min(size.height, area.height)
        let inset = min(32, (area.height - height) / 2)
        let y: CGFloat
        switch position {
        case .top: y = area.maxY - height - inset
        case .center: y = min(max((systemCenterY ?? area.midY) - height / 2, area.minY), area.maxY - height)
        case .bottom: y = area.minY + inset
        }
        return NSRect(x: area.midX - width / 2, y: y, width: width, height: height)
    }

    private func show(isPreview: Bool) -> NSPanel {
        let animate = transientPanel == nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        transientPanel?.animationBehavior = .none
        transientPanel?.close()
        transientPanel = nil

        let preferences = TouchPreferences.current
        let view = NSHostingView(rootView: YubiKeyTouchView(size: preferences.size, isPreview: isPreview))
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        let window = NSPanel(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false, screen: screen)
        window.animationBehavior = animate ? .alertPanel : .none
        window.backgroundColor = .clear
        window.isOpaque = false
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.hidesOnDeactivate = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.contentView = view
        if let screen {
            if preferences.position == .center { window.center() }
            let frame = Self.panelFrame(for: window.frame.size, in: screen.visibleFrame, position: preferences.position,
                                        systemCenterY: window.screen == screen ? window.frame.midY : nil)
            window.setFrame(frame, display: false)
        }
        window.orderFrontRegardless()
        guard !isPreview else { return window }
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
            .announcement: YubiKeyTouchView.title,
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
        return window
    }
}
