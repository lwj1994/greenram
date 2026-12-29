import AppleViewModel
import MacAotoKillCore
import SwiftUI

@MainActor
struct MainView: View {
    @WatchViewModel private var dashboard: DashboardViewModel
    @WatchViewModel private var settings: SettingsViewModel
    private let dashboardSpec: ViewModelSpec<DashboardViewModel>
    private let settingsSpec: ViewModelSpec<SettingsViewModel>

    init(
        dashboardSpec: ViewModelSpec<DashboardViewModel>,
        settingsSpec: ViewModelSpec<SettingsViewModel>
    ) {
        self.dashboardSpec = dashboardSpec
        self.settingsSpec = settingsSpec
        self._dashboard = WatchViewModel(dashboardSpec)
        self._settings = WatchViewModel(settingsSpec)
    }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(state: dashboard.state, settings: settings.state, viewModel: dashboard)
                .padding(.top, MainWindowLayout.headerHeight)
                .padding([.leading, .bottom], 8)
                // 侧栏的投影要落在页面上，不能被页面标题条的底色切断。
                .zIndex(1)
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.window)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var detail: some View {
        switch dashboard.state.page {
        case .overview:
            OverviewPage(viewModelSpec: dashboardSpec)
        case .apps:
            AppsPage(viewModelSpec: dashboardSpec)
        case .systemProcesses:
            SystemProcessesPage(viewModelSpec: dashboardSpec)
        case .events:
            EventsPage(viewModelSpec: dashboardSpec)
        case .autoQuit:
            SettingsView(viewModelSpec: settingsSpec, page: .autoQuit)
        case .idleTimes:
            SettingsView(viewModelSpec: settingsSpec, page: .idleTimes)
        case .memoryLimits:
            SettingsView(viewModelSpec: settingsSpec, page: .memoryLimits)
        case .whitelist:
            SettingsView(viewModelSpec: settingsSpec, page: .whitelist)
        case .settings:
            SettingsView(viewModelSpec: settingsSpec, page: .general)
        }
    }
}

extension MainPage {
    func title(_ localizer: Localizer) -> String {
        switch self {
        case .overview: return localizer.t("sidebar.overview")
        case .apps: return localizer.t("menu.backgroundApps")
        case .systemProcesses: return localizer.t("systemProcesses.title")
        case .events: return localizer.t("menu.recentEvents")
        case .autoQuit: return localizer.t("settings.autoQuitApps")
        case .idleTimes: return localizer.t("settings.appIdleTimes")
        case .memoryLimits: return localizer.t("settings.appMemoryLimits")
        case .whitelist: return localizer.t("menu.whitelist")
        case .settings: return localizer.t("sidebar.settings")
        }
    }

    var systemImage: String {
        switch self {
        case .overview: return "gauge.medium"
        case .apps: return "square.grid.2x2"
        case .systemProcesses: return "gearshape.2"
        case .events: return "clock.arrow.circlepath"
        case .autoQuit: return "power.circle"
        case .idleTimes: return "timer"
        case .memoryLimits: return "memorychip"
        case .whitelist: return "checkmark.shield"
        case .settings: return "gearshape"
        }
    }
}

// MARK: - 侧栏

/// 浮在窗口上的侧栏：分组导航、常驻内存状态、底部图标操作。
private struct Sidebar: View {
    let state: DashboardState
    let settings: SettingsState
    /// 只用来触发操作。要显示的数据按值传进来：引用一直不变，SwiftUI 会认为侧栏没变而不重绘。
    let viewModel: DashboardViewModel

    private var localizer: Localizer {
        state.localizer
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                navigation
                    .padding(12)
            }
            SidebarMemoryStatus(state: state)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            Hairline()
                .padding(.horizontal, 12)
            footer
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
        }
        // 各语言的标签长短差很多，宽度由最长的一行决定。
        .frame(minWidth: MainWindowLayout.sidebarWidth.lowerBound, maxWidth: MainWindowLayout.sidebarWidth.upperBound)
        .fixedSize(horizontal: true, vertical: false)
        .floatingSurface(in: RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 4) {
            groupTitle(localizer.t("sidebar.monitor"))
            row(.overview)
            row(.apps, count: state.cleanableApps.count, tone: .warning)
            row(.systemProcesses, count: state.suspectedLeakPIDs.count, tone: .critical)
            row(.events)

            groupTitle(localizer.t("settings.rules"))
                .padding(.top, 8)
            row(.autoQuit, count: settings.autoQuitItems.count)
            row(.idleTimes, count: settings.appIdleTimeItems.count)
            row(.memoryLimits, count: settings.appMemoryLimitItems.count)
            row(.whitelist, count: settings.whitelistItems.count)

            row(.settings)
                .padding(.top, 12)
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title)
            .font(.ui(.caption, .medium))
            .foregroundStyle(Palette.textTertiary)
            .padding(.horizontal, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ page: MainPage, count: Int = 0, tone: Tone = .neutral) -> some View {
        SidebarRow(
            title: page.title(localizer),
            systemImage: page.systemImage,
            count: count,
            countTone: tone,
            isSelected: state.page == page
        ) {
            viewModel.select(page)
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            IconButton(systemImage: "arrow.down.circle", help: localizer.t("menu.checkForUpdates")) {
                viewModel.checkForUpdates()
            }
            .disabled(state.isCheckingForUpdates || state.isInstallingUpdate)
            IconButton(systemImage: "questionmark.circle", help: localizer.t("settings.onboarding")) {
                viewModel.showOnboarding()
            }
            Spacer(minLength: 0)
            IconButton(systemImage: "power", help: localizer.t("mainMenu.quit", AppIdentity.name)) {
                viewModel.quit()
            }
        }
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let count: Int
    let countTone: Tone
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.ui(.body))
                    .frame(width: 20)
                Text(title)
                    .font(.ui(.body, isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 {
                    Text("\(count)")
                        .font(.ui(.caption, .medium))
                        .monospacedDigit()
                        .foregroundStyle(countTone.text)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 20, minHeight: 18)
                        .background(countTone.fill, in: RoundedRectangle(cornerRadius: Radius.tag, style: .continuous))
                }
            }
            .foregroundStyle(isSelected ? Palette.accentText : Palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(background, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }

    private var background: Color {
        if isSelected { return Tone.accent.fill }
        return isHovered ? Palette.hover : .clear
    }
}

/// 切到任何一页都看得见的内存状态。
private struct SidebarMemoryStatus: View {
    let state: DashboardState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                LeafMark(color: state.isSystemMemoryGateOpen ? Tone.critical.mark : Palette.brand, size: 16)
                MemoryStatusPill(
                    isExceeded: state.isExceeded,
                    isMemoryPressureCritical: state.isMemoryPressureCritical,
                    localizer: state.localizer
                )
            }
            meter(MemoryMetrics.ram(state), value: PercentFormatter.compact(state.memory.usedPhysicalPercent))
            meter(MemoryMetrics.swap(state), value: ByteFormatter.memory(state.memory.swapUsedBytes))
        }
    }

    private func meter(_ metric: MemoryMetric, value: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Text(metric.title)
                    .foregroundStyle(Palette.textTertiary)
                Spacer(minLength: 0)
                Text(value)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.textPrimary)
                    .monospacedDigit()
            }
            .font(.ui(.caption))
            .lineLimit(1)
            MeterBar(progress: metric.progress, color: metric.tone.mark)
        }
    }
}
