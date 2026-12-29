import AppKit
import MacAotoKillCore
import SwiftUI

/// RAM / Swap 指标的展示数据。颜色表达严重程度：正常 → 接近上限 → 超限。
struct MemoryMetric {
    let title: String
    let systemImage: String
    let value: String
    let total: String
    /// 占上限的百分比；Swap 没启用上限时为 nil。
    let percent: String?
    let detail: String
    let progress: Double
    let tone: Tone
    /// 曲线取哪个字段，以及纵轴上限。
    let historyBytes: (SystemMemorySnapshot) -> UInt64
    let upperBoundBytes: UInt64
}

enum MemoryMetrics {
    static func ram(_ state: DashboardState) -> MemoryMetric {
        let memory = state.memory
        let localizer = state.localizer
        let isExceeded = memory.usedPhysicalPercent >= state.ramLimitPercent
        return MemoryMetric(
            title: localizer.t("menu.ram"),
            systemImage: "memorychip",
            value: ByteFormatter.memory(memory.usedPhysicalBytes),
            total: ByteFormatter.memory(memory.totalPhysicalBytes),
            percent: PercentFormatter.compact(memory.usedPhysicalPercent),
            detail: "\(localizer.t("composition.free")) \(ByteFormatter.memory(memory.freePhysicalBytes))",
            progress: memory.usedPhysicalPercent / 100,
            tone: isExceeded ? .critical : .good,
            historyBytes: { $0.usedPhysicalBytes },
            upperBoundBytes: memory.totalPhysicalBytes
        )
    }

    static func swap(_ state: DashboardState) -> MemoryMetric {
        let memory = state.memory
        let localizer = state.localizer
        let denominator = state.swapLimitEnabled ? state.swapLimitBytes : memory.swapTotalBytes
        let ratio = denominator > 0 ? Double(memory.swapUsedBytes) / Double(denominator) : 0
        let tone: Tone
        if state.swapLimitEnabled && memory.swapUsedBytes >= state.swapLimitBytes {
            tone = .critical
        } else if state.swapLimitEnabled && ratio >= 0.75 {
            tone = .warning
        } else {
            tone = .good
        }
        return MemoryMetric(
            title: localizer.t("menu.swap"),
            systemImage: "arrow.triangle.2.circlepath",
            value: ByteFormatter.memory(memory.swapUsedBytes),
            total: ByteFormatter.memory(denominator),
            percent: state.swapLimitEnabled ? PercentFormatter.compact(ratio * 100) : nil,
            detail: state.swapLimitEnabled
                ? "\(localizer.t("settings.swapLimit")) \(ByteFormatter.memory(state.swapLimitBytes))"
                : localizer.t("overview.swapLimitOff"),
            progress: min(ratio, 1),
            tone: tone,
            historyBytes: { $0.swapUsedBytes },
            upperBoundBytes: denominator
        )
    }
}

/// 大号数字加小号单位和上限，例如「36.02 GB / 64 GB」。
struct MemoryValueText: View {
    let metric: MemoryMetric

    var body: some View {
        // 单位前可能是普通空格，也可能是不换行空格（法语等）。
        let parts = metric.value.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(parts.first ?? "")
                .font(.ui(.number, .bold))
                .foregroundStyle(Palette.textPrimary)
            Text("\(parts.count > 1 ? String(parts[1]) : "") / \(metric.total)")
                .font(.ui(.caption, .medium))
                .foregroundStyle(Palette.textTertiary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

// MARK: - 历史曲线

/// 占用曲线和下方一行说明。悬停时说明行换成该时刻的时间和数值。
struct MemoryHistoryView: View {
    let samples: [SystemMemorySnapshot]
    let metric: MemoryMetric
    let localizer: Localizer
    var height: CGFloat = 40

    @State private var hoveredSample: SystemMemorySnapshot?

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            chart
                .frame(height: height)
                .accessibilityHidden(true)

            HStack(spacing: 8) {
                if let hoveredSample {
                    Text(Self.timeFormatter.string(from: hoveredSample.capturedAt))
                    Spacer(minLength: 0)
                    Text(ByteFormatter.memory(metric.historyBytes(hoveredSample)))
                } else {
                    Text(metric.detail)
                    Spacer(minLength: 0)
                    Text(rangeTitle)
                }
            }
            .font(.ui(.caption))
            .foregroundStyle(Palette.textTertiary)
            .monospacedDigit()
            .lineLimit(1)
        }
    }

    private var rangeTitle: String {
        guard let first = samples.first, let last = samples.last else { return "" }
        let span = last.capturedAt.timeIntervalSince(first.capturedAt)
        return localizer.t("overview.historyRange", DurationFormatter.plain(span, localizer: localizer))
    }

    private var chart: some View {
        GeometryReader { geometry in
            let points = points(in: geometry.size)
            ZStack(alignment: .topLeading) {
                area(points, height: geometry.size.height)
                    .fill(metric.tone.mark.opacity(0.14))
                line(points)
                    .stroke(metric.tone.mark, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                if let index = hoveredIndex, points.indices.contains(index) {
                    marker(at: points[index], height: geometry.size.height)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    hoveredSample = nearestSample(to: location.x, points: points)
                case .ended:
                    hoveredSample = nil
                }
            }
        }
    }

    private func marker(at point: CGPoint, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Palette.hairline)
                .frame(width: 1, height: height)
                .offset(x: point.x - 0.5)
            Circle()
                .fill(metric.tone.mark)
                .frame(width: 7, height: 7)
                .offset(x: point.x - 3.5, y: point.y - 3.5)
        }
        .allowsHitTesting(false)
    }

    /// 横轴按采样时间定位：后台每 10 秒、界面可见时每 3 秒采一次，间隔并不均匀。
    private func points(in size: CGSize) -> [CGPoint] {
        guard let first = samples.first, let last = samples.last else { return [] }
        let span = last.capturedAt.timeIntervalSince(first.capturedAt)
        let plotted = samples.map { sample -> CGPoint in
            let x = span > 0 ? sample.capturedAt.timeIntervalSince(first.capturedAt) / span : 1
            let ratio = metric.upperBoundBytes > 0
                ? min(Double(metric.historyBytes(sample)) / Double(metric.upperBoundBytes), 1)
                : 0
            // 上下各留 1pt，贴边时线不会被裁掉一半。
            return CGPoint(x: x * size.width, y: 1 + (1 - ratio) * max(size.height - 2, 0))
        }
        // 刚启动只有一个点时画成一条水平线。
        return span > 0 ? plotted : plotted.suffix(1).flatMap { [CGPoint(x: 0, y: $0.y), $0] }
    }

    private func line(_ points: [CGPoint]) -> Path {
        Path { path in
            path.addLines(points)
        }
    }

    private func area(_ points: [CGPoint], height: CGFloat) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last else { return }
            path.addLines(points)
            path.addLine(to: CGPoint(x: last.x, y: height))
            path.addLine(to: CGPoint(x: first.x, y: height))
            path.closeSubpath()
        }
    }

    private var hoveredIndex: Int? {
        hoveredSample.flatMap { sample in samples.firstIndex { $0.capturedAt == sample.capturedAt } }
    }

    private func nearestSample(to x: CGFloat, points: [CGPoint]) -> SystemMemorySnapshot? {
        guard points.count == samples.count else { return samples.last }
        return zip(points, samples).min { abs($0.0.x - x) < abs($1.0.x - x) }?.1
    }
}

// MARK: - 内存构成

struct MemorySegment: Identifiable {
    let id: String
    let title: String
    let bytes: UInt64
    let color: Color
}

enum MemoryComposition {
    /// 固定顺序：App 内存、联动内存、系统进程、已压缩、缓存文件，最后是可用。
    /// App 和系统进程的蓝、紫在色弱下几乎一样，中间隔着联动内存的青色才分得开。
    ///
    /// 系统的 App 内存（匿名页 − 可清除页）包含所有进程，不只是 App。进程 footprint 还含压缩、swap 和图形内存，
    /// 总和远超物理内存，不能直接画进条里；所以总量仍用系统口径，按 App 进程树与系统进程的 footprint 占比拆成两段。
    /// 系统进程还没采样完时（`systemProcesses` 为 nil）不拆。
    static func segments(_ state: DashboardState) -> [MemorySegment] {
        let memory = state.memory
        let localizer = state.localizer
        var appBytes = memory.appMemoryBytes
        var systemBytes: UInt64 = 0
        let appProcessBytes = state.totalAppMemoryBytes
        if let systemProcessBytes = state.systemProcesses?.totalMemoryBytes, appProcessBytes + systemProcessBytes > 0 {
            let appShare = Double(appProcessBytes) / Double(appProcessBytes + systemProcessBytes)
            appBytes = UInt64(Double(memory.appMemoryBytes) * appShare)
            systemBytes = memory.appMemoryBytes - appBytes
        }
        return [
            MemorySegment(id: "app", title: localizer.t("composition.app"), bytes: appBytes, color: Palette.appMemory),
            MemorySegment(id: "wired", title: localizer.t("composition.wired"), bytes: memory.wiredBytes, color: Palette.wired),
            MemorySegment(id: "system", title: localizer.t("composition.system"), bytes: systemBytes, color: Palette.systemMemory),
            MemorySegment(id: "compressed", title: localizer.t("composition.compressed"), bytes: memory.compressedBytes, color: Palette.compressed),
            MemorySegment(id: "cached", title: localizer.t("composition.cached"), bytes: memory.cachedFilesBytes, color: Palette.cachedFiles),
            // 不能用总量减去其他各段：固件保留的内存（64 GB 机器上约 0.7 GB）也会被算成可用。
            MemorySegment(id: "free", title: localizer.t("composition.free"), bytes: memory.freePhysicalBytes, color: Palette.track)
        ]
    }
}

/// 堆叠条：段之间留 2pt 间隙，只有整条的两端是圆角。
struct MemoryCompositionBar: View {
    let segments: [MemorySegment]
    var height: CGFloat = 20

    var body: some View {
        let visible = segments.filter { $0.bytes > 0 }
        let total = Double(visible.reduce(UInt64(0)) { $0 + $1.bytes })
        GeometryReader { geometry in
            let gaps = CGFloat(max(visible.count - 1, 0)) * 2
            let available = max(geometry.size.width - gaps, 0)
            HStack(spacing: 2) {
                ForEach(visible) { segment in
                    Rectangle()
                        .fill(segment.color)
                        .frame(width: total > 0 ? available * CGFloat(Double(segment.bytes) / total) : 0)
                        .help("\(segment.title) · \(ByteFormatter.memory(segment.bytes))")
                }
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: Radius.tag, style: .continuous))
    }
}

/// 构成图例：色块、名称在左，数值靠右对齐。各语言的名称长短差很多，放不下时减少列数，不截断名称。
struct MemoryCompositionLegend: View {
    let segments: [MemorySegment]
    let maxColumnCount: Int

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach((1...maxColumnCount).reversed(), id: \.self) { columnCount in
                grid(columnCount: columnCount)
            }
        }
    }

    private func grid(columnCount: Int) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: segments.count, by: columnCount)), id: \.self) { start in
                GridRow {
                    ForEach(segments[start..<min(start + columnCount, segments.count)]) { segment in
                        LegendItem(title: segment.title, color: segment.color)
                            .fixedSize()
                            .padding(.leading, segment.id == segments[start].id ? 0 : 8)
                        Text(ByteFormatter.memory(segment.bytes))
                            .font(.ui(.caption, .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .monospacedDigit()
                            .fixedSize()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
    }
}
