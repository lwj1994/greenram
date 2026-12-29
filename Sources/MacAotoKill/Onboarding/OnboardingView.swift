import MacAotoKillCore
import SwiftUI

/// 首次启动的引导：介绍 GreenRAM 做什么、清理规则、以及之后在哪里找到它。
struct OnboardingView: View {
    static let size = CGSize(width: 720, height: 540)

    let localizer: Localizer
    let onFinish: () -> Void

    @State private var pageIndex = 0
    @State private var isMovingForward = true

    private struct Item {
        let systemImage: String
        let tone: Tone
        let title: String
        let detail: String
    }

    private enum Hero {
        case leaf
        case symbol(String, Tone)
    }

    private struct Page {
        let hero: Hero
        let title: String
        let message: String
        let items: [Item]
    }

    private var pages: [Page] {
        [
            Page(
                hero: .leaf,
                title: localizer.t("onboarding.welcomeTitle"),
                message: localizer.t("onboarding.welcomeMessage"),
                items: [
                    Item(systemImage: "square.grid.2x2", tone: .accent, title: localizer.t("onboarding.insightTitle"), detail: localizer.t("onboarding.insightDetail")),
                    Item(systemImage: "sparkles", tone: .warning, title: localizer.t("onboarding.cleanTitle"), detail: localizer.t("onboarding.cleanDetail")),
                    Item(systemImage: "terminal", tone: .autoQuit, title: localizer.t("onboarding.childTitle"), detail: localizer.t("onboarding.childDetail"))
                ]
            ),
            Page(
                hero: .symbol("slider.horizontal.3", .accent),
                title: localizer.t("onboarding.rulesTitle"),
                message: localizer.t("onboarding.rulesMessage", Self.minutes(MemoryPolicyDefaults.minimumBackgroundDuration)),
                items: [
                    Item(systemImage: "checkmark.shield.fill", tone: .good, title: localizer.t("menu.whitelist"), detail: localizer.t("onboarding.whitelistDetail")),
                    Item(systemImage: "power", tone: .autoQuit, title: localizer.t("settings.autoQuitApps"), detail: localizer.t("onboarding.autoQuitDetail")),
                    Item(systemImage: "macwindow", tone: .accent, title: localizer.t("onboarding.ordinaryTitle"), detail: localizer.t("onboarding.ordinaryDetail")),
                    Item(systemImage: "terminal", tone: .neutral, title: localizer.t("onboarding.childRuleTitle"), detail: localizer.t(
                        "onboarding.childRuleDetail",
                        Self.minutes(Self.childPolicy.idleDuration),
                        ByteFormatter.memory(Self.childPolicy.minimumMemoryBytes)
                    ))
                ]
            ),
            Page(
                hero: .symbol("checkmark", .good),
                title: localizer.t("onboarding.readyTitle"),
                message: localizer.t("onboarding.readyMessage"),
                items: [
                    Item(systemImage: "leaf.fill", tone: .good, title: localizer.t("onboarding.menuBarTitle"), detail: localizer.t("onboarding.menuBarDetail")),
                    Item(systemImage: "macwindow", tone: .accent, title: localizer.t("onboarding.mainWindowTitle"), detail: localizer.t("onboarding.mainWindowDetail")),
                    Item(systemImage: "slider.horizontal.3", tone: .neutral, title: localizer.t("onboarding.defaultsTitle"), detail: localizer.t(
                        "onboarding.defaultsDetail",
                        Self.minutes(MemoryPolicyDefaults.minimumBackgroundDuration),
                        ByteFormatter.memory(MemoryPolicyDefaults.defaultSwapLimitBytes),
                        MemoryPolicyDefaults.maxAppsPerSweep
                    ))
                ]
            )
        ]
    }

    private static let childPolicy = IdleChildProcessPolicy()

    private static func minutes(_ interval: TimeInterval) -> Int {
        Int(interval / 60)
    }

    private var isLastPage: Bool {
        pageIndex == pages.count - 1
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                pageView(pages[pageIndex])
                    .id(pageIndex)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: isMovingForward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: isMovingForward ? .leading : .trailing).combined(with: .opacity)
                        )
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            bottomBar
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Palette.window)
        // 窗口内容铺到标题栏下面，不忽略安全区的话整页会下移，底部按钮被裁掉。
        .ignoresSafeArea()
    }

    private func pageView(_ page: Page) -> some View {
        VStack(spacing: 16) {
            heroView(page.hero)

            VStack(spacing: 8) {
                Text(page.title)
                    .font(.ui(.number, .bold))
                    .foregroundStyle(Palette.textPrimary)
                Text(page.message)
                    .font(.ui(.body))
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 540)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(page.items.enumerated()), id: \.offset) { _, item in
                    itemRow(item)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .frame(maxWidth: 560)
        }
        .padding(.top, 36)
        .padding(.horizontal, 48)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func itemRow(_ item: Item) -> some View {
        HStack(spacing: 12) {
            TintedIcon(systemImage: item.systemImage, tone: item.tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.ui(.body, .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text(item.detail)
                    .font(.ui(.caption))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func heroView(_ hero: Hero) -> some View {
        switch hero {
        case .leaf:
            heroTile(fill: Tone.good.fill) {
                LeafMark(size: 36)
            }
        case .symbol(let systemImage, let tone):
            heroTile(fill: tone.fill) {
                Image(systemName: systemImage)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(tone.mark)
            }
        }
    }

    private func heroTile<Icon: View>(fill: Color, @ViewBuilder icon: () -> Icon) -> some View {
        icon()
            .frame(width: 56, height: 56)
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == pageIndex ? Palette.accent : Palette.track)
                        .frame(width: index == pageIndex ? 18 : 6, height: 6)
                }
            }
            .animation(.easeOut(duration: 0.18), value: pageIndex)

            Spacer()

            if pageIndex > 0 {
                Button(localizer.t("onboarding.back")) {
                    move(by: -1)
                }
                .buttonStyle(CapsuleButtonStyle())
                .keyboardShortcut(.leftArrow, modifiers: [])
            }

            Button(isLastPage ? localizer.t("onboarding.start") : localizer.t("onboarding.continue")) {
                if isLastPage {
                    onFinish()
                } else {
                    move(by: 1)
                }
            }
            .buttonStyle(CapsuleButtonStyle(role: .primary))
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private func move(by offset: Int) {
        isMovingForward = offset > 0
        withAnimation(.easeInOut(duration: 0.28)) {
            pageIndex = min(max(pageIndex + offset, 0), pages.count - 1)
        }
    }
}
