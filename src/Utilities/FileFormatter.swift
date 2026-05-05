import Foundation

enum FileFormatter {

    // MARK: - Size

    static func formatSize(_ bytes: UInt64) -> String {
        if bytes == 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var unitIndex = 0
        while value >= 1024 && unitIndex < units.count - 1 {
            value /= 1024; unitIndex += 1
        }
        if unitIndex == 0 { return "\(bytes) B" }
        return value >= 100
            ? String(format: "%.0f %@", value, units[unitIndex])
            : String(format: "%.1f %@", value, units[unitIndex])
    }

    // MARK: - Date

    private static let relativeFmt: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated; return f
    }()
    private static let shortFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMM d, HH:mm"; return f
    }()
    private static let yearFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMM d, yyyy"; return f
    }()
    private static let absoluteFmt: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short; return f
    }()

    static func formatDate(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let age = Date().timeIntervalSince(date)
        if age < 60 * 60 * 24 * 7  { return relativeFmt.localizedString(for: date, relativeTo: Date()) }
        if age < 60 * 60 * 24 * 365 { return shortFmt.string(from: date) }
        return yearFmt.string(from: date)
    }

    static func formatDateAbsolute(_ date: Date?) -> String {
        guard let date = date else { return "" }
        return absoluteFmt.string(from: date)
    }
}
