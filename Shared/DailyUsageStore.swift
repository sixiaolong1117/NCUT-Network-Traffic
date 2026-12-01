import Foundation
import Combine
import os

private let dailyLog = Logger(subsystem: "sixiaolong.NCUT-Network-Traffic", category: "daily")

/// 按日统计：保存官网总剩余流量快照，用「前一日末次 - 当日末次」算用量。
/// 不碰本机网卡计数，多设备共享账号算的是账号总量。
struct DaySnapshot: Codable {
    let lastRemain: Int64
    // 旧快照缺少此字段，只记录了普通剩余流量。
    let includesPackage: Bool?
    /// 当日首次快照：1 日配额重置后，首快照≈新配额，首-末即为重置日用量。
    /// nil = 升级前旧数据，无日内基线。
    let firstRemain: Int64?
    /// 当日记录次数：区分“单快照（算不出）”和“多次快照但零用量”。
    /// nil = 升级前旧数据，按 1 次算。
    let samples: Int?

    func previousRemain(from previous: DaySnapshot?) -> Int64? {
        guard let previous, previous.includesPackage == includesPackage else { return nil }
        return previous.lastRemain
    }
}

struct DayUsage: Identifiable {
    let dayID: String // yyyy-MM-dd
    let date: Date
    /// nil = 当天无快照或无前一天基线，算不出
    let usedBytes: Int64?
    /// 中间缺天（关机/离线），用量含多天，需标记估算
    let isEstimate: Bool
    /// remain 变大：充值/套餐重置，当天用量记 0
    let isReset: Bool
    /// 跨月配额重置标记
    let isMonthlyReset: Bool
    let resetGainBytes: Int64

    var id: String { dayID }
}

@MainActor
final class DailyUsageStore: ObservableObject {
    @Published private(set) var snapshots: [String: DaySnapshot] = [:]

    /// 写盘串行队列：内存更新仍在 MainActor 同步做，JSON 编码 + 文件写入扔后台，
    /// 避免每 5 分钟一次的同步 IO 掉帧。
    private static let ioQueue = DispatchQueue(label: "sixiaolong.NCUT-Network-Traffic.daily-io", qos: .utility)

    // ponytail: 不缓存 Calendar，改系统时区后下次调用即按新时区切天。
    private var calendar: Calendar { .current }

    init() {
        snapshots = Self.load()
        #if DEBUG
        let failures = Self.runSelfCheck()
        if !failures.isEmpty {
            dailyLog.error("selfCheck 失败: \(failures.joined(separator: "; "))")
        }
        #endif
    }

    // MARK: - record

    func record(totalRemainBytes: Int64, at date: Date = Date()) {
        guard totalRemainBytes >= 0 else { return }
        let id = Self.dayID(date, calendar: calendar)
        if let cur = snapshots[id], cur.includesPackage == true {
            // 值没变且已有≥2 样本：首末无变化，跳过写盘/UI，一天最多为 1→2 多写一次。
            if cur.lastRemain == totalRemainBytes, (cur.samples ?? 1) >= 2 { return }
            snapshots[id] = DaySnapshot(lastRemain: totalRemainBytes, includesPackage: true,
                                        firstRemain: cur.firstRemain ?? cur.lastRemain,
                                        samples: (cur.samples ?? 1) + 1)
        } else {
            // 新的一天（或旧格式快照）：首快照即日内基线。
            snapshots[id] = DaySnapshot(lastRemain: totalRemainBytes, includesPackage: true,
                                        firstRemain: totalRemainBytes, samples: 1)
        }
        Self.saveAsync(snapshots)
    }

    // MARK: - query

    /// 某日用量 = 前一个有快照日的末次 - 当日末次
    func usage(for dayID: String) -> DayUsage? {
        guard let cur = snapshots[dayID] else { return nil }
        let sorted = snapshots.keys.sorted()
        let prevID = Self.previousID(before: dayID, in: sorted)
        return Self.makeUsage(dayID: dayID, curRemain: cur.lastRemain, curFirstRemain: cur.firstRemain,
                              samples: cur.samples ?? 1,
                             prevID: prevID, prevRemain: cur.previousRemain(from: prevID.flatMap { snapshots[$0] }),
                             calendar: calendar)
    }

    /// 纯函数，方便单测/人肉验算。算例（remain 单位 GB）：
    /// 1. 正常：prev=50, cur=48 → 用量 2，非估算；
    /// 2. 缺 3 天：prev=50（3 天前）, cur=44 → 用量 6，isEstimate=true；
    /// 3. 充值：prev=10, cur=60 → 用量 0，isReset=true，resetGain=50；
    /// 4. 首日：prev=nil → 用量 nil（无基线）；
    /// 5. 跨月：上月基线作废，改用当日首快照(≈新配额)：first=80, cur=79 → 用量 1，
    ///    isMonthlyReset=true；单快照（samples<2）仍算不出，用量 nil。
    /// 纯函数，特意 nonisolated：不碰任何 Actor 状态，可在单测/后台任意调用。
    nonisolated static func makeUsage(dayID: String, curRemain: Int64, curFirstRemain: Int64? = nil, samples: Int = 1, prevID: String?, prevRemain: Int64?, calendar: Calendar = .current) -> DayUsage? {
        guard let date = Self.date(dayID, calendar: calendar) else { return nil }
        guard let prevID, let prev = prevRemain,
              let prevDate = Self.date(prevID, calendar: calendar)
        else {
            return DayUsage(dayID: dayID, date: date, usedBytes: nil, isEstimate: false, isReset: false, isMonthlyReset: false, resetGainBytes: 0)
        }
        // 跨月：配额按月重置，上月基线作废，跨月差值无意义。
        // 当日首快照≈新配额（开机即查，首快照接近 0 点），日内首-末即为重置日用量；
        // 当天只采到一个快照时仍算不出，诚实记 nil。
        // shortcut: 0 点到首快照之间的用量没采到，1 日用量为下限（通常差几十 MB），等 portal 字段摸清后再校准。
        if String(prevID.prefix(7)) != String(dayID.prefix(7)) {
            if let first = curFirstRemain, samples >= 2 {
                let intraday = first - curRemain
                if intraday < 0 {
                    return DayUsage(dayID: dayID, date: date, usedBytes: 0, isEstimate: false, isReset: true, isMonthlyReset: true, resetGainBytes: -intraday)
                }
                return DayUsage(dayID: dayID, date: date, usedBytes: intraday, isEstimate: false, isReset: false, isMonthlyReset: true, resetGainBytes: 0)
            }
            return DayUsage(dayID: dayID, date: date, usedBytes: nil, isEstimate: false, isReset: false, isMonthlyReset: true, resetGainBytes: 0)
        }
        let diff = prev - curRemain
        if diff < 0 {
            return DayUsage(dayID: dayID, date: date, usedBytes: 0, isEstimate: false, isReset: true, isMonthlyReset: false, resetGainBytes: -diff)
        }
        let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: prevDate), to: calendar.startOfDay(for: date)).day ?? 1
        return DayUsage(dayID: dayID, date: date, usedBytes: diff, isEstimate: gap > 1, isReset: false, isMonthlyReset: false, resetGainBytes: 0)
    }

    /// 有序数组里找严格小于 dayID 的最大元素（二分，O(log n)）。
    /// 调用方保证 ids 已排序；dayID 格式为 yyyy-MM-dd，字典序即时间序。
    /// nonisolated：纯函数，方便单测与后台调用。
    nonisolated static func previousID(before dayID: String, in sortedIDs: [String]) -> String? {
        var lo = 0
        var hi = sortedIDs.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if sortedIDs[mid] < dayID {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        let idx = lo - 1
        guard idx >= 0 else { return nil }
        return sortedIDs[idx]
    }

    /// 含今天在内的最近 n 天（左老右新），无快照的天用量为 nil
    func recentDays(_ n: Int = 7, endingAt date: Date = Date()) -> [DayUsage] {
        let sorted = snapshots.keys.sorted()
        let start = calendar.startOfDay(for: date)
        return (0..<n).compactMap { offset in
            let d = calendar.date(byAdding: .day, value: -(n - 1 - offset), to: start)
            guard let d else { return nil }
            let id = Self.dayID(d, calendar: calendar)
            // 有快照就走 usage()，无快照占位（图表断档）
            if let cur = snapshots[id] {
                let prevID = Self.previousID(before: id, in: sorted)
                return Self.makeUsage(dayID: id, curRemain: cur.lastRemain, curFirstRemain: cur.firstRemain,
                                      samples: cur.samples ?? 1, prevID: prevID,
                                      prevRemain: cur.previousRemain(from: prevID.flatMap { snapshots[$0] }),
                                      calendar: calendar)
            }
            return DayUsage(dayID: id, date: d, usedBytes: nil, isEstimate: false, isReset: false, isMonthlyReset: false, resetGainBytes: 0)
        }
    }

    /// 按月倒序分组，只含 有快照 的天。一次排序顺序走，O(n)。
    func monthlyGroups() -> [(monthID: String, days: [DayUsage])] {
        let ids = snapshots.keys.sorted()
        var usages: [DayUsage] = []
        usages.reserveCapacity(ids.count)
        var prevID: String?
        var previous: DaySnapshot?
        for id in ids {
            guard let cur = snapshots[id] else { continue }
            // 只有当天 id 合法才推进 prev：坏 key 不配当别人的基线，否则连带毒死后一天。
            if let u = Self.makeUsage(dayID: id, curRemain: cur.lastRemain, curFirstRemain: cur.firstRemain, samples: cur.samples ?? 1, prevID: prevID,
                                      prevRemain: cur.previousRemain(from: previous), calendar: calendar) {
                usages.append(u)
                prevID = id
                previous = cur
            }
        }
        // 倒序按月分组，字典收拢 O(n)
        var byMonth: [String: [DayUsage]] = [:]
        for u in usages.reversed() {
            byMonth[String(u.dayID.prefix(7)), default: []].append(u) // yyyy-MM
        }
        return byMonth.keys.sorted(by: >).map { (monthID: $0, days: byMonth[$0] ?? []) }
    }

    // MARK: - dayID

    nonisolated static func isValidDayID(_ dayID: String) -> Bool {
        date(dayID) != nil
    }

    #if DEBUG
    /// 启动即验算，release 零成本。返回失败用例描述（空 = 全过）。
    /// 覆盖：正常 / 缺天估算 / 月内充值 / 首日无基线 / 跨月单快照 / 跨月日内 / 跨月零用 / 跨月叠充值。
    /// 同一份断言见 NCUTNetworkTrafficTests，便于 CI 单测；此处保留轻量自检兜底。
    @discardableResult
    nonisolated static func runSelfCheck() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ cond: @autoclosure () -> Bool) {
            if !cond() { failures.append(name) }
        }
        let G: Int64 = 1024 * 1024 * 1024
        let ok = makeUsage(dayID: "2026-11-02", curRemain: 48 * G, prevID: "2026-11-01", prevRemain: 50 * G)
        check("正常", ok?.usedBytes == 2 * G && ok?.isEstimate == false && ok?.isReset == false && ok?.isMonthlyReset == false)
        let gap = makeUsage(dayID: "2026-11-04", curRemain: 44 * G, prevID: "2026-11-01", prevRemain: 50 * G)
        check("缺天估算", gap?.usedBytes == 6 * G && gap?.isEstimate == true && gap?.isMonthlyReset == false)
        let reset = makeUsage(dayID: "2026-11-02", curRemain: 60 * G, prevID: "2026-11-01", prevRemain: 10 * G)
        check("月内充值", reset?.usedBytes == 0 && reset?.isReset == true && reset?.isMonthlyReset == false && reset?.resetGainBytes == 50 * G)
        let first = makeUsage(dayID: "2026-11-01", curRemain: 50 * G, prevID: nil, prevRemain: nil)
        check("首日无基线", first?.usedBytes == nil && first?.isMonthlyReset == false)
        let crossSingle = makeUsage(dayID: "2026-12-01", curRemain: 79 * G, prevID: "2026-11-30", prevRemain: 20 * G)
        check("跨月单快照", crossSingle?.usedBytes == nil && crossSingle?.isReset == false && crossSingle?.isMonthlyReset == true)
        let crossDay = makeUsage(dayID: "2026-12-01", curRemain: 79 * G, curFirstRemain: 80 * G, samples: 12, prevID: "2026-11-30", prevRemain: 20 * G)
        check("跨月日内", crossDay?.usedBytes == 1 * G && crossDay?.isReset == false && crossDay?.isMonthlyReset == true)
        let crossZero = makeUsage(dayID: "2026-12-01", curRemain: 80 * G, curFirstRemain: 80 * G, samples: 5, prevID: "2026-11-30", prevRemain: 20 * G)
        check("跨月零用", crossZero?.usedBytes == 0 && crossZero?.isReset == false && crossZero?.isMonthlyReset == true)
        let crossRecharge = makeUsage(dayID: "2026-12-01", curRemain: 85 * G, curFirstRemain: 79 * G, samples: 4, prevID: "2026-11-30", prevRemain: 20 * G)
        check("跨月叠充值", crossRecharge?.usedBytes == 0 && crossRecharge?.isReset == true && crossRecharge?.isMonthlyReset == true && crossRecharge?.resetGainBytes == 6 * G)
        let prev = previousID(before: "2026-11-03", in: ["2026-11-01", "2026-11-02", "2026-11-04"])
        check("二分前驱", prev == "2026-11-02")
        check("非法 dayID", date("not-a-date") == nil && !isValidDayID("not-a-date"))
        return failures
    }

    /// 兼容旧入口：历史 assert 写法保留语义，失败时在 DEBUG 报日志而非直接崩溃。
    nonisolated static func selfCheck() {
        let failures = runSelfCheck()
        for f in failures {
            dailyLog.error("selfCheck 用例失败: \(f)")
        }
    }
    #endif

    nonisolated static func dayID(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    nonisolated static func date(_ dayID: String, calendar: Calendar = .current) -> Date? {
        let p = dayID.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        guard let d = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return nil }
        // 往返校验：防止 "2026-13-99" 这类被 Calendar 归一化成合法日期。
        guard Self.dayID(d, calendar: calendar) == dayID else { return nil }
        return d
    }

    // MARK: - persistence

    static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("NCUT Network Traffic/daily.json")
    }

    private static func load() -> [String: DaySnapshot] {
        // 旧文件含 firstRemain/samples/updatedAt 等多余键：Codable 默认忽略未知键，直接兼容。
        guard let url = fileURL,
              let data = try? Data(contentsOf: url) else { return [:] }
        do {
            let d = try JSONDecoder().decode([String: DaySnapshot].self, from: data)
            // 清洗坏 key：坏 key 不配当基线，也不配进分组。
            return d.filter { isValidDayID($0.key) }
        } catch {
            // 文件损坏不再静默丢弃：改名备份，留待人肉恢复。
            let backup = url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.moveItem(at: url, to: backup)
            dailyLog.error("daily.json 损坏，已备份到 \(backup.lastPathComponent)，历史从空重建")
            return [:]
        }
    }

    private static func saveAsync(_ snapshots: [String: DaySnapshot]) {
        guard let url = fileURL else { return }
        ioQueue.async {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(snapshots)
                try data.write(to: url, options: .atomic)
            } catch {
                dailyLog.error("daily.json 写盘失败: \(error.localizedDescription)")
            }
            // shortcut: 数据量小（一天一条）无需限流/压缩。
        }
    }
}
