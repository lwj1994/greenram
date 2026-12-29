import MacAotoKillCore
import SwiftUI

/// 列表里的占用行：图标、标题和标签、一行说明，右侧是内存，底部的占用条以列表里的最大值为满格。
struct UsageRow<Icon: View, Badges: View, Trailing: View>: View {
    let title: String
    let detail: String
    let memoryBytes: UInt64
    let maxMemoryBytes: UInt64
    var tone: Tone = .accent
    @ViewBuilder var icon: () -> Icon
    @ViewBuilder var badges: () -> Badges
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            icon()

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(title)
                                .font(.ui(.body, .semibold))
                                .foregroundStyle(Palette.textPrimary)
                            badges()
                        }
                        .frame(height: 20)
                        Text(detail)
                            .font(.ui(.caption))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    .lineLimit(1)
                    .truncationMode(.middle)

                    Spacer(minLength: 0)

                    HStack(spacing: 8) {
                        Text(ByteFormatter.memory(memoryBytes))
                            .font(.ui(.body, .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .monospacedDigit()
                        trailing()
                    }
                    .frame(height: 20)
                }

                MeterBar(
                    progress: maxMemoryBytes > 0 ? Double(memoryBytes) / Double(maxMemoryBytes) : 0,
                    color: tone.mark
                )
            }
        }
        .padding(8)
    }
}
