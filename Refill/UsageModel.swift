import AppKit
import Foundation
import SwiftUI

struct UsageLimit: Identifiable, Equatable {
    let id: String
    let title: String
    let shortTitle: String
    let percent: Double
    let resetsAt: Date?
    /// Dollars used and the dollar cap, when claude.ai reports them (extra usage).
    var amountUsed: Double? = nil
    var amountLimit: Double? = nil
    /// Sub-limits nested inside this one (for example a daily cap).
    var children: [UsageLimit] = []

    /// Plan limits (5-hour, weekly, per-model weekly) as opposed to extras.
    var isPlanLimit: Bool {
        id == "five_hour" || id.hasPrefix("seven_day")
    }

    var hasAmounts: Bool { amountUsed != nil && amountLimit != nil }
}

struct UsageSnapshot: Equatable {
    let limits: [UsageLimit]
    let fetchedAt: Date

    var fiveHour: UsageLimit? { limits.first { $0.id == "five_hour" } }
    var weekly: UsageLimit? { limits.first { $0.id == "seven_day" } }
    var planLimits: [UsageLimit] { limits.filter { $0.isPlanLimit } }
    var extras: [UsageLimit] { limits.filter { !$0.isPlanLimit } }
}

enum UsageLevel: Equatable {
    case normal, warning, critical

    init(percent: Double) {
        if percent >= 90 {
            self = .critical
        } else if percent >= 70 {
            self = .warning
        } else {
            self = .normal
        }
    }

    /// Bar colour in the popover: the mint of Refill's icon, then orange, then red.
    var barColor: Color {
        switch self {
        case .normal: return Color(nsColor: Self.mint)
        case .warning: return .orange
        case .critical: return .red
        }
    }

    private static let mint = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.27, green: 0.87, blue: 0.73, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.65, blue: 0.58, alpha: 1)
    }

    /// Text colour for the percentage in the menu bar.
    var statusColor: NSColor {
        switch self {
        case .normal: return .labelColor
        case .warning: return .systemOrange
        case .critical: return .systemRed
        }
    }
}

enum UsageParser {
    /// Turns claude.ai's usage JSON into a snapshot. Every top-level key whose value
    /// has a "utilization" number is treated as a limit (five_hour, seven_day, ...).
    static func parse(_ object: [String: Any], fetchedAt: Date = Date()) -> UsageSnapshot {
        var limits: [UsageLimit] = []
        for (key, value) in object {
            guard let dict = value as? [String: Any],
                  let limit = makeLimit(key: key, dict: dict) else { continue }
            limits.append(limit)
        }
        // Plan limits always show; extras only while something has been used.
        let main = ["five_hour", "seven_day"]
        limits = limits.filter { main.contains($0.id) || $0.percent > 0 || ($0.amountUsed ?? 0) > 0 }
        limits.sort {
            let a = order($0.id), b = order($1.id)
            return a == b ? $0.id < $1.id : a < b
        }
        return UsageSnapshot(limits: limits, fetchedAt: fetchedAt)
    }

    /// Builds one limit from its JSON object. Accepts either a "utilization" percent,
    /// a used/cap dollar pair, or both. Returns nil when neither is present.
    private static func makeLimit(key: String, dict: [String: Any]) -> UsageLimit? {
        let amounts = dollarAmounts(in: dict)
        var reported = number(dict["utilization"])
        if reported == nil, let used = amounts?.used, let cap = amounts?.limit, cap > 0 {
            reported = used / cap * 100
        }
        guard let percent = reported else { return nil }

        // One level of nested sub-limits (for example a daily cap inside a larger one).
        var children: [UsageLimit] = []
        for (childKey, childValue) in dict {
            guard let childDict = childValue as? [String: Any],
                  let child = makeLimit(key: childKey, dict: childDict) else { continue }
            children.append(child)
        }
        children.sort { $0.id < $1.id }

        let names = displayNames(for: key)
        return UsageLimit(
            id: key,
            title: names.title,
            shortTitle: names.short,
            percent: min(max(percent, 0), 100),
            resetsAt: (dict["resets_at"] as? String).flatMap(parseDate),
            amountUsed: amounts?.used,
            amountLimit: amounts?.limit,
            children: children
        )
    }

    /// Looks for a "used" and a "limit" money value in a limit object. Field names
    /// aren't documented, so this matches common spellings; "*_cents" values are
    /// converted to dollars.
    private static func dollarAmounts(in dict: [String: Any]) -> (used: Double, limit: Double)? {
        var usedFound: Double?
        var limitFound: Double?
        for (key, value) in dict {
            let lower = key.lowercased()
            // Skip true/false flags (JSON booleans also arrive as NSNumber).
            if let flag = value as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() { continue }
            guard lower != "utilization", var amount = number(value) else { continue }
            if lower.contains("cents") || lower.contains("minor") { amount /= 100 }
            let isUsed = ["used", "spent", "consumed"].contains { lower.contains($0) }
            let isLimit = ["limit", "cap", "budget", "allowance", "max", "total"].contains { lower.contains($0) }
            if isUsed && !isLimit {
                usedFound = usedFound ?? amount
            } else if isLimit && !isUsed {
                limitFound = limitFound ?? amount
            }
        }
        guard let used = usedFound, let limit = limitFound else { return nil }
        return (used, limit)
    }

    private static func order(_ key: String) -> Int {
        switch key {
        case "five_hour": return 0
        case "seven_day": return 1
        default: return key.hasPrefix("seven_day") ? 2 : 3
        }
    }

    private static func number(_ any: Any?) -> Double? {
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) }
        return nil
    }

    static func displayNames(for key: String) -> (title: String, short: String) {
        switch key {
        case "five_hour": return ("5-hour limit", "5h")
        case "seven_day": return ("Weekly limit", "W")
        case "seven_day_opus": return ("Weekly · Opus", "Opus")
        case "seven_day_sonnet": return ("Weekly · Sonnet", "Sonnet")
        case "seven_day_oauth_apps": return ("Weekly · Apps", "Apps")
        case "extra_usage": return ("Extra usage", "Extra")
        case _ where key.contains("24") || key.contains("one_day") || key.contains("daily"):
            return ("24-hour limit", "24h")
        case _ where key.hasPrefix("seven_day_"):
            let model = key.dropFirst("seven_day_".count).replacingOccurrences(of: "_", with: " ").capitalized
            return ("Weekly · \(model)", model)
        default:
            // claude.ai's own name for it wouldn't mean anything to anyone.
            return ("Other limit", "Other")
        }
    }

    static func parseDate(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: string) { return date }
        // Handles fractional seconds longer than the formatter accepts (e.g. microseconds).
        let stripped = string.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return formatter.date(from: stripped)
    }
}

enum UsageFormat {
    static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    /// "$4.50 / $20" (cents dropped on whole-dollar amounts).
    static func dollars(used: Double, limit: Double) -> String {
        "\(money(used)) / \(money(limit))"
    }

    private static func money(_ value: Double) -> String {
        if value == value.rounded() { return "$\(Int(value))" }
        return String(format: "$%.2f", value)
    }

    static func countdown(to date: Date, now: Date = Date()) -> String {
        let seconds = Int(date.timeIntervalSince(now))
        if seconds <= 0 { return "now" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(max(minutes, 1))m"
    }

    static func clock(_ date: Date, now: Date = Date()) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    static func ago(_ date: Date, now: Date = Date()) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "just now" }
        if seconds < 3_600 { return "\(seconds / 60) min ago" }
        return "\(seconds / 3_600) h ago"
    }
}
