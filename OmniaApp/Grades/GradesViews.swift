import SwiftUI
import Charts
import OmniaDomain

/// Colour for a mark: calm, only the low ones stand out.
private func gradeColor(_ v: Int) -> Color {
    switch v {
    case 5: .green
    case 4: .teal
    case 3: .orange
    default: .red
    }
}

struct GradeBadge: View {
    let grade: Grade
    var body: some View {
        Text("\(grade.value)")
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .frame(minWidth: 28, minHeight: 28)
            .background(gradeColor(grade.value).opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if grade.weight > 1 {
                    Text("×\(grade.weight)").font(.system(size: 8, weight: .bold)).offset(x: 4, y: -4)
                }
            }
    }
}

/// Running average over time, with the 2…5 scale fixed so small moves don't look dramatic.
struct GradeTrendChart: View {
    let grades: [Grade]

    var body: some View {
        let points = GradeTrend.running(grades)
        if points.count >= 2 {
            Chart(points, id: \.day) { p in
                LineMark(x: .value("День", p.day.date() ?? .now), y: .value("Средний", p.average))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("День", p.day.date() ?? .now), y: .value("Средний", p.average))
                    .symbolSize(18)
            }
            .chartYScale(domain: 2...5)
            .chartYAxis { AxisMarks(values: [2, 3, 4, 5]) }
            .frame(height: 120)
        }
    }
}

/// "↑ +0,3 за 2 недели"
func gradeChangeText(_ grades: [Grade]) -> String? {
    guard let ch = GradeTrend.change(grades, today: .today()), abs(ch) >= 0.05 else { return nil }
    let v = String(format: "%.1f", abs(ch)).replacingOccurrences(of: ".", with: ",")
    return (ch > 0 ? "↑ +" : "↓ −") + v + " за 2 недели"
}

/// "Оценки" inside a subject: average, next-mark hint, history.
struct SubjectGradesSection: View {
    let subjectID: UUID
    private let store = GradeStore.shared
    @State private var showAdd = false

    var body: some View {
        let list = store.grades(subjectID: subjectID)
        let summary = GradeSummary(list)
        Section("Оценки") {
            if let avg = summary.averageText, let r = summary.rounded {
                LabeledContent("Средний балл") {
                    Text("\(avg) → «\(r)»").foregroundStyle(r <= 3 ? Color.orange : Color.secondary)
                }
                if let hint = summary.hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
                if let change = gradeChangeText(list) { Text(change).font(.caption).foregroundStyle(.secondary) }
                GradeTrendChart(grades: list)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(list) { g in
                            GradeBadge(grade: g)
                                .contextMenu {
                                    Text("\(g.day.day).\(String(format: "%02d", g.day.month))\(g.note.map { " · \($0)" } ?? "")")
                                    Button("Удалить", systemImage: "trash", role: .destructive) { store.remove(id: g.id) }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            Button("Добавить оценку", systemImage: "plus") { showAdd = true }
        }
        .sheet(isPresented: $showAdd) { AddGradeSheet(subjectID: subjectID) }
    }
}

struct AddGradeSheet: View {
    let subjectID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var value = 5
    @State private var isTest = false
    @State private var date = Date()
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Оценка", selection: $value) {
                    ForEach([5, 4, 3, 2], id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Контрольная (вес ×2)", isOn: $isTest)
                DatePicker("Дата", selection: $date, displayedComponents: .date)
                TextField("За что (необязательно)", text: $note)
            }
            .navigationTitle("Оценка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        let n = note.trimmingCharacters(in: .whitespaces)
                        GradeStore.shared.add(Grade(subjectID: subjectID, value: value, weight: isTest ? 2 : 1,
                                                    day: LocalDay(date: date), note: n.isEmpty ? nil : n))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Quick 2…5 row inside a lesson: one tap records the mark for that lesson.
struct LessonGradeRow: View {
    let lesson: ResolvedLesson
    private let store = GradeStore.shared

    var body: some View {
        let current = store.grade(lessonID: lesson.id)?.value
        HStack {
            ForEach([2, 3, 4, 5], id: \.self) { v in
                Button {
                    store.toggle(value: v, lesson: lesson)
                } label: {
                    Text("\(v)")
                        .font(.headline.monospacedDigit())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(current == v ? gradeColor(v).opacity(0.25) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// All subjects with marks: averages at a glance.
struct GradesOverviewView: View {
    @Environment(ScheduleModel.self) private var schedule
    private let store = GradeStore.shared

    var body: some View {
        let subjects = (schedule.active?.subjects ?? [])
            .map { ($0, store.summary(subjectID: $0.id)) }
            .sorted { ($0.1.count > 0 ? 0 : 1, $0.0.name) < ($1.1.count > 0 ? 0 : 1, $1.0.name) }
        let all = GradeSummary(store.grades)
        List {
            if let avg = all.averageText {
                Section {
                    LabeledContent("Общий средний", value: avg)
                    LabeledContent("Оценок", value: "\(all.count)")
                    if let change = gradeChangeText(store.grades) {
                        Text(change).font(.caption).foregroundStyle(.secondary)
                    }
                    GradeTrendChart(grades: store.grades)
                }
            }
            Section {
                ForEach(subjects, id: \.0.id) { pair in
                    let subject = pair.0, s = pair.1
                    NavigationLink {
                        SubjectDetailView(subjectID: subject.id)
                    } label: {
                        HStack {
                            Circle().fill(Color(hex: subject.colorHex)).frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(subject.name).lineLimit(1)
                                if let hint = s.hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if let avg = s.averageText, let r = s.rounded {
                                Text(avg).monospacedDigit().foregroundStyle(gradeColor(r))
                            } else {
                                Text("—").foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            } footer: {
                Text("Оценку можно поставить прямо в карточке пары или на странице предмета.")
            }
        }
        .overlay {
            if subjects.isEmpty {
                ContentUnavailableView("Нет предметов", systemImage: "graduationcap",
                                       description: Text("Добавь расписание, чтобы вести оценки."))
            }
        }
        .navigationTitle("Оценки")
    }
}
