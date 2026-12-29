import AppleViewModel
import Darwin
import MacAotoKillCore
import SwiftUI

/// 不属于任何 App 的进程，按内存排序。右键可强制退出；root 进程会弹管理员密码框。
@MainActor
struct SystemProcessesPage: View {
    @WatchViewModel private var viewModel: DashboardViewModel
    @State private var searchText = ""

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
        PageScaffold(title: localizer.t("systemProcesses.title")) {
            SearchField(text: $searchText, prompt: localizer.t("systemProcesses.search"))
                .frame(width: 240)
        } content: {
            if let summary = state.systemProcesses {
                InfoBanner(
                    text: localizer.t("systemProcesses.subtitle", summary.processes.count, ByteFormatter.memory(summary.totalMemoryBytes))
                )
                treemapCard(summary)
                processList(summary)
            } else {
                SystemProcessesLoadingView(localizer: localizer)
            }
        }
    }

    private func treemapCard(_ summary: SystemProcessSummary) -> some View {
        VStack(alignment: .trailing, spacing: 12) {
            SystemProcessTreemapLegend(localizer: localizer)
            SystemProcessTreemapView(
                processes: summary.processes,
                suspectedLeakPIDs: state.suspectedLeakPIDs,
                localizer: localizer,
                viewModel: viewModel,
                onSelect: { process in searchText = process.map { String($0.pid) } ?? "" }
            )
            .frame(height: 280)
        }
        .card()
    }

    @ViewBuilder
    private func processList(_ summary: SystemProcessSummary) -> some View {
        let processes = filtered(summary.processes)
        if !processes.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(processes) { process in
                    SystemProcessRow(
                        process: process,
                        isSuspectedLeak: state.suspectedLeakPIDs.contains(process.pid),
                        maxMemoryBytes: summary.processes.first?.memoryBytes ?? 0,
                        localizer: localizer,
                        viewModel: viewModel
                    )
                }
            }
            .card(padding: 8)
        }
    }

    private func filtered(_ processes: [SystemProcessUsage]) -> [SystemProcessUsage] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return processes }
        return processes.filter { process in
            process.name.localizedCaseInsensitiveContains(query) || String(process.pid) == query
        }
    }
}

/// 概览页的系统进程卡片：平铺图，点击进入系统进程页。
struct SystemProcessesCard: View {
    let state: DashboardState
    /// 只用来触发操作。要显示的数据按值传进来：引用一直不变，SwiftUI 会认为卡片没变而不重绘。
    let viewModel: DashboardViewModel

    private var localizer: Localizer {
        state.localizer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(
                title: localizer.t("systemProcesses.title"),
                subtitle: state.systemProcesses.map {
                    localizer.t("systemProcesses.cardHint", $0.processes.count, ByteFormatter.memory($0.totalMemoryBytes))
                }
            ) {
                HStack(spacing: 16) {
                    SystemProcessTreemapLegend(localizer: localizer)
                    Button {
                        viewModel.select(.systemProcesses)
                    } label: {
                        HStack(spacing: 2) {
                            Text(localizer.t("systemProcesses.showAll"))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                        }
                    }
                    .buttonStyle(TextButtonStyle())
                }
            }

            if let summary = state.systemProcesses {
                SystemProcessTreemapView(
                    processes: summary.processes,
                    suspectedLeakPIDs: state.suspectedLeakPIDs,
                    localizer: localizer,
                    viewModel: viewModel,
                    onSelect: { _ in viewModel.select(.systemProcesses) }
                )
                .frame(height: 320)
            } else {
                SystemProcessesLoadingView(localizer: localizer)
            }
        }
        .card()
    }
}

private struct SystemProcessesLoadingView: View {
    let localizer: Localizer

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(localizer.t("systemProcesses.loading"))
                .font(.ui(.caption))
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

private struct SystemProcessRow: View {
    let process: SystemProcessUsage
    let isSuspectedLeak: Bool
    let maxMemoryBytes: UInt64
    let localizer: Localizer
    let viewModel: DashboardViewModel

    @State private var isHovered = false

    var body: some View {
        UsageRow(
            title: process.name,
            detail: detailLine,
            memoryBytes: process.memoryBytes,
            maxMemoryBytes: maxMemoryBytes,
            tone: isSuspectedLeak ? .critical : .accent
        ) {
            TintedIcon(
                systemImage: process.isRoot ? "lock.fill" : "gearshape.fill",
                tone: isSuspectedLeak ? .critical : .neutral,
                size: 28
            )
        } badges: {
            if isSuspectedLeak {
                StatusBadge(
                    title: localizer.t("systemProcesses.suspectedLeak"),
                    systemImage: "exclamationmark.triangle.fill",
                    tone: .critical
                )
            }
        } trailing: {
            EmptyView()
        }
        .background(
            isHovered ? Palette.hover : .clear,
            in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .help(process.entry.executablePath ?? process.name)
        .contextMenu {
            SystemProcessMenuItems(process: process, localizer: localizer, viewModel: viewModel)
        }
    }

    private var detailLine: String {
        let owner = process.isRoot
            ? "root"
            : (process.entry.userID == getuid() ? localizer.t("systemProcesses.currentUser") : Self.userName(process.entry.userID))
        return "PID \(process.pid) · \(owner)"
    }

    private static func userName(_ userID: uid_t) -> String {
        guard let passwd = getpwuid(userID) else { return "uid \(userID)" }
        return String(cString: passwd.pointee.pw_name)
    }
}

/// 系统进程的右键菜单：关键进程不能结束；root 等其他用户的进程会弹管理员密码框。
struct SystemProcessMenuItems: View {
    let process: SystemProcessUsage
    let localizer: Localizer
    let viewModel: DashboardViewModel

    var body: some View {
        if process.isProtected {
            Text(localizer.t("systemProcesses.protected"))
        } else {
            Button(
                localizer.t(process.entry.userID == getuid() ? "apps.forceQuit" : "systemProcesses.forceQuitAdmin", process.name),
                role: .destructive
            ) {
                viewModel.forceQuitSystemProcess(process)
            }
        }
    }
}
