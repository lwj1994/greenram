import AppleViewModel
import AppKit
import MacAotoKillCore
import SwiftUI

enum SettingsPage {
    case autoQuit
    case idleTimes
    case memoryLimits
    case whitelist
    case general
}

/// 主窗口里的规则页和设置页。
@MainActor
struct SettingsView: View {
    @WatchViewModel private var viewModel: SettingsViewModel
    private let page: SettingsPage

    init(viewModelSpec: ViewModelSpec<SettingsViewModel>, page: SettingsPage) {
        self._viewModel = WatchViewModel(viewModelSpec)
        self.page = page
    }

    private var state: SettingsState {
        viewModel.state
    }

    private var localizer: Localizer {
        viewModel.localizer
    }

    var body: some View {
        pageContent
            .onAppear {
                viewModel.load()
                viewModel.refreshMemory()
            }
            .alert(localizer.t("settings.resetConfirmTitle"), isPresented: resetConfirmationBinding) {
                Button(localizer.t("settings.cancel"), role: .cancel) {}
                Button(localizer.t("settings.resetConfirmButton"), role: .destructive) {
                    viewModel.resetDefaults()
                }
            } message: {
                Text(localizer.t("settings.resetConfirmMessage"))
            }
            .alert(localizer.t("settings.ruleBlockedByWhitelistTitle"), isPresented: blockedWhitelistedRuleBinding) {
                Button(localizer.t("update.ok"), role: .cancel) {}
            } message: {
                Text(localizer.t("settings.ruleBlockedByWhitelistMessage", state.blockedWhitelistedRuleBundleID ?? ""))
            }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .autoQuit:
            autoQuitPage
        case .idleTimes:
            idleTimesPage
        case .memoryLimits:
            memoryLimitsPage
        case .whitelist:
            whitelistPage
        case .general:
            generalPage
        }
    }

    // MARK: - 规则页

    private var autoQuitPage: some View {
        rulePage(
            title: localizer.t("settings.autoQuitApps"),
            hint: localizer.t("settings.autoQuitAppsHint"),
            items: state.autoQuitItems,
            emptyTitle: localizer.t("settings.noAutoQuitItems"),
            newBundleID: newAutoQuitBundleIDBinding,
            canAdd: viewModel.canAddAutoQuitBundleID,
            onChoose: viewModel.chooseAutoQuitApplications,
            onAdd: viewModel.addAutoQuitBundleID
        ) { item in
            appRow(
                bundleID: item.bundleID,
                displayName: item.displayName,
                icon: item.icon,
                removeHelp: localizer.t("settings.removeAutoQuitApp", item.bundleID),
                onRemove: { viewModel.removeAutoQuitBundleID(item.bundleID) }
            )
        }
    }

    private var idleTimesPage: some View {
        rulePage(
            title: localizer.t("settings.appIdleTimes"),
            hint: localizer.t("settings.appIdleTimesHint"),
            items: state.appIdleTimeItems,
            emptyTitle: localizer.t("settings.noAppIdleTimeItems"),
            newBundleID: newIdleTimeBundleIDBinding,
            canAdd: viewModel.canAddIdleTimeBundleID,
            onChoose: viewModel.chooseIdleTimeApplications,
            onAdd: viewModel.addIdleTimeBundleID
        ) { item in
            appRow(
                bundleID: item.bundleID,
                displayName: item.displayName,
                icon: item.icon,
                removeHelp: localizer.t("settings.removeAppIdleTime", item.bundleID),
                onRemove: { viewModel.removeIdleTimeBundleID(item.bundleID) }
            ) {
                valueField(
                    appIdleTimeBinding(for: item.bundleID),
                    label: localizer.t("settings.appIdleTimes"),
                    unit: "min",
                    presets: Self.timeoutPresetMinutes
                )
            }
        }
    }

    private var memoryLimitsPage: some View {
        rulePage(
            title: localizer.t("settings.appMemoryLimits"),
            hint: localizer.t("settings.appMemoryLimitsHint"),
            items: state.appMemoryLimitItems,
            emptyTitle: localizer.t("settings.noAppMemoryLimitItems"),
            newBundleID: newMemoryLimitBundleIDBinding,
            canAdd: viewModel.canAddMemoryLimitBundleID,
            onChoose: viewModel.chooseMemoryLimitApplications,
            onAdd: viewModel.addMemoryLimitBundleID
        ) { item in
            appRow(
                bundleID: item.bundleID,
                displayName: item.displayName,
                icon: item.icon,
                removeHelp: localizer.t("settings.removeAppMemoryLimit", item.bundleID),
                onRemove: { viewModel.removeMemoryLimitBundleID(item.bundleID) }
            ) {
                valueField(
                    appMemoryLimitBinding(for: item.bundleID),
                    label: localizer.t("settings.appMemoryLimits"),
                    unit: "GB"
                )
            }
        }
    }

    private var whitelistPage: some View {
        rulePage(
            title: localizer.t("menu.whitelist"),
            hint: localizer.t("settings.whitelistHint"),
            items: state.whitelistItems,
            emptyTitle: localizer.t("menu.noWhitelistItems"),
            newBundleID: newWhitelistBundleIDBinding,
            canAdd: viewModel.canAddWhitelistBundleID,
            onChoose: viewModel.chooseWhitelistApplications,
            onAdd: viewModel.addWhitelistBundleID
        ) { item in
            appRow(
                bundleID: item.bundleID,
                displayName: item.displayName,
                icon: item.icon,
                badge: item.isDefaultSeed ? localizer.t("settings.defaultWhitelistSeed") : nil,
                removeHelp: localizer.t("menu.removeBundleID", item.bundleID),
                onRemove: { viewModel.removeWhitelistBundleID(item.bundleID) }
            )
        }
    }

    /// 四种规则共用的版式：说明条，按 Bundle ID 添加，已加入的 App。
    private func rulePage<Item: Identifiable, Row: View>(
        title: String,
        hint: String,
        items: [Item],
        emptyTitle: String,
        newBundleID: Binding<String>,
        canAdd: Bool,
        onChoose: @escaping () -> Void,
        onAdd: @escaping () -> Void,
        @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        PageScaffold(title: title) {
            Button(action: onChoose) {
                Label(localizer.t("settings.chooseApp"), systemImage: "plus")
            }
            .buttonStyle(CapsuleButtonStyle(role: .primary))
        } content: {
            InfoBanner(text: hint)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    TextField(localizer.t("settings.bundleIDPlaceholder"), text: newBundleID)
                        .font(.system(size: TextSize.caption.rawValue, design: .monospaced))
                        .onSubmit(onAdd)
                        .inputField()
                    Button(localizer.t("settings.addBundleID"), action: onAdd)
                        .buttonStyle(CapsuleButtonStyle())
                        .disabled(!canAdd)
                }
                .padding(12)

                Hairline()

                if items.isEmpty {
                    EmptyPlaceholder(systemImage: "app.dashed", title: emptyTitle)
                } else {
                    ForEach(items) { item in
                        row(item)
                        if item.id != items.last?.id {
                            Hairline()
                        }
                    }
                }
            }
            .card(padding: 0)
        }
    }

    private func appRow<Controls: View>(
        bundleID: String,
        displayName: String,
        icon: NSImage,
        badge: String? = nil,
        removeHelp: String,
        onRemove: @escaping () -> Void,
        @ViewBuilder controls: () -> Controls = { EmptyView() }
    ) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(displayName)
                        .font(.ui(.body, .semibold))
                        .foregroundStyle(Palette.textPrimary)
                    if let badge {
                        StatusBadge(title: badge, tone: .neutral)
                    }
                }
                .frame(height: 20)
                Text(bundleID)
                    .font(.system(size: TextSize.caption.rawValue, design: .monospaced))
                    .foregroundStyle(Palette.textTertiary)
                    .truncationMode(.middle)
            }
            .lineLimit(1)

            Spacer(minLength: 0)

            controls()
            IconButton(systemImage: "trash", help: removeHelp, action: onRemove)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
    }

    // MARK: - 设置页

    private var generalPage: some View {
        PageScaffold(title: localizer.t("sidebar.settings")) {
            section(localizer.t("settings.releaseThresholds")) {
                thresholdRows
            }
            section(localizer.t("settings.general")) {
                generalRows
            }
            section(localizer.t("settings.updates")) {
                updateRows
            }
        }
    }

    @ViewBuilder
    private var thresholdRows: some View {
        sliderRow(
            title: localizer.t("settings.defaultBackgroundTime"),
            value: minimumBackgroundMinutesBinding,
            range: (MemoryPolicyDefaults.minimumConfigurableBackgroundDuration / 60)...240,
            unit: "min",
            presets: Self.timeoutPresetMinutes
        )
        Hairline()
        toggleRow(title: localizer.t("settings.swapLimitEnabled"), isOn: swapLimitEnabledBinding)
        if state.swapLimitEnabled {
            Hairline()
            sliderRow(
                title: localizer.t("settings.swapLimit"),
                detail: localizer.t("settings.swapMinimumHint"),
                value: swapLimitGBBinding,
                range: swapLimitGBRange,
                unit: "GB",
                tint: isSwapExceeded ? Tone.critical.mark : Palette.accent
            )
        }
        Hairline()
        settingRow(
            title: localizer.t("settings.resetDefaults"),
            detail: localizer.t("settings.resetConfirmMessage")
        ) {
            Button(localizer.t("settings.resetConfirmButton")) {
                viewModel.setResetConfirmationPresented(true)
            }
            .buttonStyle(CapsuleButtonStyle(role: .destructive))
        }
    }

    @ViewBuilder
    private var generalRows: some View {
        settingRow(title: localizer.t("settings.language")) {
            languageMenu
        }
        Hairline()
        settingRow(
            title: localizer.t("settings.onboarding"),
            detail: localizer.t("settings.onboardingHint")
        ) {
            Button(localizer.t("settings.showOnboarding"), action: viewModel.showOnboarding)
                .buttonStyle(CapsuleButtonStyle())
        }
        Hairline()
        settingRow(
            title: localizer.t("settings.logs"),
            detail: localizer.t("settings.logRetentionHint")
        ) {
            Button(localizer.t("settings.exportLogs"), action: viewModel.exportLogs)
                .buttonStyle(CapsuleButtonStyle())
        }
    }

    /// 系统下拉按钮的箭头跟随用户在系统设置里选的强调色，这里自己画成胶囊。
    private var languageMenu: some View {
        Menu {
            Picker(localizer.t("settings.language"), selection: languageCodeBinding) {
                ForEach(AppLanguage.allCases, id: \.storageCode) { language in
                    Text(language.nativeDisplayName).tag(language.storageCode)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(AppLanguage.from(storageCode: state.languageCode).nativeDisplayName)
                    .font(.ui(.body, .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 32)
            .floatingSurface(in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(localizer.t("settings.language"))
    }

    @ViewBuilder
    private var updateRows: some View {
        toggleRow(
            title: localizer.t("settings.automaticUpdateReminder"),
            detail: localizer.t("settings.automaticUpdateReminderHint"),
            isOn: automaticUpdateReminderEnabledBinding
        )
        Hairline()
        settingRow(title: localizer.t("settings.version"), detail: state.appVersion) {
            Button(localizer.t("menu.checkForUpdates"), action: viewModel.checkForUpdates)
                .buttonStyle(CapsuleButtonStyle())
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: title)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .card(padding: 0)
        }
        .padding(.bottom, 4)
    }

    private func settingRow<Control: View>(
        title: String,
        detail: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 16) {
            rowLabel(title: title, detail: detail)
            // 控件高矮不一，统一占 32 高，没有说明文字的行也一样高。
            control()
                .frame(height: 32)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func toggleRow(title: String, detail: String? = nil, isOn: Binding<Bool>) -> some View {
        settingRow(title: title, detail: detail) {
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Palette.accent)
        }
    }

    /// 数值在标题右侧，滑块独占一行，说明再长也不会挤窄滑块。
    private func sliderRow(
        title: String,
        detail: String? = nil,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        unit: String,
        tint: Color = Palette.accent,
        presets: [Double] = []
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                rowLabel(title: title, detail: detail)
                valueField(value, label: title, unit: unit, presets: presets)
            }
            Slider(value: value, in: range) {
                Text(title)
            }
            .labelsHidden()
            .tint(tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func rowLabel(title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.ui(.body, .semibold))
                .foregroundStyle(Palette.textPrimary)
            if let detail {
                Text(detail)
                    .font(.ui(.caption))
                    .foregroundStyle(Palette.textTertiary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 数值输入

    /// 常用超时，单位分钟。
    private static let timeoutPresetMinutes: [Double] = [1, 3, 5, 10, 30]

    private func valueField(
        _ value: Binding<Double>,
        label: String,
        unit: String,
        presets: [Double] = []
    ) -> some View {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        // 输入框获得焦点时会把显示的数值回写一次。滑块存的是没取整的小数，所以按显示的数值比较，
        // 没变就不往下传，否则点一下就会改动设置并多记一条「设置已更新」。
        let editedValue = Binding(
            get: { value.wrappedValue },
            set: { if $0.formatted(format) != value.wrappedValue.formatted(format) { value.wrappedValue = $0 } }
        )
        return HStack(spacing: 6) {
            TextField(label, value: editedValue, format: format)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .inputField()
                .frame(width: 72)
            Text(unit)
                .font(.ui(.caption))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 24, alignment: .leading)
            if !presets.isEmpty {
                presetMenu(value, presets: presets, unit: unit)
            }
        }
    }

    /// 常用值下拉：点选直接写入，当前值打勾；不在预设里的值仍可手动输入。
    private func presetMenu(_ value: Binding<Double>, presets: [Double], unit: String) -> some View {
        Menu {
            ForEach(presets, id: \.self) { preset in
                Toggle(
                    "\(Int(preset)) \(unit)",
                    isOn: Binding(
                        get: { value.wrappedValue == preset },
                        set: { if $0 { value.wrappedValue = preset } }
                    )
                )
            }
        } label: {
            Image(systemName: "chevron.down")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(localizer.t("settings.timeoutPresets"))
    }

    // MARK: - 状态绑定

    private var isSwapExceeded: Bool {
        state.swapLimitEnabled && state.memorySnapshot.swapUsedBytes >= swapLimitBytes
    }

    private var swapLimitBytes: UInt64 {
        UInt64(clampedSwapLimitGB * Double(1024 * 1024 * 1024))
    }

    private var swapLimitGBRange: ClosedRange<Double> {
        swapLimitMinimumGB...swapLimitMaximumGB
    }

    private var clampedSwapLimitGB: Double {
        min(swapLimitMaximumGB, max(swapLimitMinimumGB, state.swapLimitGB))
    }

    private var swapLimitMinimumGB: Double {
        Double(MemoryPolicyDefaults.minimumSwapLimitBytes) / Double(1024 * 1024 * 1024)
    }

    private var swapLimitMaximumGB: Double {
        Double(MemoryPolicyDefaults.maximumSwapLimitBytes) / Double(1024 * 1024 * 1024)
    }

    private var languageCodeBinding: Binding<String> {
        stateBinding(
            get: { $0.languageCode },
            set: { viewModel.setLanguageCode($0) },
            save: true
        )
    }

    private var swapLimitEnabledBinding: Binding<Bool> {
        stateBinding(
            get: { $0.swapLimitEnabled },
            set: { viewModel.setSwapLimitEnabled($0) },
            save: true
        )
    }

    private var swapLimitGBBinding: Binding<Double> {
        stateBinding(
            get: { $0.swapLimitGB },
            set: { viewModel.setSwapLimitGB($0) },
            save: true
        )
    }

    private var minimumBackgroundMinutesBinding: Binding<Double> {
        stateBinding(
            get: { $0.minimumBackgroundMinutes },
            set: { viewModel.setMinimumBackgroundMinutes($0) },
            save: true
        )
    }

    private var automaticUpdateReminderEnabledBinding: Binding<Bool> {
        stateBinding(
            get: { $0.automaticUpdateReminderEnabled },
            set: { viewModel.setAutomaticUpdateReminderEnabled($0) },
            save: true
        )
    }

    private var newAutoQuitBundleIDBinding: Binding<String> {
        stateBinding(
            get: { $0.newAutoQuitBundleID },
            set: { viewModel.setNewAutoQuitBundleID($0) }
        )
    }

    private var newIdleTimeBundleIDBinding: Binding<String> {
        stateBinding(
            get: { $0.newIdleTimeBundleID },
            set: { viewModel.setNewIdleTimeBundleID($0) }
        )
    }

    private var newMemoryLimitBundleIDBinding: Binding<String> {
        stateBinding(
            get: { $0.newMemoryLimitBundleID },
            set: { viewModel.setNewMemoryLimitBundleID($0) }
        )
    }

    private var newWhitelistBundleIDBinding: Binding<String> {
        stateBinding(
            get: { $0.newWhitelistBundleID },
            set: { viewModel.setNewWhitelistBundleID($0) }
        )
    }

    private var resetConfirmationBinding: Binding<Bool> {
        stateBinding(
            get: { $0.isResetConfirmationPresented },
            set: { viewModel.setResetConfirmationPresented($0) }
        )
    }

    private var blockedWhitelistedRuleBinding: Binding<Bool> {
        Binding(
            get: {
                viewModel.state.blockedWhitelistedRuleBundleID != nil
            },
            set: { isPresented in
                if !isPresented {
                    viewModel.clearBlockedWhitelistedRuleAlert()
                }
            }
        )
    }

    private func stateBinding<Value>(
        get: @escaping (SettingsState) -> Value,
        set: @escaping (Value) -> Void,
        save: Bool = false
    ) -> Binding<Value> {
        Binding(
            get: {
                get(viewModel.state)
            },
            set: { newValue in
                set(newValue)
                if save {
                    viewModel.save()
                }
            }
        )
    }

    private func appIdleTimeBinding(for bundleID: String) -> Binding<Double> {
        Binding(
            get: {
                viewModel.idleTimeMinutes(for: bundleID)
            },
            set: { newValue in
                viewModel.setIdleTimeMinutes(newValue, for: bundleID)
            }
        )
    }

    private func appMemoryLimitBinding(for bundleID: String) -> Binding<Double> {
        Binding(
            get: {
                viewModel.memoryLimitGB(for: bundleID)
            },
            set: { newValue in
                viewModel.setMemoryLimitGB(newValue, for: bundleID)
            }
        )
    }
}
