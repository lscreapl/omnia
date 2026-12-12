import SwiftUI
import AppKit
import OmniaDomain

/// Marks and focus time per subject, as sent from the phone.
struct GradesMacView: View {
    let archive: OmniaArchive

    var body: some View {
        let subjects = archive.activeTimetable?.subjects ?? []
        let weekAgo = archive.exportedAt.addingTimeInterval(-7 * 86_400)
        let focus = FocusStats.minutesBySubject(archive.focus, since: weekAgo)
        let all = GradeSummary(archive.grades)
        Form {
            if let avg = all.averageText {
                Section {
                    LabeledContent("Общий средний", value: avg)
                    LabeledContent("Оценок", value: "\(all.count)")
                    let total = FocusStats.total(archive.focus, since: weekAgo)
                    if total > 0 { LabeledContent("Фокус за неделю", value: FocusStats.format(minutes: total)) }
                }
            }
            if let report = archive.semesterReport(today: LocalDay(date: archive.exportedAt)) {
                Section {
                    Text(report.summaryLine)
                    ForEach(report.highlights, id: \.self) { Text($0).foregroundStyle(.secondary) }
                } header: {
                    HStack {
                        Text("Итоги семестра")
                        Spacer()
                        Button("Скопировать") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(report.text, forType: .string)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            Section("Предметы") {
                ForEach(subjects) { subject in
                    let list = archive.grades.filter { $0.subjectID == subject.id }.sorted { $0.dayNumber > $1.dayNumber }
                    let s = GradeSummary(list)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle().fill(Color(hex: subject.colorHex)).frame(width: 8, height: 8)
                            Text(subject.name).font(.headline)
                            Spacer()
                            if let avg = s.averageText, let r = s.rounded {
                                Text("\(avg) → «\(r)»").monospacedDigit()
                                    .foregroundStyle(r <= 3 ? Color.orange : Color.secondary)
                            } else {
                                Text("—").foregroundStyle(.tertiary)
                            }
                        }
                        if !list.isEmpty {
                            Text(list.prefix(20).map { String($0.value) + ($0.weight > 1 ? "×\($0.weight)" : "") }.joined(separator: "  "))
                                .font(.callout.monospacedDigit())
                        }
                        let links = archive.links[subject.id] ?? []
                        if !links.isEmpty {
                            HStack {
                                ForEach(links) { link in
                                    Link(destination: link.url) { Label(link.title, systemImage: link.symbol) }.font(.caption)
                                }
                            }
                        }
                        let cards = archive.cards[subject.id] ?? []
                        let extra = [s.hint, focus[subject.id].map { "фокус " + FocusStats.format(minutes: $0) },
                                     cards.isEmpty ? nil : Flashcards.caption(cards, today: LocalDay(date: archive.exportedAt))].compactMap { $0 }
                        if !extra.isEmpty {
                            Text(extra.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Оценки")
    }
}
