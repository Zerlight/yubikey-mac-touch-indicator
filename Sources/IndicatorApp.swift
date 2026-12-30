import AppKit

@main
struct IndicatorApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.disableRelaunchOnLogin()
        let monitor = YubiKeyTouchMonitor()
        app.delegate = monitor
        let signals = [SIGTERM, SIGINT].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { app.terminate(nil) }
            source.resume()
            return source
        }
        withExtendedLifetime((monitor, signals)) { app.run() }
    }
}
