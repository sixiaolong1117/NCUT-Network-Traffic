import SwiftUI

struct BalanceCard: View {
    let info: TrafficInfo
    private let packageColor = Color(red: 1, green: 0.68, blue: 0.71)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("总剩余流量").font(.system(size: 12, weight: .medium))
                if !info.productName.isEmpty {
                    Text(info.productName)
                        .font(.caption)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(.white.opacity(0.16), in: Capsule())
                }
            }
            let parts = ByteFormat.detail(info.totalRemainBytes).split(separator: " ")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(String(parts.first ?? "")).font(.system(size: 38, weight: .bold, design: .rounded))
                Text(String(parts.last ?? "")).font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .minimumScaleFactor(0.65)
            .accessibilityElement(children: .combine)
            Text("已用约 \(ByteFormat.detail(info.usedBytes))")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.88))
            balanceBar.padding(.vertical, 11)
            HStack(spacing: 14) {
                balance("普通", info.remainBytes, .white)
                balance("套餐", info.packageRemainBytes, packageColor)
            }
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .padding(15)
        .background { MountainSky() }
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .shadow(color: .purple.opacity(0.12), radius: 6, y: 3)
    }

    private func balance(_ title: String, _ bytes: Int64, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).font(.system(size: 11))
            Text(ByteFormat.detail(bytes))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var balanceBar: some View {
        GeometryReader { proxy in
            let total = Double(info.totalRemainBytes)
            let fraction = total > 0 ? min(1, max(0, Double(info.remainBytes) / total)) : 0
            let gap: CGFloat = fraction > 0 && fraction < 1 ? 3 : 0
            if total > 0 {
                HStack(spacing: gap) {
                    Capsule().fill(.white).frame(width: (proxy.size.width - gap) * fraction)
                    Capsule().fill(packageColor)
                }
            } else {
                Capsule().fill(.white.opacity(0.2))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

private struct MountainSky: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let sun = CGPoint(x: w * 0.78, y: h * 0.29)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [Color(red: 0.97, green: 0.52, blue: 0.55),
                                  Color(red: 0.63, green: 0.14, blue: 0.37),
                                  Color(red: 0.33, green: 0.07, blue: 0.27)]),
                center: sun, startRadius: 0, endRadius: w * 0.81))
            for radius: CGFloat in [56, 39, 19] {
                let disc = Path(ellipseIn: CGRect(x: sun.x - radius, y: sun.y - radius,
                                                  width: radius * 2, height: radius * 2))
                if radius == 19 {
                    context.fill(disc, with: .color(Color(red: 1, green: 0.89, blue: 0.8)))
                } else {
                    context.stroke(disc, with: .color(.white.opacity(0.17)), lineWidth: 0.75)
                }
            }
            func ridge(_ points: [CGPoint], _ color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for p in points { path.addLine(to: CGPoint(x: p.x * w, y: p.y * h)) }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            ridge([.init(x: 0.43, y: 0.64), .init(x: 0.64, y: 0.33), .init(x: 0.70, y: 0.41),
                   .init(x: 0.74, y: 0.38), .init(x: 0.86, y: 0.52), .init(x: 1, y: 0.32)],
                  Color(red: 0.67, green: 0.19, blue: 0.40))
            ridge([.init(x: 0.42, y: 0.72), .init(x: 0.69, y: 0.53), .init(x: 0.73, y: 0.54),
                   .init(x: 0.90, y: 0.29), .init(x: 1, y: 0.46)],
                  Color(red: 0.49, green: 0.11, blue: 0.33))
            ridge([.init(x: 0, y: 0.68), .init(x: 0.28, y: 0.61), .init(x: 0.57, y: 0.71),
                   .init(x: 0.82, y: 0.56), .init(x: 0.89, y: 0.58), .init(x: 1, y: 0.48)],
                  Color(red: 0.32, green: 0.06, blue: 0.25).opacity(0.78))
        }
        .accessibilityHidden(true)
    }
}
