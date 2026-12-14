import Foundation

/// 与快照使用同一日历和时区。从月初翻页，避免月底跳过短月。
struct UsageMonth {
    let start: Date
    let id: String
    let title: String
    let leadingBlanks: Int
    let count: Int
    private let calendar: Calendar

    init(containing date: Date, calendar: Calendar = .current) {
        self.calendar = calendar
        let first = calendar.dateInterval(of: .month, for: date)?.start ?? date
        start = first
        id = String(DailyUsageStore.dayID(first, calendar: calendar).prefix(7))
        title = "\(calendar.component(.year, from: first))年\(calendar.component(.month, from: first))月"
        leadingBlanks = (calendar.component(.weekday, from: first) + 5) % 7
        count = calendar.range(of: .day, in: .month, for: first)?.count ?? 0
    }

    func shifted(_ months: Int) -> UsageMonth {
        UsageMonth(containing: calendar.date(byAdding: .month, value: months, to: start) ?? start,
                   calendar: calendar)
    }

    static func total(_ records: [DayUsage]) -> String {
        let values = records.compactMap(\.usedBytes)
        return values.isEmpty ? "—" : ByteFormat.detail(values.reduce(0, +))
    }

    // 固定分档，跨月时相同用量始终显示相同深浅。
    nonisolated static func level(_ bytes: Int64) -> Int {
        let halfGB: Int64 = 512 * 1024 * 1024
        switch bytes {
        case ...0: return 0
        case ..<halfGB: return 1
        case ..<(2 * halfGB): return 2
        case ..<(4 * halfGB): return 3
        case ..<(8 * halfGB): return 4
        default: return 5
        }
    }
}
