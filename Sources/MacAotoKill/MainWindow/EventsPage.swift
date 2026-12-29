import AppleViewModel
import MacAotoKillCore
import SwiftUI

@MainActor
struct EventsPage: View {
    @WatchViewModel private var viewModel: DashboardViewModel

    init(viewModelSpec: ViewModelSpec<DashboardViewModel>) {
        self._viewModel = WatchViewModel(viewModelSpec)
    }

    private var localizer: Localizer {
        viewModel.state.localizer
    }

    private var days: [(day: Date, entries: [EventLogEntry])] {
        let calendar = Calendar.current
        var result: [(day: Date, entries: [EventLogEntry])] = []
        for entry in viewModel.state.events {
            let day = calendar.startOfDay(for: entry.date)
            if let last = result.indices.last, result[last].day == day {
                result[last].entries.append(entry)
            } else {
                result.append((day, [entry]))
            }
        }
        return result
    }

    var body: some View {
        PageScaffold(title: localizer.t("menu.recentEvents")) {
            Button {
                viewModel.exportLogs()
            } label: {
                Label(localizer.t("settings.exportLogs"), systemImage: "square.and.arrow.up")
            }
            .buttonStyle(CapsuleButtonStyle())
        } content: {
            InfoBanner(text: localizer.t("settings.logRetentionHint"))

            if viewModel.state.events.isEmpty {
                EmptyPlaceholder(systemImage: "clock.arrow.circlepath", title: localizer.t("menu.noEvents"))
            } else {
                ForEach(days, id: \.day) { group in
                    SectionLabel(title: dayTitle(group.day))
                        .padding(.top, 4)

                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(group.entries.enumerated()), id: \.offset) { index, entry in
                            if index > 0 {
                                Hairline()
                            }
                            EventRow(entry: entry)
                        }
                    }
                    .card(padding: 0)
                }
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localizer.language.localeIdentifier)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: day)
    }
}

private struct EventRow: View {
    let entry: EventLogEntry

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(Self.timeFormatter.string(from: entry.date))
                .font(.ui(.caption))
                .monospacedDigit()
                .foregroundStyle(Palette.textTertiary)
            Text(entry.message)
                .font(.ui(.body))
                .foregroundStyle(Palette.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
