import AppKit
import MacAotoKillCore
import SwiftUI

// MARK: - 颜色

/// 界面配色，明暗各一套。设计语言参照 XStats：表面靠明度分层（窗口 → 卡片 → 浮起的控件），卡片不描边。
enum Palette {
    static let window = Color(nsColor: .appWindow)
    static let card = Color(light: 0xF3F4F6, dark: 0x17181B)
    static let control = Color(light: 0xFFFFFF, dark: 0x26282D)
    static let hover = Color(nsColor: .overlay(light: 0.05, dark: 0.07))
    static let hairline = Color(nsColor: .overlay(light: 0.07, dark: 0.09))
    /// 进度条底轨、分段控件底和中性标签底。
    static let track = Color(nsColor: .overlay(light: 0.06, dark: 0.10))

    static let textPrimary = Color(light: 0x111827, dark: 0xF3F4F6)
    static let textSecondary = Color(light: 0x4B5563, dark: 0xB6BDC7)
    static let textTertiary = Color(light: 0x626B78, dark: 0x9CA3AF)

    // 强调色：选中项、主按钮、占用条。换主题色只改这一组。
    static let accent = Color(light: 0x2563EB, dark: 0x3B82F6)
    static let accentText = Color(light: 0x1D4ED8, dark: 0x60A5FA)
    static let accentFill = Color(light: 0x2563EB, dark: 0x2563EB)
    static let accentFillHover = Color(light: 0x1D4ED8, dark: 0x1D4ED8)

    /// 品牌叶子。
    static let brand = Color(nsColor: .systemGreen)

    // 内存构成：分类色，明暗两套都用 validate_palette 校验过。相邻两段在色弱下也要分得开，
    // 所以蓝和紫不能挨着，段的顺序见 MemoryComposition。
    static let appMemory = Color(light: 0x2563EB, dark: 0x3B82F6)
    static let wired = Color(light: 0x0D9488, dark: 0x12A594)
    static let systemMemory = Color(light: 0x7C3AED, dark: 0x8B5CF6)
    static let compressed = Color(light: 0xD97706, dark: 0xD97706)
    static let cachedFiles = Color(light: 0x60A5FA, dark: 0x5B9DF0)
}

/// 有语义的颜色：`mark` 用于图标、色块和图表；`text` 用于同色浅底标签里的文字，对比度不低于 4.5:1。
/// 展示时总是配图标或文字，不单靠颜色表意。
struct Tone {
    let mark: Color
    let text: Color
    let fill: Color

    private init(mark: Color, text: Color, fill: Color? = nil) {
        self.mark = mark
        self.text = text
        self.fill = fill ?? mark.opacity(0.14)
    }

    static let accent = Tone(mark: Palette.accent, text: Palette.accentText)
    static let good = Tone(mark: Color(light: 0x16A34A, dark: 0x22C55E), text: Color(light: 0x147038, dark: 0x22C55E))
    static let warning = Tone(mark: Color(light: 0xD97706, dark: 0xF59E0B), text: Color(light: 0x9F4708, dark: 0xF59E0B))
    static let critical = Tone(mark: Color(light: 0xDC2626, dark: 0xF87171), text: Color(light: 0xB91C1C, dark: 0xF87171))
    static let autoQuit = Tone(mark: Color(light: 0x7C3AED, dark: 0xA78BFA), text: Color(light: 0x6D28D9, dark: 0xA78BFA))
    static let neutral = Tone(mark: Palette.textTertiary, text: Palette.textSecondary, fill: Palette.track)
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(light: NSColor(hex: light), dark: NSColor(hex: dark)))
    }
}

extension NSColor {
    static let appWindow = NSColor(light: NSColor(hex: 0xFFFFFF), dark: NSColor(hex: 0x0B0B0D))

    /// 叠在任意表面上的半透明层：浅色用黑，深色用白。
    fileprivate static func overlay(light: CGFloat, dark: CGFloat) -> NSColor {
        NSColor(light: .black.withAlphaComponent(light), dark: .white.withAlphaComponent(dark))
    }

    fileprivate convenience init(light: NSColor, dark: NSColor) {
        self.init(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    fileprivate convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - 字号与圆角

/// 界面只用这四档字号。
enum TextSize: CGFloat {
    case caption = 12
    case body = 14
    case title = 16
    case number = 24
}

extension Font {
    static func ui(_ size: TextSize, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size.rawValue, weight: weight)
    }
}

enum Radius {
    static let tag: CGFloat = 4
    static let control: CGFloat = 8
    static let card: CGFloat = 12
    static let panel: CGFloat = 16
}

// MARK: - 状态标签

extension AppCleanupStatus {
    var tone: Tone {
        switch self {
        case .cleanable: return .warning
        case .protected: return .good
        case .foreground: return .accent
        case .waiting: return .neutral
        }
    }

    var systemImage: String {
        switch self {
        case .cleanable: return "sparkles"
        case .protected: return "checkmark.shield.fill"
        case .foreground: return "macwindow"
        case .waiting: return "hourglass"
        }
    }

    func title(_ localizer: Localizer) -> String {
        switch self {
        case .cleanable: return localizer.t("menu.cleanable")
        case .protected: return localizer.t("menu.protected")
        case .foreground: return localizer.t("status.foreground")
        case .waiting: return localizer.t("status.monitoring")
        }
    }
}

struct StatusBadge: View {
    let title: String
    var systemImage: String?
    let tone: Tone

    init(title: String, systemImage: String? = nil, tone: Tone) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
    }

    init(_ status: AppCleanupStatus, localizer: Localizer) {
        self.init(title: status.title(localizer), systemImage: status.systemImage, tone: status.tone)
    }

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .bold))
            }
            Text(title)
                .font(.ui(.caption, .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tone.text)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .background(tone.fill, in: RoundedRectangle(cornerRadius: Radius.tag, style: .continuous))
        .fixedSize()
    }
}

/// 内存整体状态：正常 / RAM、Swap 超限 / 内存压力 critical。
struct MemoryStatusPill: View {
    let isExceeded: Bool
    let isMemoryPressureCritical: Bool
    let localizer: Localizer

    /// RAM / Swap 超限优先；只有压力 critical 时不说"已超过"，因为没有哪项阈值被超过。
    static func titleKey(isExceeded: Bool, isMemoryPressureCritical: Bool) -> String {
        if isExceeded { return "status.exceeded" }
        if isMemoryPressureCritical { return "status.memoryPressureCritical" }
        return "status.withinLimits"
    }

    var body: some View {
        let isGateOpen = isExceeded || isMemoryPressureCritical
        StatusBadge(
            title: localizer.t(Self.titleKey(isExceeded: isExceeded, isMemoryPressureCritical: isMemoryPressureCritical)),
            systemImage: isGateOpen ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
            tone: isGateOpen ? .critical : .good
        )
    }
}

// MARK: - 容器

extension View {
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
    }
}

/// 卡片上方的分组小标题。
struct SectionLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.ui(.caption, .medium))
            .foregroundStyle(Palette.textTertiary)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 卡片标题行：标题加一行说明，右侧放图例或操作。说明和图例的长短随语言变化，一行放不下时图例换到下一行。
struct CardHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                titles
                Spacer(minLength: 0)
                trailing()
            }
            VStack(alignment: .leading, spacing: 8) {
                titles
                trailing()
            }
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.ui(.body, .semibold))
                .foregroundStyle(Palette.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(.ui(.caption))
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension CardHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// 页面顶部的说明条，用于解释规则。
struct InfoBanner: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.ui(.caption, .semibold))
                .foregroundStyle(Palette.accent)
            Text(text)
                .font(.ui(.caption))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Palette.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

/// 空状态：线性图标加一句话。
struct EmptyPlaceholder: View {
    let systemImage: String
    let title: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Palette.textTertiary)
            Text(title)
                .font(.ui(.body))
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
    }
}

/// 图标放在同色浅底的圆角方块里，用于引导页和系统进程行。
struct TintedIcon: View {
    let systemImage: String
    let tone: Tone
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(tone.mark)
            .frame(width: size, height: size)
            .background(tone.fill, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

// MARK: - 数据标记

/// 占用条：填充色表达状态，底轨是中性浅色。
struct MeterBar: View {
    let progress: Double
    let color: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                Capsule()
                    .fill(color)
                    .frame(width: geometry.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// 色块加文字的图例项。
struct LegendItem: View {
    let title: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .font(.ui(.caption))
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
        }
    }
}

// MARK: - App 图标

@MainActor
enum AppIconCache {
    private static var icons: [String: NSImage] = [:]

    static func icon(bundleID: String, pid: pid_t? = nil) -> NSImage {
        if let icon = icons[bundleID] {
            return icon
        }
        let icon = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.icon }
            ?? NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.icon
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map {
                NSWorkspace.shared.icon(forFile: $0.path)
            }
            ?? NSWorkspace.shared.icon(for: .applicationBundle)
        icons[bundleID] = icon
        return icon
    }
}

struct AppIconView: View {
    let bundleID: String
    var pid: pid_t?
    var size: CGFloat = 28

    var body: some View {
        Image(nsImage: AppIconCache.icon(bundleID: bundleID, pid: pid))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

// MARK: - 品牌叶子

/// 叶子图形，22×22 坐标系（y 轴向上）。菜单栏图标和界面里的品牌标记共用这一份路径，偶奇填充挖出叶脉。
enum LeafGlyph {
    static let canvasSize: CGFloat = 22

    static let path: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 5.1, y: 3.4))
        path.addCurve(to: CGPoint(x: 5.7, y: 7.1), control1: CGPoint(x: 4.3, y: 4.4), control2: CGPoint(x: 4.8, y: 5.7))
        path.addCurve(to: CGPoint(x: 10.4, y: 14.6), control1: CGPoint(x: 6.7, y: 10.0), control2: CGPoint(x: 8.1, y: 12.7))
        path.addCurve(to: CGPoint(x: 18.1, y: 18.7), control1: CGPoint(x: 13.0, y: 16.7), control2: CGPoint(x: 15.6, y: 17.2))
        path.addCurve(to: CGPoint(x: 19.4, y: 18.1), control1: CGPoint(x: 18.9, y: 19.2), control2: CGPoint(x: 19.5, y: 18.9))
        path.addCurve(to: CGPoint(x: 18.7, y: 10.0), control1: CGPoint(x: 19.7, y: 15.4), control2: CGPoint(x: 19.5, y: 12.6))
        path.addCurve(to: CGPoint(x: 12.5, y: 3.7), control1: CGPoint(x: 17.6, y: 6.6), control2: CGPoint(x: 15.4, y: 4.5))
        path.addCurve(to: CGPoint(x: 7.8, y: 3.3), control1: CGPoint(x: 10.7, y: 3.2), control2: CGPoint(x: 9.2, y: 3.4))
        path.addCurve(to: CGPoint(x: 6.3, y: 1.8), control1: CGPoint(x: 7.0, y: 3.0), control2: CGPoint(x: 6.8, y: 2.3))
        path.addCurve(to: CGPoint(x: 4.2, y: 2.0), control1: CGPoint(x: 5.6, y: 1.2), control2: CGPoint(x: 4.5, y: 1.3))
        path.addCurve(to: CGPoint(x: 5.1, y: 3.4), control1: CGPoint(x: 3.9, y: 2.6), control2: CGPoint(x: 4.4, y: 3.1))
        path.closeSubpath()

        path.move(to: CGPoint(x: 6.9, y: 4.0))
        path.addCurve(to: CGPoint(x: 15.9, y: 14.5), control1: CGPoint(x: 8.0, y: 7.9), control2: CGPoint(x: 11.5, y: 12.5))
        path.addCurve(to: CGPoint(x: 15.1, y: 14.9), control1: CGPoint(x: 16.3, y: 14.8), control2: CGPoint(x: 16.0, y: 15.1))
        path.addCurve(to: CGPoint(x: 7.6, y: 5.9), control1: CGPoint(x: 11.8, y: 13.1), control2: CGPoint(x: 8.9, y: 9.2))
        path.addCurve(to: CGPoint(x: 6.9, y: 4.0), control1: CGPoint(x: 7.2, y: 5.1), control2: CGPoint(x: 6.9, y: 4.4))
        path.closeSubpath()
        return path
    }()

    static func statusImage(isExceeded: Bool) -> NSImage {
        let size = NSSize(width: canvasSize, height: canvasSize)
        return NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(path)
            context.setFillColor((isExceeded ? NSColor.systemRed : NSColor.systemGreen).cgColor)
            context.fillPath(using: .evenOdd)
            return true
        }
    }
}

struct LeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / LeafGlyph.canvasSize
        let transform = CGAffineTransform(
            translationX: rect.midX - LeafGlyph.canvasSize * scale / 2,
            y: rect.midY + LeafGlyph.canvasSize * scale / 2
        )
        .scaledBy(x: scale, y: -scale)
        return Path(LeafGlyph.path).applying(transform)
    }
}

struct LeafMark: View {
    var color: Color = Palette.brand
    var size: CGFloat = 18

    var body: some View {
        LeafShape()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
    }
}
