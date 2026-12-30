import AppKit
import SwiftUI

@main
struct YubiKeyTouchTests {
    @MainActor
    static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let launch = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: kAEOpenApplication,
                                            targetDescriptor: nil, returnID: -1, transactionID: 0)
        assert(!YubiKeyTouchMonitor.launchedAtLogin(nil))
        assert(!YubiKeyTouchMonitor.launchedAtLogin(launch))
        launch.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        assert(YubiKeyTouchMonitor.launchedAtLogin(launch))

        let event = #"{"eventMessage":"Time extension received"}"#
        assert(YubiKeyTouchMonitor.isTimeExtension(event))
        assert(!YubiKeyTouchMonitor.isTimeExtension("incomplete"))
        assert(!YubiKeyTouchMonitor.isTimeExtension(#"{"eventMessage":"ordinary card access"}"#))

        let screen = NSRect(x: -1680, y: 85, width: 1680, height: 990)
        var previous = NSSize.zero
        for size in TouchSize.allCases {
            let view = NSHostingView(rootView: YubiKeyTouchView(size: size, isPreview: false))
            let fit = view.fittingSize
            assert(fit.width > previous.width && fit.height > previous.height)
            previous = fit
            for position in TouchPosition.allCases {
                let frame = YubiKeyTouchMonitor.panelFrame(for: fit, in: screen, position: position,
                                                           systemCenterY: screen.midY + 60)
                assert(screen.contains(frame) && abs(frame.midX - screen.midX) < 0.01)
                switch position {
                case .top: assert(frame.minY > screen.midY)
                case .center: assert(abs(frame.midY - screen.midY - 60) < 0.01)
                case .bottom: assert(frame.maxY < screen.midY)
                }
            }
        }

        let monitor = YubiKeyTouchMonitor()
        assert(!monitor.registered && !monitor.listening)
        assert(monitor.applicationShouldTerminateAfterLastWindowClosed(app))
        func panels() -> [NSPanel] { app.windows.compactMap { $0 as? NSPanel }.filter(\.isVisible) }
        monitor.preview()
        let sample = panels().first!
        monitor.pulse()
        let window = panels().first!
        assert(window !== sample && panels().count == 1)
        monitor.preview()
        assert(panels() == [window])
        assert(window.styleMask.contains(.nonactivatingPanel) && !window.isKeyWindow)
        assert(window.ignoresMouseEvents)
        try await Task.sleep(for: .milliseconds(350))
        monitor.pulse()
        try await Task.sleep(for: .milliseconds(350))
        assert(panels() == [window])
        try await Task.sleep(for: .milliseconds(650))
        assert(panels().isEmpty)
    }
}
