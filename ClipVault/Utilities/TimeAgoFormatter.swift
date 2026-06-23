// MARK: - TimeAgoFormatter.swift

import Foundation

struct TimeAgoFormatter {
    static func string(from date: Date) -> String {
        let s = Int(-date.timeIntervalSinceNow)
        switch s {
        case 0..<60:      return "just now"
        case 60..<3600:   return "\(s / 60)m ago"
        case 3600..<86400: return "\(s / 3600)h ago"
        case 86400..<604800:
            let d = s / 86400
            return d == 1 ? "yesterday" : "\(d)d ago"
        default:
            let f = DateFormatter()
            f.dateStyle = .short; f.timeStyle = .none
            return f.string(from: date)
        }
    }
}
