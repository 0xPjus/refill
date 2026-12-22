import AppKit
import SwiftUI

/// Draws the pictures inside a normal app life, so windows look active, then quits.
final class PreviewDelegate: NSObject, NSApplicationDelegate {
    private let folder: URL
    private let frames: Bool

    init(folder: URL, frames: Bool) {
        self.folder = folder
        self.frames = frames
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        Task { @MainActor in
            await PreviewRenderer.run(folder: folder, frames: frames)
            NSApp.terminate(nil)
        }
    }
}

/// Draws the pictures in the README with made-up numbers:
///
///     Refill.app/Contents/MacOS/Refill --render-previews <folder> [--frames]
@MainActor
enum PreviewRenderer {
    private static func snapshot(fiveHour: Double, weekly: Double, now: Date, minutesLeft: Double, extras: Bool = false) -> UsageSnapshot {
        var limits = [
            UsageLimit(id: "five_hour", title: "5-hour limit", shortTitle: "5h", percent: fiveHour,
                       resetsAt: now.addingTimeInterval(minutesLeft * 60)),
            UsageLimit(id: "seven_day", title: "Weekly limit", shortTitle: "W", percent: weekly,
                       resetsAt: now.addingTimeInterval((3 * 24 + 6) * 3600 + 240)),
        ]
        if extras {
            limits.append(UsageLimit(id: "extra_usage", title: "Extra usage", shortTitle: "Extra", percent: 22.5,
                                     resetsAt: nil, amountUsed: 4.5, amountLimit: 20))
        }
        return UsageSnapshot(limits: limits, fetchedAt: now)
    }

    /// 9:41 in the morning, whatever the clock says.
    private static let morning: Date = {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 12
        parts.day = 21
        parts.hour = 9
        parts.minute = 41
        return Calendar(identifier: .gregorian).date(from: parts) ?? Date()
    }()

    static func run(folder: URL, frames: Bool) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let now = morning
        let states: [(String, UsageSnapshot?)] = [
            ("normal", snapshot(fiveHour: 42, weekly: 31, now: now, minutesLeft: 133)),
            ("warning", snapshot(fiveHour: 78, weekly: 54, now: now, minutesLeft: 64)),
            ("critical", snapshot(fiveHour: 93, weekly: 71, now: now, minutesLeft: 26, extras: true)),
            ("signin", nil),
        ]
        for (name, state) in states {
            for (look, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
                await panel(state, appearance: appearance, to: folder.appendingPathComponent("panel-\(name)-\(look).png"))
                title(state, dark: look == "dark", to: folder.appendingPathComponent("title-\(name)-\(look).png"))
            }
        }
        if frames {
            writeFrames(to: folder)
        }
        print("previews written to \(folder.path)")
    }

    // MARK: - The real panel and menu bar text

    private static func panel(_ snapshot: UsageSnapshot?, appearance: NSAppearance.Name, to url: URL) async {
        let view = UsagePopover(store: .sample(snapshot), onSignIn: {}, onAbout: {}, onQuit: {}, fixedDate: morning)
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = PanelWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .seconds(0.8))
        capture(host, scale: max(2, window.backingScaleFactor), to: url)
        print("\(url.lastPathComponent): scale \(window.backingScaleFactor), key \(window.isKeyWindow)")
        window.orderOut(nil)
    }

    private static func title(_ snapshot: UsageSnapshot?, dark: Bool, to url: URL) {
        let shown = [snapshot?.fiveHour, snapshot?.weekly].compactMap { $0 }
        draw(AppDelegate.statusTitle(shown: shown, needsLogin: snapshot == nil, isLoading: false), dark: dark, to: url)
    }

    private static func draw(_ text: NSAttributedString, dark: Bool, to url: URL) {
        let size = NSSize(width: ceil(text.size().width) + 2, height: ceil(text.size().height))
        guard let bitmap = bitmap(size: size, scale: 4), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            text.draw(at: NSPoint(x: 1, y: 0))
        }
        NSGraphicsContext.restoreGraphicsState()
        write(bitmap, to: url)
    }

    // MARK: - The animation: a session that runs low, then refills

    private static let framesPerSecond = 30.0
    private static let loopLength = 9.0

    /// 5-hour usage over the loop: it climbs to 96%, waits, then drops to zero at the reset
    /// and starts climbing again.
    private static func fiveHour(at time: Double) -> Double {
        switch time {
        case ..<5.0:
            return 38 + 58 * ease(time / 5.0)
        case ..<5.9:
            return 96
        case ..<6.7:
            return 96 * (1 - ease((time - 5.9) / 0.8))
        default:
            // Back up to where the loop starts.
            return 38 * ease((time - 6.7) / (loopLength - 6.7))
        }
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
    }

    private static func writeFrames(to folder: URL) {
        let frames = folder.appendingPathComponent("frames", isDirectory: true)
        try? FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        let count = Int(loopLength * framesPerSecond)
        for frame in 0..<count {
            autoreleasepool {
                let time = Double(frame) / framesPerSecond
                let used = fiveHour(at: time)
                // The countdown runs with the usage: 3 h 48 m at the start, zero at the reset.
                let left: Double = time < 5.9 ? 228 * (1 - time / 5.9) : (time < 6.7 ? 300 : 300 - 72 * ((time - 6.7) / (loopLength - 6.7)))
                let weekly = 52 + 4 * min(1, time / 5.9)
                let now = morning
                let state = snapshot(fiveHour: used, weekly: time < 5.9 ? weekly : 56 - 4 * ease((time - 5.9) / 3.1), now: now, minutesLeft: left)
                let name = String(format: "%04d", frame)
                let rows = VStack(alignment: .leading, spacing: 14) {
                    ForEach(state.planLimits) { limit in
                        LimitRow(limit: limit, now: now)
                    }
                }
                .frame(width: 268)
                .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: rows)
                renderer.scale = 2.5
                renderer.isOpaque = false
                if let image = renderer.cgImage {
                    write(NSBitmapImageRep(cgImage: image), to: frames.appendingPathComponent("rows-\(name).png"))
                }
                let shown = [state.fiveHour, state.weekly].compactMap { $0 }
                draw(AppDelegate.statusTitle(shown: shown, needsLogin: false, isLoading: false), dark: true,
                     to: frames.appendingPathComponent("title-\(name).png"))
            }
        }
        print("frames: \(count) at \(Int(framesPerSecond)) per second")
    }

    // MARK: - Files

    private static func capture(_ view: NSView, scale: CGFloat, to url: URL) {
        guard let bitmap = bitmap(size: view.bounds.size, scale: scale) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        write(bitmap, to: url)
    }

    private static func bitmap(size: NSSize, scale: CGFloat) -> NSBitmapImageRep? {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        bitmap?.size = size
        return bitmap
    }

    private static func write(_ bitmap: NSBitmapImageRep, to url: URL) {
        do {
            try bitmap.representation(using: .png, properties: [:])?.write(to: url)
        } catch {
            print("couldn't save \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }
}

/// A borderless window that can still look active.
private final class PanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
