import SwiftUI
import OmniaDomain

/// Subjects (name, short name, color, teacher, room) and the list of recurring pairs.
struct SubjectsAndRulesView: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let tt = schedule.active {
                    Section("Предметы") {
                        ForEach(tt.subjects) { subject in
                            NavigationLink {
                                SubjectEditor(subject: subject)
                            } label: {
                                HStack {
                                    Circle().fill(Color(hex: subject.colorHex)).frame(width: 10, height: 10)
                                    Text(subject.name)
                                    Spacer()
                                    Text("\(tt.rules.filter { $0.subjectID == subject.id }.count)")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { idx in
                            let ids = Set(idx.map { tt.subjects[$0].id })
                            schedule.updateActive { t in
                                t.subjects.removeAll { ids.contains($0.id) }
                                t.rules.removeAll { ids.contains($0.subjectID) }
                            }
                        }
                    }
                    ForEach(Weekday.allCases, id: \.self) { wd in
                        let rules = tt.rules.filter { $0.weekday == wd }
                            .sorted { (tt.grid.slot(id: $0.slotID)?.start ?? TimeOfDay(minutes: 0)) < (tt.grid.slot(id: $1.slotID)?.start ?? TimeOfDay(minutes: 0)) }
                        if !rules.isEmpty {
                            Section(wd.fullRu) {
                                ForEach(rules) { rule in
                                    RuleRow(rule: rule, timetable: tt)
                                }
                                .onDelete { idx in
                                    let ids = idx.map { rules[$0].id }
                                    ids.forEach(schedule.deleteRule)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Предметы и пары")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}

private struct RuleRow: View {
    let rule: LessonRule
    let timetable: Timetable

    var body: some View {
        let subject = timetable.subject(id: rule.subjectID)
        let slot = timetable.grid.slot(id: rule.slotID)
        HStack(alignment: .top) {
            Text("\(slot?.number ?? 0)")
                .font(.headline.monospacedDigit())
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(subject?.name ?? "—")
                Text([rule.pattern == .every ? nil : rule.pattern.titleRu,
                      rule.part == .full ? nil : rule.part.titleRu,
                      rule.kind?.titleRu,
                      rule.room].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct SubjectEditor: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State var subject: Subject

    var body: some View {
        Form {
            TextField("Название", text: $subject.name)
            TextField("Короткое название", text: Binding(get: { subject.shortName ?? "" }, set: { subject.shortName = $0.isEmpty ? nil : $0 }))
            TextField("Преподаватель", text: Binding(get: { subject.teacher ?? "" }, set: { subject.teacher = $0.isEmpty ? nil : $0 }))
            TextField("Аудитория по умолчанию", text: Binding(get: { subject.defaultRoom ?? "" }, set: { subject.defaultRoom = $0.isEmpty ? nil : $0 }))
            Section("Цвет") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                    ForEach(Subject.palette, id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 34, height: 34)
                            .overlay {
                                if hex == subject.colorHex {
                                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                                }
                            }
                            .onTapGesture { subject.colorHex = hex }
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .navigationTitle(subject.name)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    let s = subject
                    schedule.updateActive { t in
                        if let i = t.subjects.firstIndex(where: { $0.id == s.id }) { t.subjects[i] = s }
                    }
                    dismiss()
                }
                .disabled(subject.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}

/// Semester dates and days off (single days or ranges, e.g. holidays or a session week).
struct SemesterEditor: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date()
    @State private var holidays: Set<LocalDay> = []
    @State private var offFrom = Date()
    @State private var offTo = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("Семестр") {
                    DatePicker("Начало", selection: $start, displayedComponents: .date)
                    DatePicker("Конец", selection: $end, in: start..., displayedComponents: .date)
                    let weeks = LocalDay.weeks(from: LocalDay(date: start), to: LocalDay(date: end)) + 1
                    LabeledContent("Недель", value: "\(weeks)")
                }
                Section("Добавить выходные") {
                    DatePicker("С", selection: $offFrom, displayedComponents: .date)
                    DatePicker("По", selection: $offTo, in: offFrom..., displayedComponents: .date)
                    Button("Добавить") {
                        let a = LocalDay(date: offFrom), b = LocalDay(date: offTo)
                        var d = a
                        while d <= b { holidays.insert(d); d = d.adding(days: 1) }
                    }
                }
                Section("Выходные (\(holidays.count))") {
                    ForEach(holidays.sorted(), id: \.self) { d in
                        Text("\(d.weekday.shortRu), \(d.day).\(String(format: "%02d", d.month)).\(d.year)")
                    }
                    .onDelete { idx in
                        let sorted = holidays.sorted()
                        idx.forEach { holidays.remove(sorted[$0]) }
                    }
                }
            }
            .navigationTitle("Даты семестра")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        let semester = Semester(start: LocalDay(date: start), end: LocalDay(date: end), holidays: holidays)
                        schedule.updateActive { $0.mode = .semester(semester) }
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let s = schedule.active?.mode.semester {
                    start = s.start.date() ?? Date()
                    end = s.end.date() ?? Date()
                    holidays = s.holidays
                } else {
                    let today = LocalDay.today()
                    start = today.date() ?? Date()
                    end = today.adding(days: 18 * 7 - 1).date() ?? Date()
                }
            }
        }
    }
}
