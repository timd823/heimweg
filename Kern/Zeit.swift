import Foundation

/// Uhrzeiten und Dauern so, wie sie in der App stehen.
enum Zeit {
    /// Liest "2026-12-30T22:41:00Z" und "2026-12-30T23:41:00+01:00", mit oder ohne Sekundenbruchteile.
    static func lesen(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: text)
    }

    /// So erwarten es die Dienste, immer in UTC.
    static func schreiben(_ zeit: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: zeit)
    }

    static func uhr(_ zeit: Date, _ zone: TimeZone = .current) -> String {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = zone
        let t = k.dateComponents([.hour, .minute], from: zeit)
        return String(format: "%02d:%02d", t.hour ?? 0, t.minute ?? 0)
    }

    /// "8 Min", "1 Std 5 Min", "2 Std"
    static func dauer(_ sekunden: TimeInterval) -> String {
        let min = max(0, Int((sekunden / 60).rounded()))
        if min < 60 { return "\(min) Min" }
        return min % 60 == 0 ? "\(min / 60) Std" : "\(min / 60) Std \(min % 60) Min"
    }
}
