import AppleViewModel
import MacAotoKillCore
import SwiftUI

/// 点击菜单栏叶子弹出的面板：内存状态、内存构成、占用最高的 App、常用操作。
@MainActor
struct MenuBarPanelView: View {
    @WatchViewModel private var viewModel: DashboardViewModel

    private let topAppLimit = 5

    init(viewModelSpec: ViewModelSpec<DashboardViewModel>) {
        self._viewModel = WatchViewModel(viewModelSpec)
    }

    private var state: DashboardState {
        viewModel.state
    }

    private var localizer: Localizer {
        state.localizer
    }

    /// 小屏幕（例如 13 寸 Air 的最大字号缩放）放不下整个面板，省掉内存构成，保证底部的操作可见。
    private var showsComposition: Bool {
        (NSScreen.main?.visibleFrame.height ?? 0) >= 760
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            header
            Hairline()
            memorySection
            Hairline()
            if showsComposition {
                compositionSection
                Hairline()
            }
            topApps
            Hairline()
            if let frontmostApp = state.frontmostApp {
                frontmostAppRow(frontmostApp)
                Hairline()
            }
            actions
        }
        .padding(12)
        .frame(width: 344)
        .background(Palette.window, in: shape)
        .overlay { shape.strokeBorder(Palette.hairline, lineWidth: 1) }
    }

    private var header: some View {
        HStack(spacing: 4) {
            LeafMark(color: state.isSystemMemoryGateOpen ? Tone.critical.mark : Palette.brand, size: 18)
            Text(AppIdentity.name)
                .font(.ui(.title, .semibold))
                .foregroundStyle(Palette.textPrimary)
                .padding(.leading, 2)
            Spacer(minLength: 8)
            IconButton(systemImage: "macwindow", help: localizer.t("panel.openMainWindow"), size: 28) {
                viewModel.openMainWindow(page: .overview)
            }
            IconButton(systemImage: "gearshape", help: localizer.t("menu.settings"), size: 28) {
                viewModel.openMainWindow(page: .settings)
            }
        }
    }

    // MARK: - 内存

    private var memorySection: some View {
        let ram = MemoryMetrics.ram(state)
        let swap = MemoryMetrics.swap(state)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ram.title)
                        .font(.ui(.caption))
                        .foregroundStyle(Palette.textSecondary)
                    MemoryValueText(metric: ram)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 6) {
                    MemoryStatusPill(
                        isExceeded: state.isExceeded,
                        isMemoryPressureCritical: state.isMemoryPressureCritical,
                        localizer: localizer
                    )
                    if let percent = ram.percent {
                        Text(localizer.t("overview.ramUsedPercent", percent))
                            .font(.ui(.caption))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
            }

            MemoryHistoryView(samples: state.memoryHistory, metric: ram, localizer: localizer, height: 32)

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Text(swap.title)
                        .foregroundStyle(Palette.textSecondary)
                    Spacer(minLength: 0)
                    Text("\(swap.value) / \(swap.total)")
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.textPrimary)
                        .monospacedDigit()
                }
                .font(.ui(.caption))
                MeterBar(progress: swap.progress, color: swap.tone.mark)
            }
            .help(swap.detail)
        }
    }

    private var compositionSection: some View {
        let segments = MemoryComposition.segments(state)
        return VStack(alignment: .leading, spacing: 8) {
            PanelSectionTitle(title: localizer.t("overview.composition")) {
                Text(ByteFormatter.memory(state.memory.totalPhysicalBytes))
                    .font(.ui(.caption))
                    .foregroundStyle(Palette.textTertiary)
            }
            MemoryCompositionBar(segments: segments)
            MemoryCompositionLegend(segments: segments, maxColumnCount: 2)
        }
    }

    // MARK: - App

    private var topApps: some View {
        let apps = state.apps.prefix(topAppLimit)
        let maxMemoryBytes = apps.map(\.memoryBytes).max() ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            PanelSectionTitle(title: localizer.t("panel.topApps")) {
                Button {
                    viewModel.openMainWindow(page: .apps)
                } label: {
                    HStack(spacing: 2) {
                        Text(localizer.t("panel.allApps", state.apps.count))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                }
                .buttonStyle(TextButtonStyle())
            }

            VStack(spacing: 0) {
                ForEach(apps) { app in
                    PanelAppRow(app: app, maxMemoryBytes: maxMemoryBytes, localizer: localizer) {
                        viewModel.focusApp(app.pid)
                        viewModel.openMainWindow(page: nil)
                    }
                }
            }
            .padding(.horizontal, -PanelAppRow.inset)

            Text(localizer.t("panel.summary", state.cleanableApps.count, state.idleChildGroupCount))
                .font(.ui(.caption))
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func frontmostAppRow(_ app: FrontmostAppInfo) -> some View {
        HStack(spacing: 8) {
            AppIconView(bundleID: app.bundleID, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.displayName)
                    .font(.ui(.caption, .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text(localizer.t("menu.frontmost"))
                    .font(.ui(.caption))
                    .foregroundStyle(Palette.textTertiary)
            }
            Spacer(minLength: 8)
            Toggle(
                localizer.t("menu.whitelist"),
                isOn: Binding(
                    get: { app.isWhitelisted },
                    set: { viewModel.setWhitelisted($0, bundleID: app.bundleID) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(Palette.accent)
            .font(.ui(.caption))
            .foregroundStyle(Palette.textSecondary)
        }
    }

    // MARK: - 操作

    private var actions: some View {
        VStack(spacing: 10) {
            CleanNowButton(viewModel: viewModel, localizer: localizer, fillsWidth: true)

            HStack {
                Button(updateTitle) {
                    viewModel.checkForUpdates()
                }
                .disabled(state.isCheckingForUpdates || state.isInstallingUpdate)

                Spacer()

                Button(localizer.t("menu.quit")) {
                    viewModel.quit()
                }
                .keyboardShortcut("q")
            }
            .buttonStyle(TextButtonStyle())
        }
    }

    private var updateTitle: String {
        if state.isInstallingUpdate {
            return localizer.t("menu.installingUpdate")
        }
        if state.isCheckingForUpdates {
            return localizer.t("menu.checkingForUpdates")
        }
        return localizer.t("menu.checkForUpdates")
    }
}

private struct PanelSectionTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.ui(.caption, .semibold))
                .foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 0)
            trailing()
        }
    }
}

private struct PanelAppRow: View {
    /// 悬停底色比内容左右各宽出的距离。
    static let inset: CGFloat = 6

    let app: DashboardApp
    let maxMemoryBytes: UInt64
    let localizer: Localizer
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                AppIconView(bundleID: app.bundleID, pid: app.pid, size: 16)
                VStack(spacing: 4) {
                    title
                    MeterBar(
                        progress: maxMemoryBytes > 0 ? Double(app.memoryBytes) / Double(maxMemoryBytes) : 0,
                        color: Palette.accent
                    )
                }
            }
            .padding(.horizontal, Self.inset)
            .padding(.vertical, 4)
            .background(
                isHovered ? Palette.hover : .clear,
                in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var title: some View {
        HStack(spacing: 6) {
            Text(app.displayName)
                .font(.ui(.caption, .semibold))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
            if app.status == .cleanable || app.status == .protected {
                Image(systemName: app.status.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(app.status.tone.mark)
                    .help(app.status.title(localizer))
            }
            Spacer(minLength: 8)
            Text(ByteFormatter.memory(app.memoryBytes))
                .font(.ui(.caption, .medium))
                .foregroundStyle(Palette.textSecondary)
                .monospacedDigit()
        }
    }
}
