import SwiftUI

// MARK: - 浮起的面

extension View {
    /// 浮在窗口上的面：侧栏、次要按钮。macOS 26 起用系统玻璃，「降低透明度」由系统自己处理；更早的系统用实底加细边。
    @ViewBuilder
    func floatingSurface<S: InsettableShape>(in shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            solidSurface(in: shape)
        }
        #else
        solidSurface(in: shape)
        #endif
    }

    private func solidSurface<S: InsettableShape>(in shape: S) -> some View {
        background(Palette.control, in: shape)
            .overlay { shape.strokeBorder(Palette.hairline, lineWidth: 1) }
    }
}

// MARK: - 按钮

/// 32 高的胶囊按钮。主按钮用强调色实底，其余用浮起的面。
struct CapsuleButtonStyle: ButtonStyle {
    enum Role {
        case primary
        case secondary
        case destructive
    }

    var role: Role = .secondary
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        CapsuleButton(configuration: configuration, role: role, fillsWidth: fillsWidth)
    }
}

private struct CapsuleButton: View {
    let configuration: ButtonStyleConfiguration
    let role: CapsuleButtonStyle.Role
    let fillsWidth: Bool

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        surface
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.15), value: isHovered)
    }

    private var label: some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.ui(.body, .semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: 32)
    }

    @ViewBuilder
    private var surface: some View {
        switch role {
        case .primary:
            label
                .foregroundStyle(.white)
                .background(isHovered && isEnabled ? Palette.accentFillHover : Palette.accentFill, in: Capsule())
        case .secondary, .destructive:
            label
                .foregroundStyle(role == .destructive ? Tone.critical.text : Palette.textPrimary)
                .background(isHovered && isEnabled ? Palette.hover : .clear, in: Capsule())
                .floatingSurface(in: Capsule())
        }
    }
}

/// 只有图标的圆形按钮，悬停时出底色。
struct IconButton: View {
    let systemImage: String
    let help: String
    var size: CGFloat = 32
    var tint: Color = Palette.textSecondary
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.ui(.body, .medium))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(isHovered && isEnabled ? Palette.hover : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .help(help)
        .accessibilityLabel(help)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

/// 纯文字按钮，悬停时加深。
struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TextButton(configuration: configuration)
    }

    private struct TextButton: View {
        let configuration: ButtonStyleConfiguration

        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.ui(.caption, .medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isHovered ? Palette.textPrimary : Palette.textTertiary)
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}

// MARK: - 选择与输入

/// 分段控件，选中项用强调色实底。系统的分段控件跟随用户在系统设置里选的强调色，和这里的配色对不上。
struct SegmentedControl<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                let isSelected = value == selection
                Button {
                    selection = value
                } label: {
                    Text(title(value))
                        .font(.ui(.caption, .medium))
                        .foregroundStyle(isSelected ? Color.white : Palette.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(
                            isSelected ? Palette.accentFill : .clear,
                            in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(Palette.track, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .animation(.easeOut(duration: 0.15), value: selection)
        .fixedSize()
    }
}

extension View {
    /// 输入框外观：32 高、浮起底，聚焦时边框变强调色。
    func inputField() -> some View {
        modifier(InputFieldModifier())
    }
}

private struct InputFieldModifier: ViewModifier {
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.ui(.body))
            .tint(Palette.accent)
            .focused($isFocused)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Palette.control, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(isFocused ? Palette.accent : Palette.hairline, lineWidth: isFocused ? 1.5 : 1)
            }
            .contentShape(Rectangle())
            .onTapGesture { isFocused = true }
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.textTertiary)
            TextField(prompt, text: $text)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .inputField()
    }
}
