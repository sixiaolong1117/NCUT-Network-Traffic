import SwiftUI

struct UsageCalendar: View {
    let groups: [(monthID: String, days: [DayUsage])]
    let accent: Color
    @Binding var page: UsageMonth?
    let showWeek: () -> Void
    @State private var selection: Int?
    @State private var hover: Int?

    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
    private let colors: [Color] = [
        .primary.opacity(0.09),
        Color(red: 1, green: 0.85, blue: 0.89),
        Color(red: 0.97, green: 0.65, blue: 0.75),
        Color(red: 0.86, green: 0.40, blue: 0.58),
        Color(red: 0.68, green: 0.16, blue: 0.41),
        Color(red: 0.43, green: 0.06, blue: 0.29)
    ]

    var body: some View {
        let now = Date()
        let current = UsageMonth(containing: now)
        let month = page ?? current
        let records = groups.first { $0.monthID == month.id }?.days ?? []
        let days = Dictionary(uniqueKeysWithValues: records.map { (Calendar.current.component(.day, from: $0.date), $0) })
        let today = current.id == month.id ? Calendar.current.component(.day, from: now) : nil
        let focus = hover ?? selection ?? today ?? days.keys.max()
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                Label("用量日历", systemImage: "calendar").font(.headline)
                Spacer()
                pageButton("chevron.left", "上个月") { changePage(month.shifted(-1)) }
                    .disabled(month.id <= (groups.last?.monthID ?? current.id))
                Text(month.title).fontWeight(.semibold).monospacedDigit().frame(width: 84)
                pageButton("chevron.right", "下个月") { changePage(month.shifted(1)) }
                    .disabled(month.id >= current.id)
            }
            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                GridRow {
                    ForEach(weekdays, id: \.self) { label in
                        Text(label).font(.caption).foregroundStyle(.secondary)
                    }
                }
                let rows = (month.leadingBlanks + month.count + 6) / 7
                ForEach(0..<rows, id: \.self) { row in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            let number = row * 7 + column - month.leadingBlanks + 1
                            if number > 0 && number <= month.count {
                                cell(number, days[number], today: today, focused: focus == number,
                                     height: (185 - CGFloat(rows - 1) * 5) / CGFloat(rows))
                            } else {
                                Color.clear.frame(width: 36, height: 1)
                            }
                        }
                    }
                }
            }
            .id(month.id)
            HStack(spacing: 4) {
                Text("全月").foregroundStyle(.secondary)
                Text(UsageMonth.total(records)).fontWeight(.semibold).monospacedDigit()
                Spacer()
                Text("少")
                ForEach(colors.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2.5).fill(colors[index]).frame(width: 11, height: 11)
                }
                Text("多")
            }
            .font(.system(size: 11))
            .help("从浅到深：0、低于 512 MB、512 MB 至 1 GB、1 至 2 GB、2 至 4 GB、4 GB 以上。空心表示用量未知。")
            Divider()
            HStack {
                if groups.isEmpty {
                    Text("首次联网查询后开始记录").foregroundStyle(.secondary)
                } else if let focus {
                    Text("\(focus) 日 · \(detail(days[focus]))")
                        .lineLimit(1).minimumScaleFactor(0.78)
                } else {
                    Text("本月暂无记录").foregroundStyle(.secondary)
                }
                Spacer(minLength: 3)
                Button(action: showWeek) {
                    HStack(spacing: 4) {
                        Text("近 7 日")
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .foregroundStyle(accent).frame(height: 22).contentShape(Rectangle())
                }
            }
            .font(.system(size: 11))
        }
        .buttonStyle(.plain)
    }

    private func changePage(_ month: UsageMonth) {
        hover = nil
        selection = nil
        page = month
    }

    private func pageButton(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
                .background(.primary.opacity(0.06), in: Circle())
        }
        .accessibilityLabel(title).help(title)
    }

    private func cell(_ number: Int, _ record: DayUsage?, today: Int?, focused: Bool, height: CGFloat) -> some View {
        let future = number > (today ?? 31)
        let level = record?.usedBytes.map { UsageMonth.level($0) }
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let ink: Color = level.map { $0 == 0 ? .primary : ($0 < 4 ? .black : .white) } ?? .secondary
        return Button { selection = number } label: {
            Text(verbatim: String(number))
                .font(.system(size: 12, weight: today == number ? .bold : .medium, design: .rounded))
                .foregroundStyle(ink)
                .frame(width: 36, height: height)
                .background(level.map { colors[$0] } ?? .clear, in: shape)
                .overlay {
                    if level == nil && !future { shape.strokeBorder(.primary.opacity(0.13)) }
                    if focused { shape.inset(by: -1.5).stroke(accent, lineWidth: 1.5) }
                }
                .overlay(alignment: .topTrailing) {
                    if record?.isEstimate == true {
                        Text("*").font(.caption.bold()).foregroundStyle(ink).padding(3)
                    }
                }
                .contentShape(shape)
        }
        .disabled(future)
        .onHover { inside in
            if inside && !future { hover = number }
            else if hover == number { hover = nil }
        }
        .accessibilityLabel("\(number) 日，\(future ? "尚未到来" : detail(record))")
        .help(future ? "尚未到来" : detail(record))
    }

    private func detail(_ day: DayUsage?) -> String {
        guard let day else { return "无记录" }
        if day.isReset { return "充值 +\(ByteFormat.detail(day.resetGainBytes))" }
        let amount = day.usedBytes.map { ByteFormat.detail($0) } ?? "用量未知"
        if day.isMonthlyReset { return "月初重置 · " + amount }
        return day.isEstimate ? amount + "（含缺失日估算）" : amount
    }
}
