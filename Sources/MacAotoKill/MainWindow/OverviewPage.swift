import AppleViewModel
import MacAotoKillCore
import SwiftUI

@MainActor
struct OverviewPage: View {
    @WatchViewModel private var viewModel: DashboardViewModel

    init(viewModelSpec: ViewModelSpec<DashboardViewModel>) {
        self._viewModel = WatchViewModel(viewModelSpec)
    }

    private var state: DashboardState {
        viewModel.state
    }

    private var localizer: Localizer {
        state.localizer
    }

    var body: some View {
        PageScaffold(title: localizer.t("sidebar.overview")) {
            CleanNowButton(viewModel: viewModel, localizer: localizer)
        } content: {
            summary
            metrics
            compositionCard
            treemapCard
            SystemProcessesCard(state: state, viewModel: viewModel)
        }
    }

    // MARK: - 状态与机器信息

    private var summary: some View {
        let isGateOpen = state.isSystemMemoryGateOpen
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: isGateOpen ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(isGateOpen ? Tone.critical.mark : Tone.good.mark)
                Text(statusTitle)
                    .font(.ui(.number, .bold))
                    .foregroundStyle(Palette.textPrimary)
            }
            chips
        }
        .padding(.bottom, 4)
    }

    private var statusTitle: String {
        if state.isExceeded { return localizer.t("overview.statusExceeded") }
        if state.isMemoryPressureCritical { return localizer.t("status.memoryPressureCritical") }
        return localizer.t("overview.statusNormal")
    }

    private var chips: some View {
        HStack(spacing: 8) {
            if let chip = MachineInfo.chip {
                Chip(title: chip, systemImage: "cpu")
            }
            Chip(title: ByteFormatter.memory(state.memory.totalPhysicalBytes))
            Chip(title: MachineInfo.osVersion)
            if let uptime = MachineInfo.uptime(now: state.memory.capturedAt, localizer: localizer) {
                Chip(title: localizer.t("overview.uptime", uptime))
            }
            Chip(title: localizer.t("overview.subtitle", state.apps.count, Self.timeString(state.memory.capturedAt)))
        }
    }

    // MARK: - 指标

    /// 三列；窗口窄、文字又长（德语、法语、日语）时改成两行，不截断文字。
    private var metrics: some View {
        ViewThatFits(in: .horizontal) {
            CardRow {
                memoryCards
                VStack(spacing: CardRow.spacing) {
                    countCards
                }
            }
            VStack(spacing: CardRow.spacing) {
                CardRow { memoryCards }
                CardRow { countCards }
            }
        }
    }

    @ViewBuilder
    private var memoryCards: some View {
        MetricCard(metric: MemoryMetrics.ram(state), samples: state.memoryHistory, localizer: localizer)
        MetricCard(metric: MemoryMetrics.swap(state), samples: state.memoryHistory, localizer: localizer)
    }

    @ViewBuilder
    private var countCards: some View {
        let cleanableApps = state.cleanableApps
        CountCard(
            title: localizer.t("menu.cleanable"),
            systemImage: "sparkles",
            tone: .warning,
            count: cleanableApps.count,
            detail: cleanableApps.isEmpty
                ? localizer.t("overview.noCleanableApps")
                : localizer.t("overview.totalMemory", ByteFormatter.memory(cleanableApps.reduce(0) { $0 + $1.memoryBytes }))
        )
        CountCard(
            title: localizer.t("overview.idleChildProcesses"),
            systemImage: "terminal",
            tone: .autoQuit,
            count: state.idleChildGroupCount,
            detail: state.idleChildGroupCount == 0
                ? localizer.t("overview.noIdleChildProcesses")
                : localizer.t("overview.totalMemory", ByteFormatter.memory(state.idleChildMemoryBytes))
        )
    }

    private var compositionCard: some View {
        let segments = MemoryComposition.segments(state)
        return VStack(alignment: .leading, spacing: 12) {
            CardHeader(
                title: localizer.t("overview.composition"),
                subtitle: localizer.t("overview.compositionHint", ByteFormatter.memory(state.memory.totalPhysicalBytes))
            )
            MemoryCompositionBar(segments: segments)
            MemoryCompositionLegend(segments: segments, maxColumnCount: 3)
        }
        .card()
    }

    private var treemapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(
                title: localizer.t("overview.treemap"),
                subtitle: localizer.t("overview.treemapHint", state.apps.count, ByteFormatter.memory(state.totalAppMemoryBytes))
            ) {
                TreemapLegend(localizer: localizer)
            }

            MemoryTreemapView(
                apps: state.apps,
                localizer: localizer,
                onSelect: { app in
                    if let app {
                        viewModel.focusApp(app.pid)
                    } else {
                        viewModel.select(.apps)
                    }
                },
                contextMenu: { app in
                    AnyView(AppRuleMenuItems(app: app, viewModel: viewModel, localizer: localizer))
                }
            )
            .frame(height: 420)
        }
        .card()
    }

    private static func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

struct CleanNowButton: View {
    let viewModel: DashboardViewModel
    let localizer: Localizer
    var fillsWidth = false

    var body: some View {
        Button {
            viewModel.cleanAppsNow()
        } label: {
            Label(localizer.t("menu.releaseNow"), systemImage: "sparkles")
        }
        .buttonStyle(CapsuleButtonStyle(role: .primary, fillsWidth: fillsWidth))
        .help(localizer.t("overview.cleanNowHint"))
    }
}

/// 白名单 / Auto-Quit / 强制退出快捷操作，用于应用行的菜单和树图的右键菜单。
struct AppRuleMenuItems: View {
    let app: DashboardApp
    let viewModel: DashboardViewModel
    let localizer: Localizer

    var body: some View {
        if app.isOwnApp {
            Text(localizer.t("apps.ownApp"))
        } else {
            if app.isWhitelisted {
                Button(localizer.t("menu.removeAppFromWhitelist", app.displayName)) {
                    viewModel.setWhitelisted(false, bundleID: app.bundleID)
                }
            } else {
                Button(localizer.t("menu.whitelistApp", app.displayName)) {
                    viewModel.setWhitelisted(true, bundleID: app.bundleID)
                }
            }

            if app.isAutoQuit {
                Button(localizer.t("apps.removeAutoQuit")) {
                    viewModel.setAutoQuit(false, bundleID: app.bundleID)
                }
            } else {
                Button(localizer.t("apps.addAutoQuit")) {
                    viewModel.setAutoQuit(true, bundleID: app.bundleID)
                }
                .disabled(app.isWhitelisted)
            }

            Divider()

            Button(localizer.t("apps.forceQuit", app.displayName), role: .destructive) {
                viewModel.forceQuit(app)
            }
        }
    }
}

/// 机器信息这类中性的小标签。
private struct Chip: View {
    let title: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(title)
                .font(.ui(.caption, .medium))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Palette.track, in: RoundedRectangle(cornerRadius: Radius.tag, style: .continuous))
    }
}

/// 一行等宽等高的卡片。理想宽度按最宽的卡片算，`ViewThatFits` 才能判断平分之后会不会截断文字。
private struct CardRow: Layout {
    static let spacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = CGFloat(subviews.count)
        let idealWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = proposal.width ?? idealWidth * count + Self.spacing * (count - 1)
        let column = ProposedViewSize(width: columnWidth(in: width, count: subviews.count), height: nil)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(column).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = columnWidth(in: bounds.width, count: subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(index) * (width + Self.spacing), y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
        }
    }

    private func columnWidth(in width: CGFloat, count: Int) -> CGFloat {
        max(0, (width - Self.spacing * CGFloat(count - 1)) / CGFloat(count))
    }
}

/// 指标卡：标题和百分比标签、大号数值、历史曲线。
private struct MetricCard: View {
    let metric: MemoryMetric
    let samples: [SystemMemorySnapshot]
    let localizer: Localizer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: metric.systemImage)
                    .font(.ui(.caption, .medium))
                Text(metric.title)
                    .font(.ui(.caption, .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let percent = metric.percent {
                    StatusBadge(title: percent, tone: metric.tone)
                }
            }
            .foregroundStyle(Palette.textSecondary)
            .frame(height: 20)

            MemoryValueText(metric: metric)

            Spacer(minLength: 0)

            MemoryHistoryView(samples: samples, metric: metric, localizer: localizer)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 12)
    }
}

/// 计数卡：左侧图标、标题和说明，右侧大号数量。
private struct CountCard: View {
    let title: String
    let systemImage: String
    let tone: Tone
    let count: Int
    let detail: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.ui(.title, .medium))
                .foregroundStyle(count > 0 ? tone.mark : Palette.textTertiary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.ui(.body, .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(detail)
                    .font(.ui(.caption))
                    .foregroundStyle(Palette.textTertiary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Text("\(count)")
                .font(.ui(.number, .bold))
                .foregroundStyle(Palette.textPrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(padding: 12)
    }
}
