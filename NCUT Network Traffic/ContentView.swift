import SwiftUI
import AppKit
import ServiceManagement

struct ContentView: View {
    @EnvironmentObject var store: TrafficStore
    var onContentSizeChange: () -> Void = {}
    /// 展开的月份：Set<String> 本身就是值语义，@State 足够，不必再包 ObservableObject。
    @State private var expandedMonths = Set<String>()
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    private enum Layout {
        static let panelWidth: CGFloat = 270
        static let barMaxHeight: CGFloat = 56
        static let barMinHeight: CGFloat = 3
        static let chartHeight: CGFloat = 84
        static let historyMaxHeight: CGFloat = 220
    }

    private static let posix = Locale(identifier: "en_US_POSIX")

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            details
            Divider()
            dailySection
            Divider()
            buttons
        }
        .padding(14)
        .frame(width: Layout.panelWidth)
        // 注意：自举只由 AppDelegate.store.start() 负责，这里不再调 start()。
    }

    @ViewBuilder
    private var header: some View {
        switch store.status {
        case .ok:
            if let info = store.info {
                VStack(alignment: .leading, spacing: 2) {
                    Text("总剩余流量").font(.caption).foregroundStyle(.secondary)
                    Text(ByteFormat.detail(info.totalRemainBytes))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("已用约 \(ByteFormat.detail(info.usedBytes)) · \(info.productName)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        case .loading, .unknown:
            HStack { ProgressView().scaleEffect(0.8); Text(store.info == nil ? "查询中…" : "刷新中…").font(.callout) }
        case .notLoggedIn(let msg):
            Label(msg == "未登录" ? "未登录校园网" : msg, systemImage: "person.crop.circle.badge.exclamationmark")
                .font(.callout)
            Text("请先在浏览器完成 NCUT 登录认证。").font(.caption).foregroundStyle(.secondary)
        case .offline(let msg):
            Label("离线 / 非校园网", systemImage: "wifi.slash").font(.callout)
            Text(msg).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            if let info = store.info {
                Text("上次总剩余 \(ByteFormat.detail(info.totalRemainBytes))").font(.caption).foregroundStyle(.secondary)
            }
        }
        if let t = store.lastUpdated {
            Text(updatedText(t))
                .font(.caption2).foregroundStyle(.tertiary)
        }
    }

    /// 当天只显示时间，跨天带上日期，避免“更新于 14:30”跨天后误导。
    private func updatedText(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "更新于 \(date.formatted(date: .omitted, time: .shortened))"
        }
        return "更新于 \(date.formatted(date: .numeric, time: .shortened))"
    }

    @ViewBuilder
    private var details: some View {
        if let info = store.info {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
                GridRow { Text("剩余流量").foregroundStyle(.secondary); Text(ByteFormat.detail(info.remainBytes)) }
                GridRow { Text("套餐剩余流量").foregroundStyle(.secondary); Text(ByteFormat.detail(info.packageRemainBytes)) }
                GridRow { Text("账号").foregroundStyle(.secondary); Text(ByteFormat.masked(info.userName)) }
                GridRow { Text("IP").foregroundStyle(.secondary); Text(info.onlineIP) }
                GridRow { Text("在线设备").foregroundStyle(.secondary); Text("\(info.deviceCount) 台") }
            }
            .font(.caption)
        }
    }

    @ViewBuilder
    private var dailySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("按日用量 · 余量差值").font(.caption).foregroundStyle(.secondary)
            let days = store.daily.recentDays(7)
            HStack(spacing: 12) {
                Text("今日 \(shortUsage(days.last))").font(.caption)
                Text("昨日 \(shortUsage(days.count >= 2 ? days[days.count - 2] : nil))").font(.caption).foregroundStyle(.secondary)
            }
            if store.daily.snapshots.isEmpty {
                Text("联网成功查询后自动记录").font(.caption2).foregroundStyle(.tertiary)
            } else {
                HStack(alignment: .bottom, spacing: 6) {
                    let maxV = max(days.compactMap { $0.usedBytes }.max() ?? 1, 1)
                    ForEach(days) { d in
                        VStack(spacing: 2) {
                            Text(topLabel(d)).font(.system(size: 8)).foregroundStyle(.secondary)
                            RoundedRectangle(cornerRadius: 2)
                                .fill((d.isReset || d.isMonthlyReset) ? Color.orange.opacity(0.5) : Color.accentColor.opacity(d.usedBytes == nil ? 0.15 : 1))
                                .frame(height: barHeight(d.usedBytes, maxBytes: maxV))
                            Text(dayLabel(d.date)).font(.system(size: 8)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(dayLabel(d.date))用量\(accessibilityUsage(d))")
                    }
                }
                .frame(height: Layout.chartHeight)
                // ponytail: 历史不限制天数，必须封在滚动区里，否则几年后弹窗被撑出屏幕。
                ScrollView {
                    let groups = store.daily.monthlyGroups()
                    ForEach(groups, id: \.monthID) { g in
                        DisclosureGroup(
                            "\(monthTitle(g.monthID)) · 共用 \(ByteFormat.detail(g.days.compactMap(\.usedBytes).reduce(0, +)))",
                            isExpanded: Binding(
                                get: { expandedMonths.contains(g.monthID) },
                                set: { isExpanded in
                                    if isExpanded { expandedMonths.insert(g.monthID) }
                                    else { expandedMonths.remove(g.monthID) }
                                    DispatchQueue.main.async { onContentSizeChange() }
                                }
                            )
                        ) {
                            ForEach(g.days) { d in
                                HStack {
                                    Text(rowLabel(d)).font(.caption).foregroundStyle(.secondary)
                                    Spacer()
                                    Text(rowUsage(d)).font(.caption)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("\(rowLabel(d))用量\(rowUsage(d))")
                            }
                        }
                        .font(.caption)
                    }
                }
                .frame(maxHeight: Layout.historyMaxHeight)
            }
        }
    }

    private func accessibilityUsage(_ d: DayUsage) -> String {
        guard let v = d.usedBytes else { return d.isMonthlyReset ? "重置" : "未知" }
        if d.isReset { return "充值" }
        return ByteFormat.detail(v)
    }

    private func shortUsage(_ d: DayUsage?) -> String {
        // 重置日有日内用量就显示用量，单快照算不出才显示“重置”。
        guard let d, let v = d.usedBytes else { return d?.isMonthlyReset == true ? "重置" : "—" }
        if d.isReset { return "充值" }
        return shortBytes(v) + (d.isEstimate ? "*" : "")
    }

    private func topLabel(_ d: DayUsage) -> String {
        guard let v = d.usedBytes else { return d.isMonthlyReset ? "重置" : "—" }
        if d.isReset { return "充" }
        if v == 0 { return "0" }
        return shortBytes(v)
    }

    private func shortBytes(_ bytes: Int64) -> String {
        let g = Double(bytes) / 1024 / 1024 / 1024
        if g >= 1 { return ByteFormat.menu(bytes) }
        return String(format: "%.0fM", locale: Self.posix, Double(bytes) / 1024 / 1024)
    }

    private func barHeight(_ bytes: Int64?, maxBytes: Int64) -> CGFloat {
        guard let bytes, bytes > 0 else { return Layout.barMinHeight }
        return Swift.max(Layout.barMinHeight, Layout.barMaxHeight * CGFloat(Double(bytes) / Double(maxBytes)))
    }

    private func dayLabel(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 0)/\(c.day ?? 0)"
    }

    private func monthTitle(_ monthID: String) -> String {
        let p = monthID.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return monthID }
        return "\(p[0])年\(p[1])月"
    }

    private func rowLabel(_ d: DayUsage) -> String {
        var s = dayLabel(d.date)
        if d.isEstimate { s += " *估算" }
        if d.isMonthlyReset { s += " 重置" }
        if d.isReset { s += " 充值+\(shortBytes(d.resetGainBytes))" }
        return s
    }

    private func rowUsage(_ d: DayUsage) -> String {
        guard let v = d.usedBytes else { return "—" }
        if d.isReset { return "0" }
        return ByteFormat.detail(v)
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
        .onChange(of: loginStatus) { onContentSizeChange() }
        .onChange(of: loginError) { onContentSizeChange() }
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
        VStack(spacing: 6) {
            launchAtLogin
            Button(store.isRefreshing ? "刷新中…" : "立即刷新") { store.refresh() }
                .disabled(store.isRefreshing)
                .buttonStyle(.link)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            Button("打开校园网登录页") {
                if let url = PortalConfig.loginURL {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.link)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            Button("退出") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.link)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
        }
        .font(.callout)
    }
}
