import Foundation

/// 最近 10 分钟的内存采样，供界面画曲线。只留在内存里，退出即丢弃。
public struct MemoryHistory: Equatable {
    public static let duration: TimeInterval = 10 * 60

    public private(set) var samples: [SystemMemorySnapshot] = []

    public init() {}

    /// 系统时间被往回调时，比新采样还晚的旧点一并丢弃，保证时间轴单调。
    public mutating func record(_ snapshot: SystemMemorySnapshot) {
        let now = snapshot.capturedAt
        let cutoff = now.addingTimeInterval(-Self.duration)
        samples.removeAll { $0.capturedAt < cutoff || $0.capturedAt > now }
        samples.append(snapshot)
    }
}
