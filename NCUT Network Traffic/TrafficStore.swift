import Foundation
import Combine
import AppKit
import os

private let trafficLog = Logger(subsystem: "sixiaolong.NCUT-Network-Traffic", category: "traffic")

@MainActor
final class TrafficStore: ObservableObject {
    enum Status: Equatable {
        case unknown
        case loading
        case ok
        case notLoggedIn(String)
        case offline(String)
    }

    /// 轮询间隔：5 分钟，对 portal 负载可忽略。
    private static let pollInterval: Duration = .seconds(300)

    @Published var status: Status = .unknown
    @Published var info: TrafficInfo?
    @Published var lastUpdated: Date?
    @Published var isRefreshing = false
    let daily = DailyUsageStore()

    private var pollTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var bag = Set<AnyCancellable>()

    init() {
        // ponytail: 嵌套 ObservableObject 不会自动刷新父视图，转发一次。
        daily.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        // 注意：自举只由 AppDelegate.store.start() 触发一次，
        // ContentView 不再直接调 start()，避免多入口重复刷新。
    }

    deinit {
        // App 生命周期单例，正常走不到；为完整性取消轮询与监听。
        pollTask?.cancel()
        if let wakeObserver {
            NotificationCenter.default.removeObserver(wakeObserver)
        }
    }

    var menuTitle: String {
        switch status {
        case .ok:
            if let info { return ByteFormat.menu(info.totalRemainBytes) }
            return "…"
        case .notLoggedIn: return "未登录"
        case .offline: return "离线"
        case .loading: return info.map { ByteFormat.menu($0.totalRemainBytes) } ?? "查询中"
        case .unknown: return "…"
        }
    }

    var menuIcon: String {
        switch status {
        case .ok: return "wifi"
        case .notLoggedIn: return "person.crop.circle.badge.questionmark"
        case .offline: return "wifi.slash"
        case .loading, .unknown: return "wifi"
        }
    }

    func start() {
        // ponytail: 防重入，只建一次轮询任务。
        guard pollTask == nil else { return }
        refresh()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: TrafficStore.pollInterval)
                guard !Task.isCancelled else { break }
                self?.refresh()
            }
        }
        if wakeObserver == nil {
            wakeObserver = NotificationCenter.default.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                guard let store = self else { return }
                Task { @MainActor in store.refresh() }
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        if info == nil, status == .unknown { status = .loading }
        Task { @MainActor in
            defer { isRefreshing = false }
            do {
                let r = try await SRunClient.fetch()
                // 刷新期间若被 stop/重置，不再覆盖状态。
                guard !Task.isCancelled else { return }
                info = r
                lastUpdated = r.fetchedAt
                status = .ok
                daily.record(totalRemainBytes: r.totalRemainBytes, at: r.fetchedAt)
                #if DEBUG
                trafficLog.debug("ok totalRemain=\(r.totalRemainBytes) used=\(r.usedBytes)")
                #endif
            } catch let e as SRunError {
                switch e {
                case .notOnline(let msg):
                    status = .notLoggedIn(msg.isEmpty ? "未登录" : msg)
                case .badResponse, .network, .httpStatus:
                    status = .offline(e.localizedDescription)
                }
                #if DEBUG
                trafficLog.debug("fail: \(e.localizedDescription)")
                #endif
            } catch {
                status = .offline(error.localizedDescription)
                #if DEBUG
                trafficLog.debug("fail: \(error.localizedDescription)")
                #endif
            }
        }
    }
}
