import Darwin
import Dispatch
import Foundation

public final class MemoryPressureWatcher {
    public var onPressure: ((MemoryPressureLevel) -> Void)?

    private let queue: DispatchQueue
    private var source: DispatchSourceMemoryPressure?

    public init(queue: DispatchQueue = DispatchQueue(label: "milu.greenram.memory-pressure")) {
        self.queue = queue
    }

    public func start() {
        guard source == nil else { return }

        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.normal, .warning, .critical],
            queue: queue
        )
        self.source = source

        source.setEventHandler { [weak self] in
            guard let self, let source = self.source else { return }
            // 事件可能被合并：data 里同时有 .critical 和 .normal 时，
            // 光看标志位分不清最后停在哪个等级，必须和当前实际等级对账，
            // 否则恢复正常后 gate 还粘在 critical，继续误杀普通 App。
            if let level = Self.resolveLevel(eventData: source.data, currentLevel: Self.currentLevel()) {
                self.onPressure?(level)
            }
        }
        source.resume()

        // 启动时先报告一次当前等级，避免系统已经 critical 时要等下一次跳变才开 gate。
        if let level = Self.currentLevel() {
            onPressure?(level)
        }
    }

    public func stop() {
        source?.cancel()
        source = nil
    }

    /// 把合并后的事件标志与当前实际等级对账。
    /// 读不到当前等级时按恢复优先处理：标志里有较低等级就报告较低等级，
    /// 宁可漏开一次 gate（RAM / Swap 阈值 gate 还在），也不在恢复后继续清理。
    static func resolveLevel(
        eventData: DispatchSource.MemoryPressureEvent,
        currentLevel: MemoryPressureLevel?
    ) -> MemoryPressureLevel? {
        if let currentLevel {
            return currentLevel
        }
        if eventData.contains(.normal) {
            return .normal
        }
        if eventData.contains(.warning) {
            return .warning
        }
        if eventData.contains(.critical) {
            return .critical
        }
        return nil
    }

    /// 读取内核当前的内存压力等级。`kern.memorystatus_vm_pressure_level`
    /// 不是公开 API，但取值与 Dispatch 事件常量一致（1 normal、2 warning、4 critical），
    /// Firefox 等也用它对账；读不到或取值未知时返回 nil，调用方走恢复优先的兜底。
    static func currentLevel() -> MemoryPressureLevel? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let result = sysctlbyname("kern.memorystatus_vm_pressure_level", &value, &size, nil, 0)
        guard result == 0 else { return nil }
        switch value {
        case 1:
            return .normal
        case 2:
            return .warning
        case 4:
            return .critical
        default:
            return nil
        }
    }
}
