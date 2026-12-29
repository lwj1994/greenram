import AppleViewModel
import MacAotoKillCore
import SwiftUI

@MainActor
struct AppsPage: View {
    private enum Filter: CaseIterable, Hashable {
        case all
        case cleanable
        case protected
        case autoQuit
    }

    @WatchViewModel private var viewModel: DashboardViewModel
    @State private var filter: Filter = .all
    @State private var searchText = ""
    @State private var expandedPIDs: Set<pid_t> = []
    @State private var highlightedPID: pid_t?

    init(viewModelSpec: ViewModelSpec<DashboardViewModel>) {
        self._viewModel = WatchViewModel(viewModelSpec)
    }

    private var state: DashboardState {
        viewModel.state
    }

    private var localizer: Localizer {
        state.localizer
    }

    private var filteredApps: [DashboardApp] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return state.apps.filter { app in
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .cleanable: matchesFilter = app.status == .cleanable
            case .protected: matchesFilter = app.status == .protected
            case .autoQuit: matchesFilter = app.isAutoQuit
            }
            guard matchesFilter else { return false }
            guard !query.isEmpty else { return true }
            return app.displayName.localizedCaseInsensitiveContains(query)
                || app.bundleID.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            PageScaffold(title: localizer.t("menu.backgroundApps")) {
                CleanNowButton(viewModel: viewModel, localizer: localizer)
            } content: {
                HStack(spacing: 12) {
                    SegmentedControl(values: Filter.allCases, selection: $filter, title: title(for:))
                    Spacer(minLength: 0)
                    SearchField(text: $searchText, prompt: localizer.t("apps.search"))
                        .frame(width: 240)
                }
                appList(filteredApps)
            }
            .onAppear {
                focusRequestedApp(proxy)
            }
            .onChange(of: state.focusedAppPID) { _ in
                focusRequestedApp(proxy)
            }
        }
    }

    private func appList(_ apps: [DashboardApp]) -> some View {
        let maxMemoryBytes = state.apps.map(\.memoryBytes).max() ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            Text(localizer.t("apps.subtitle", state.apps.count, ByteFormatter.memory(state.totalAppMemoryBytes)))
                .font(.ui(.caption))
                .foregroundStyle(Palette.textTertiary)
                .padding(.horizontal, 8)
                .padding(.top, 4)

            if apps.isEmpty {
                EmptyPlaceholder(systemImage: "magnifyingglass", title: localizer.t("apps.empty"))
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(apps) { app in
                        AppRow(
                            app: app,
                            maxMemoryBytes: maxMemoryBytes,
                            isExpanded: expandedPIDs.contains(app.pid),
                            isHighlighted: highlightedPID == app.pid,
                            localizer: localizer,
                            viewModel: viewModel,
                            onToggleExpanded: { toggleExpanded(app.pid) }
                        )
                        .id(app.pid)
                    }
                }
            }
        }
        .card(padding: 8)
    }

    private func title(for filter: Filter) -> String {
        switch filter {
        case .all: return localizer.t("apps.filterAll")
        case .cleanable: return localizer.t("menu.cleanable")
        case .protected: return localizer.t("menu.protected")
        case .autoQuit: return localizer.t("apps.filterAutoQuit")
        }
    }

    private func toggleExpanded(_ pid: pid_t) {
        withAnimation(.easeOut(duration: 0.15)) {
            if expandedPIDs.contains(pid) {
                expandedPIDs.remove(pid)
            } else {
                expandedPIDs.insert(pid)
            }
        }
    }

    private func focusRequestedApp(_ proxy: ScrollViewProxy) {
        guard let pid = state.focusedAppPID else { return }
        filter = .all
        searchText = ""
        expandedPIDs.insert(pid)
        highlightedPID = pid
        viewModel.clearFocusedApp()
        DispatchQueue.main.async {
            withAnimation {
                proxy.scrollTo(pid, anchor: .center)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation {
                if highlightedPID == pid {
                    highlightedPID = nil
                }
            }
        }
    }
}

private struct AppRow: View {
    let app: DashboardApp
    let maxMemoryBytes: UInt64
    let isExpanded: Bool
    let isHighlighted: Bool
    let localizer: Localizer
    let viewModel: DashboardViewModel
    let onToggleExpanded: () -> Void

    @State private var isHovered = false

    private var hasChildren: Bool {
        !app.children.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
                .contentShape(Rectangle())
                .onTapGesture {
                    if hasChildren {
                        onToggleExpanded()
                    }
                }

            if isExpanded && hasChildren {
                ChildProcessList(app: app, localizer: localizer)
                    // 与标题左对齐：行内边距 8 + 图标 28 + 间距 12。
                    .padding(.leading, 48)
                    .padding(.trailing, 8)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
            }
        }
        .background(background, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .onHover { isHovered = $0 }
        .contextMenu {
            AppRuleMenuItems(app: app, viewModel: viewModel, localizer: localizer)
        }
    }

    private var summary: some View {
        UsageRow(
            title: app.displayName,
            detail: detailLine,
            memoryBytes: app.memoryBytes,
            maxMemoryBytes: maxMemoryBytes
        ) {
            AppIconView(bundleID: app.bundleID, pid: app.pid, size: 28)
        } badges: {
            // 「监控中」是默认状态，说明行的计时已经说明，不再逐行挂标签。
            if app.status != .waiting {
                StatusBadge(app.status, localizer: localizer)
            }
            if app.isAutoQuit {
                StatusBadge(title: localizer.t("apps.filterAutoQuit"), systemImage: "power", tone: .autoQuit)
            }
        } trailing: {
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .opacity(hasChildren ? 1 : 0)
            Menu {
                AppRuleMenuItems(app: app, viewModel: viewModel, localizer: localizer)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(app.isOwnApp)
        }
    }

    private var background: Color {
        if isHighlighted { return Tone.accent.fill }
        return isHovered ? Palette.hover : .clear
    }

    private var detailLine: String {
        var parts: [String] = []
        if app.isOwnApp {
            parts.append(localizer.t("apps.ownApp"))
        } else if app.status == .foreground {
            parts.append(localizer.t("status.foreground"))
        } else {
            parts.append(
                localizer.t(
                    "apps.backgroundProgress",
                    DurationFormatter.plain(app.backgroundDuration, localizer: localizer),
                    DurationFormatter.plain(app.backgroundThreshold, localizer: localizer)
                )
            )
        }
        switch app.cleanupTrigger {
        case .autoQuitRule, nil:
            break // Auto-Quit 在行首已有徽标
        case .appMemory(let limit):
            parts.append(localizer.t("cleanup.trigger.appMemory", ByteFormatter.memory(limit)))
        case .memoryPressure:
            parts.append(localizer.t("status.memoryPressureCritical"))
        case .systemMemory:
            parts.append(localizer.t("cleanup.trigger.systemMemory"))
        }
        // 触发原因已经写出上限时不重复；其他情况照常显示配置的上限。
        if let limit = app.memoryLimitBytes, app.cleanupTrigger != .appMemory(limitBytes: limit) {
            parts.append(localizer.t("apps.memoryLimit", ByteFormatter.memory(limit)))
        }
        if app.childProcessCount > 0 {
            parts.append(localizer.t("menu.childProcessCount", app.childProcessCount))
        }
        return parts.joined(separator: " · ")
    }
}

private struct ChildProcessList: View {
    let app: DashboardApp
    let localizer: Localizer

    private let visibleLimit = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localizer.t("apps.childProcesses", app.childProcessCount, ByteFormatter.memory(app.childMemoryBytes)))
                .font(.ui(.caption, .semibold))
                .foregroundStyle(Palette.textSecondary)

            ForEach(app.children.prefix(visibleLimit), id: \.label) { summary in
                HStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textTertiary)
                    Text(summary.processCount > 1 ? "\(summary.label) ×\(summary.processCount)" : summary.label)
                        .font(.system(size: TextSize.caption.rawValue, design: .monospaced))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if summary.cleanableCount > 0 {
                        StatusBadge(
                            title: localizer.t("menu.childProcessCleanable", summary.cleanableCount),
                            systemImage: "moon.zzz.fill",
                            tone: .autoQuit
                        )
                    }
                    Spacer(minLength: 8)
                    Text(ByteFormatter.memory(summary.memoryBytes))
                        .font(.ui(.caption, .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .monospacedDigit()
                }
            }

            let hidden = app.children.dropFirst(visibleLimit)
            if !hidden.isEmpty {
                Text(
                    localizer.t(
                        "menu.childProcessOthers",
                        hidden.reduce(0) { $0 + $1.processCount },
                        ByteFormatter.memory(hidden.reduce(0) { $0 + $1.memoryBytes })
                    )
                )
                .font(.ui(.caption))
                .foregroundStyle(Palette.textTertiary)
            }
        }
    }
}
