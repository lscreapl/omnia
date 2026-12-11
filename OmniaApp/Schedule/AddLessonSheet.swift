import SwiftUI
import OmniaDomain

/// Add a recurring pair (by weekday + pair number) or a one-off on a date.
struct AddLessonSheet: View {
    let initialDay: LocalDay

    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss

    enum Repeat: String, CaseIterable, Identifiable {
        case weekly, weekA, weekB, weeks, once
        var id: String { rawValue }
        var title: String {
            switch self {
            case .weekly: "Каждую неделю"
            case .weekA: "Неделя А"
            case .weekB: "Неделя Б"
            case .weeks: "По номерам недель"
            case .once: "Один раз"
            }
        }
    }

    @State private var subjectID: UUID?
    @State private var newSubjectName = ""
    @State private var weekday: Weekday = .monday
    @State private var date = Date()
    @State private var slotID: UUID?
    @State private var part: LessonPart = .full
    @State private var repeatMode: Repeat = .weekly
    @State private var weeksText = ""
    @State private var kind: LessonKind = .seminar
    @State private var room = ""

    private var tt: Timetable? { schedule.active }

    var body: some View {
        NavigationStack {
            Form {
                Section("Предмет") {
                    Picker("Предмет", selection: $subjectID) {
                        Text("Новый…").tag(UUID?.none)
                        ForEach(tt?.subjects ?? []) { s in
                            Text(s.name).tag(Optional(s.id))
                        }
                    }
                    if subjectID == nil {
                        TextField("Название предмета", text: $newSubjectName)
                    }
                    Picker("Тип", selection: $kind) {
                        ForEach(LessonKind.allCases, id: \.self) { Text($0.titleRu).tag($0) }
                    }
                    TextField("Аудитория", text: $room)
                }

                Section("Когда") {
                    Picker("Повтор", selection: $repeatMode) {
                        ForEach(availableRepeats) { Text($0.title).tag($0) }
                    }
                    if repeatMode == .once {
                        DatePicker("Дата", selection: $date, displayedComponents: .date)
                    } else {
                        Picker("День недели", selection: $weekday) {
                            ForEach(Weekday.allCases, id: \.self) { Text($0.fullRu).tag($0) }
                        }
                    }
                    if repeatMode == .weeks {
                        TextField("Недели, например 3, 6, 9-12", text: $weeksText)
                            .keyboardType(.numbersAndPunctuation)
                    }
                    Picker("Пара", selection: $slotID) {
                        ForEach(tt?.grid.slots ?? []) { slot in
                            Text("\(slot.number) пара · \(slot.range.description)").tag(Optional(slot.id))
                        }
                    }
                    Picker("Часть пары", selection: $part) {
                        ForEach(LessonPart.allCases, id: \.self) { Text($0.titleRu).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Новая пара")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") { add(); dismiss() }.disabled(!isValid)
                }
            }
            .onAppear {
                weekday = initialDay.weekday
                date = initialDay.date() ?? Date()
                slotID = tt?.grid.slots.first?.id
                subjectID = tt?.subjects.first?.id
            }
        }
    }

    private var availableRepeats: [Repeat] {
        (tt?.cycleLength ?? 1) > 1 ? Repeat.allCases : Repeat.allCases.filter { $0 != .weekA && $0 != .weekB }
    }

    private var isValid: Bool {
        guard slotID != nil else { return false }
        if subjectID == nil && newSubjectName.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        if repeatMode == .weeks, TimetableImporter.parseWeeks(weeksText) == nil { return false }
        return true
    }

    private func add() {
        guard let tt, let slotID else { return }
        var newSubject: Subject?
        let subject: Subject
        if let id = subjectID, let s = tt.subject(id: id) {
            subject = s
        } else {
            let s = Subject(name: newSubjectName.trimmingCharacters(in: .whitespaces),
                            colorHex: Subject.palette[tt.subjects.count % Subject.palette.count])
            newSubject = s
            subject = s
        }
        let roomValue = room.isEmpty ? nil : room
        if repeatMode == .once {
            schedule.addOneOff(subject: subject, isNew: newSubject != nil, day: LocalDay(date: date), slotID: slotID, part: part, room: roomValue)
            return
        }
        let pattern: WeekPattern = switch repeatMode {
        case .weekA: .cycle(0)
        case .weekB: .cycle(1)
        case .weeks: TimetableImporter.parseWeeks(weeksText) ?? .every
        default: .every
        }
        let rule = LessonRule(subjectID: subject.id, weekday: weekday, slotID: slotID, part: part,
                              pattern: pattern, kind: kind, room: roomValue)
        schedule.addRule(rule, newSubject: newSubject)
    }
}
