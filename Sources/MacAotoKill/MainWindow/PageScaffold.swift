import SwiftUI

/// 每一页的骨架：顶部标题条加可滚动内容。标题条占用窗口标题栏的位置，和红绿灯同高。
struct PageScaffold<Accessory: View, Content: View>: View {
    let title: String
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.ui(.title, .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 12)
                accessory()
            }
            .padding(.horizontal, 16)
            .frame(height: MainWindowLayout.headerHeight)
            // 系统会把滚动区延伸到标题栏下面，标题条要压在它上面并挡住滚上来的内容。
            .background(Palette.window)
            .zIndex(1)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }
}

extension PageScaffold where Accessory == EmptyView {
    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}

enum MainWindowLayout {
    /// 与带工具栏的 unified 标题栏同高。
    static let headerHeight: CGFloat = 52
    static let sidebarWidth: ClosedRange<CGFloat> = 208...300
}
