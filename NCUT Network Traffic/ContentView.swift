import SwiftUI
import AppKit
import ServiceManagement

struct ContentView: View {
    @EnvironmentObject var store: TrafficStore
    @Environment(\.colorScheme) private var scheme
    @State private var showingCalendar = true
    @State private var calendarPage: UsageMonth?
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    private static let posix = Locale(identifier: "en_US_POSIX")
    private var accent: Color {
        scheme == .dark ? Color(red: 1, green: 0.54, blue: 0.72) : Color(red: 0.55, green: 0.09, blue: 0.32)
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            switch store.status {
            case .ok:
                if let info = store.info {
                    BalanceCard(info: info)
                    details(info)
                }
            case .unknown, .loading:
                Text("正在查询校园网流量…").padding()
            case .notLoggedIn(let message):
                notice(message == "未登录" ? "未登录校园网" : message, "请在浏览器完成校园网认证。")
            case .offline(let message):
                notice("离线或未连接校园网", message)
            }
            dailySection
            buttons
        }
        .font(.system(size: 12))
        .tint(accent)
        .padding(14)
        .frame(width: 336)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .strokeBorder(.primary.opacity(0.09))
                .allowsHitTesting(false)
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(systemName: store.menuIcon).foregroundStyle(accent).font(.headline)
            Text("NCUT 校园网").font(.headline).fixedSize()
            Spacer(minLength: 2)
            if let date = store.lastUpdated {
                Text(updatedText(date)).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Button { store.refresh() } label: {
                Group {
                    if store.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise").fontWeight(.semibold)
                    }
                }
                .frame(width: 26, height: 26)
                .background(.primary.opacity(0.06), in: Circle())
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(store.isRefreshing)
            .help("立即刷新")
            .accessibilityLabel(store.isRefreshing ? "刷新中" : "立即刷新")
        }
        .padding(.horizontal, 3)
    }

    private func notice(_ title: String, _ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).lineLimit(2)
            Text(message).foregroundStyle(.secondary).lineLimit(3)
            if let info = store.info {
                Text("上次剩余 \(ByteFormat.detail(info.totalRemainBytes))").fontWeight(.medium)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func details(_ info: TrafficInfo) -> some View {
        HStack(spacing: 8) {
            Label(ByteFormat.masked(info.userName), systemImage: "person.crop.circle")
            Spacer(minLength: 0)
            Text("IP \(info.onlineIP)").textSelection(.enabled)
            Spacer(minLength: 0)
            Label("\(info.deviceCount) 台", systemImage: "desktopcomputer")
                .help("在线设备").accessibilityLabel("在线设备 \(info.deviceCount) 台")
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(.secondary)
        .lineLimit(1).minimumScaleFactor(0.85)
        .padding(.horizontal, 4)
    }

    /// 当天只显示时间，跨天带上日期，避免“更新于 14:30”跨天后误导。
    private func updatedText(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "更新于 \(date.formatted(date: .omitted, time: .shortened))"
        }
        return "更新于 \(date.formatted(date: .numeric, time: .shortened))"
    }

    private var dailySection: some View {
        Group {
            if showingCalendar {
                UsageCalendar(groups: store.daily.monthlyGroups(), accent: accent,
                              page: $calendarPage, showWeek: toggleCalendar)
            } else {
                week(store.daily.recentDays(7))
            }
        }
        // 两页共享内容高度，翻页时保持面板和底部操作的位置。
        .frame(height: 300)
        .padding(13)
        .background(.white.opacity(scheme == .dark ? 0.07 : 0.66), in: RoundedRectangle(cornerRadius: 15))
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            guard note.object is NSPanel else { return }
            showingCalendar = true
            calendarPage = nil
        }
    }

    private func week(_ days: [DayUsage]) -> some View {
        VStack(spacing: 9) {
            HStack {
                Label("近 7 日用量", systemImage: "chart.bar.fill").font(.headline)
                Spacer()
                if let first = days.first, let last = days.last {
                    Text("\(dayLabel(first.date)) – \(dayLabel(last.date))")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .frame(height: 24)
            HStack(spacing: 8) {
                metric("今日", days.last, tint: accent)
                metric("昨日", days.dropLast().last, tint: .secondary)
            }
            chart(days)
            Group {
                if store.daily.snapshots.isEmpty {
                    Text("首次联网查询后开始记录")
                } else if days.contains(where: \.isEstimate) {
                    Text("* 估算值包含缺失日期的用量")
                } else {
                    Text("根据相邻记录的剩余流量差值计算")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            HStack {
                Text("近 7 日合计").foregroundStyle(.secondary)
                Text(UsageMonth.total(days)).fontWeight(.semibold).monospacedDigit()
                Spacer()
                Button(action: toggleCalendar) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.caption.bold())
                        Text("用量日历")
                    }
                    .foregroundStyle(accent).frame(height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 11))
        }
    }

    private func metric(_ title: String, _ day: DayUsage?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(metricValue(day))
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, minHeight: 57, alignment: .leading)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }

    private func chart(_ days: [DayUsage]) -> some View {
        let peak = max(days.compactMap(\.usedBytes).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(days) { day in
                let today = day.id == days.last?.id
                let reset = day.isReset || day.isMonthlyReset
                let color = reset ? Color.orange : accent.opacity(today ? 1 : 0.55)
                VStack(spacing: 4) {
                    if day.usedBytes != nil || reset {
                        Text(topLabel(day))
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.72)
                    }
                    RoundedRectangle(cornerRadius: 4)
                        .fill((day.usedBytes == nil && !reset ? Color.secondary.opacity(0.25) : color).gradient)
                        .frame(width: 23, height: barHeight(day.usedBytes, maxBytes: peak))
                    Text(dayLabel(day.date))
                        .font(.system(size: 10, weight: today ? .bold : .regular, design: .rounded))
                        .foregroundStyle(today ? accent : .secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(dayLabel(day.date))用量\(accessibilityUsage(day))")
                .help("\(rowLabel(day)) · \(accessibilityUsage(day))")
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func toggleCalendar() {
        showingCalendar.toggle()
    }

    private func accessibilityUsage(_ d: DayUsage) -> String {
        guard let v = d.usedBytes else { return d.isMonthlyReset ? "重置" : "未知" }
        if d.isReset { return "充值" }
        return ByteFormat.detail(v)
    }

    private func metricValue(_ d: DayUsage?) -> String {
        // 重置日有日内用量就显示用量，单快照算不出才显示“重置”。
        guard let d, let v = d.usedBytes else { return d?.isMonthlyReset == true ? "重置" : "—" }
        if d.isReset { return "充值" }
        return ByteFormat.detail(v) + (d.isEstimate ? "*" : "")
    }

    private func topLabel(_ d: DayUsage) -> String {
        guard let v = d.usedBytes else { return d.isMonthlyReset ? "重置" : "—" }
        if d.isReset { return "充" }
        if v == 0 { return "0" }
        return shortBytes(v) + (d.isEstimate ? "*" : "")
    }

    private func shortBytes(_ bytes: Int64) -> String {
        let g = Double(bytes) / 1024 / 1024 / 1024
        if g >= 1 { return ByteFormat.menu(bytes) }
        return String(format: "%.0fM", locale: Self.posix, Double(bytes) / 1024 / 1024)
    }

    private func barHeight(_ bytes: Int64?, maxBytes: Int64) -> CGFloat {
        guard let bytes, bytes > 0 else { return 3 }
        return Swift.max(3, 98 * CGFloat(Double(bytes) / Double(maxBytes)))
    }

    private func dayLabel(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 0)/\(c.day ?? 0)"
    }

    private func rowLabel(_ d: DayUsage) -> String {
        var s = dayLabel(d.date)
        if d.isEstimate { s += " *估算" }
        if d.isMonthlyReset { s += " 重置" }
        if d.isReset { s += " 充值+\(shortBytes(d.resetGainBytes))" }
        return s
    }

    private var launchAtLogin: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("登录时自动启动", isOn: Binding(
                get: { loginStatus == .enabled },
                set: setLaunchAtLogin
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            if loginStatus == .requiresApproval {
                Button("在系统设置中允许登录项") {
                    SMAppService.openSystemSettingsLoginItems()
                }
                .buttonStyle(.link)
            } else if let loginError {
                Text(loginError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 面板关闭后视图仍会保留，每次重新打开时同步系统设置。
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
            loginError = nil
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        loginError = nil
        defer { loginStatus = service.status }
        do {
            if enabled {
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                } else {
                    try service.register()
                }
            } else {
                try service.unregister()
            }
        } catch {
            loginError = "无法更改登录项：\(error.localizedDescription)"
        }
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            launchAtLogin
            Button {
                if let url = PortalConfig.loginURL { NSWorkspace.shared.open(url) }
            } label: {
                Label("登录页", systemImage: "arrow.up.right.square")
                    .foregroundStyle(accent).padding(.horizontal, 10).frame(height: 28)
                    .background(accent.opacity(0.1), in: Capsule())
            }
            .help("打开校园网登录页")
            Button { NSApplication.shared.terminate(nil) } label: {
                Image(systemName: "power").fontWeight(.medium)
                    .frame(width: 28, height: 28)
                    .background(.primary.opacity(0.06), in: Circle())
            }
            .help("退出").accessibilityLabel("退出")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 3)
    }
}
