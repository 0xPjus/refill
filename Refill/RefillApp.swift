import AppKit
import SwiftUI

/// Refill lives in the menu bar only; there is no main window.
@main
enum RefillApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        // Draws the pictures in the README with made-up numbers, then quits.
        if let index = CommandLine.arguments.firstIndex(of: "--render-previews"), index + 1 < CommandLine.arguments.count {
            let previews = PreviewDelegate(
                folder: URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true),
                frames: CommandLine.arguments.contains("--frames")
            )
            app.delegate = previews
            app.setActivationPolicy(.regular)
            withExtendedLifetime(previews) {
                app.run()
            }
            return
        }
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
