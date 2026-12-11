import Foundation

/// Human- and AI-friendly exchange format for a timetable, version 1.
/// Lessons reference subjects by name and pairs by number, so a chatbot can
/// write it from a photo of a paper schedule. See `AIInstructions`.
public struct TimetableImportV1: Codable, Sendable, Hashable {
    public var format: String?
    public var version: Int?
    public var name: String
    public var mode: Mode?
    /// 1 or 2 (A/B weeks). Default 1, or 2 if any lesson uses "A"/"B".
    public var cycleWeeks: Int?
    public var bells: [Bell]?
    public var subjects: [SubjectEntry]?
    public var lessons: [Lesson]

    public struct Mode: Codable, Sendable, Hashable {
        /// "simple" or "semester"
        public var type: String
        /// simple: any day of week A. semester: first day.
        public var start: String?
        /// semester only
        public var end: String?
        public var holidays: [String]?

        public init(type: String, start: String? = nil, end: String? = nil, holidays: [String]? = nil) {
            self.type = type
            self.start = start
            self.end = end
            self.holidays = holidays
        }
    }

    public struct Bell: Codable, Sendable, Hashable {
        public var number: Int
        public var start: String
        public var end: String
        public var firstHalfEnd: String?
        public var secondHalfStart: String?

        public init(number: Int, start: String, end: String, firstHalfEnd: String? = nil, secondHalfStart: String? = nil) {
            self.number = number
            self.start = start
            self.end = end
            self.firstHalfEnd = firstHalfEnd
            self.secondHalfStart = secondHalfStart
        }
    }

    public struct SubjectEntry: Codable, Sendable, Hashable {
        public var name: String
        public var short: String?
        public var color: String?
        public var teacher: String?
        public var room: String?

        public init(name: String, short: String? = nil, color: String? = nil, teacher: String? = nil, room: String? = nil) {
            self.name = name
            self.short = short
            self.color = color
            self.teacher = teacher
            self.room = room
        }
    }

    public struct Lesson: Codable, Sendable, Hashable {
        public var subject: String
        /// "mon"…"sun", "пн"…"вс" or 1…7
        public var day: FlexibleString
        public var pair: Int
        /// "full" | "first" | "second"
        public var part: String?
        /// "all" | "A" | "B" | "1,3,6-11"
        public var weeks: FlexibleString?
        public var room: String?
        /// "lecture" | "seminar" | "lab" | "other"
        public var kind: String?
        public var note: String?

        public init(subject: String, day: String, pair: Int, part: String? = nil, weeks: String? = nil,
                    room: String? = nil, kind: String? = nil, note: String? = nil) {
            self.subject = subject
            self.day = FlexibleString(day)
            self.pair = pair
            self.part = part
            self.weeks = weeks.map { FlexibleString($0) }
            self.room = room
            self.kind = kind
            self.note = note
        }
    }

    public init(format: String? = "omnia.timetable", version: Int? = 1, name: String, mode: Mode?,
                cycleWeeks: Int?, bells: [Bell]?, subjects: [SubjectEntry]?, lessons: [Lesson]) {
        self.format = format
        self.version = version
        self.name = name
        self.mode = mode
        self.cycleWeeks = cycleWeeks
        self.bells = bells
        self.subjects = subjects
        self.lessons = lessons
    }
}

/// Decodes a JSON string or number into a string (AIs write `"day": 2` and `"day": "tue"`).
public struct FlexibleString: Codable, Sendable, Hashable, ExpressibleByStringLiteral {
    public var value: String

    public init(_ value: String) { self.value = value }
    public init(stringLiteral value: String) { self.value = value }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            value = s
        } else if let i = try? c.decode(Int.self) {
            value = String(i)
        } else if let arr = try? c.decode([Int].self) {
            value = arr.map(String.init).joined(separator: ",")
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Expected string or number")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

public struct ImportIssue: Error, Hashable, Sendable, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

public struct ImportResult: Sendable {
    public var timetable: Timetable
    /// Non-fatal problems (unknown day, missing pair) — those lessons were skipped.
    public var warnings: [String]
}

public enum TimetableImporter {

    /// Extracts the first JSON object from arbitrary chatbot output (handles ``` fences and prose).
    public static func extractJSON(from text: String) -> String {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else {
            return text
        }
        return String(text[open...close])
    }

    public static func decode(_ text: String, today: LocalDay = .today()) throws -> ImportResult {
        let json = extractJSON(from: text)
        let payload: TimetableImportV1
        do {
            payload = try JSONDecoder().decode(TimetableImportV1.self, from: Data(json.utf8))
        } catch let DecodingError.keyNotFound(key, ctx) {
            throw ImportIssue("Нет поля «\(key.stringValue)» (\(path(ctx.codingPath)))")
        } catch let DecodingError.typeMismatch(_, ctx) {
            throw ImportIssue("Неверный тип в \(path(ctx.codingPath))")
        } catch let DecodingError.dataCorrupted(ctx) {
            throw ImportIssue("Повреждённые данные: \(ctx.debugDescription)")
        } catch {
            throw ImportIssue("Не удалось прочитать JSON: \(error.localizedDescription)")
        }
        return try build(payload, today: today)
    }

    private static func path(_ keys: [CodingKey]) -> String {
        keys.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
    }

    public static func build(_ p: TimetableImportV1, today: LocalDay = .today()) throws -> ImportResult {
        var warnings: [String] = []

        // Grid
        var grid: BellGrid
        if let bells = p.bells, !bells.isEmpty {
            var slots: [BellSlot] = []
            for b in bells {
                guard let s = TimeOfDay(b.start), let e = TimeOfDay(b.end), s < e else {
                    throw ImportIssue("Пара \(b.number): неверное время \(b.start)–\(b.end)")
                }
                slots.append(BellSlot(number: b.number, start: s, end: e,
                                      firstHalfEnd: b.firstHalfEnd.flatMap(TimeOfDay.init),
                                      secondHalfStart: b.secondHalfStart.flatMap(TimeOfDay.init)))
            }
            grid = BellGrid(slots: slots)
        } else {
            grid = .standard
        }

        // Subjects
        var subjects: [Subject] = []
        var byName: [String: UUID] = [:]
        func key(_ s: String) -> String { s.lowercased().trimmingCharacters(in: .whitespaces) }
        func ensureSubject(_ name: String, short: String? = nil, color: String? = nil, teacher: String? = nil, room: String? = nil) -> UUID {
            if let id = byName[key(name)] { return id }
            let subject = Subject(
                name: name.trimmingCharacters(in: .whitespaces),
                shortName: short,
                colorHex: color.flatMap(normalizeHex) ?? Subject.palette[subjects.count % Subject.palette.count],
                teacher: teacher,
                defaultRoom: room
            )
            subjects.append(subject)
            byName[key(name)] = subject.id
            return subject.id
        }
        for s in p.subjects ?? [] {
            _ = ensureSubject(s.name, short: s.short, color: s.color, teacher: s.teacher, room: s.room)
        }

        // Mode
        let mode: ScheduleMode
        switch p.mode?.type.lowercased() {
        case "semester":
            guard let start = p.mode?.start.flatMap(LocalDay.init(iso:)),
                  let end = p.mode?.end.flatMap(LocalDay.init(iso:)) else {
                throw ImportIssue("Для режима semester нужны start и end в формате ГГГГ-ММ-ДД")
            }
            let holidays = Set((p.mode?.holidays ?? []).compactMap(LocalDay.init(iso:)))
            mode = .semester(Semester(start: start, end: end, holidays: holidays))
        default:
            mode = .simple(anchorDay: p.mode?.start.flatMap(LocalDay.init(iso:)) ?? today)
        }

        // Lessons
        var rules: [LessonRule] = []
        var usesCycle = false
        for (i, l) in p.lessons.enumerated() {
            guard let weekday = Weekday(token: l.day.value) else {
                warnings.append("Занятие \(i + 1) (\(l.subject)): непонятный день «\(l.day.value)»")
                continue
            }
            guard let slot = grid.slot(number: l.pair) else {
                warnings.append("Занятие \(i + 1) (\(l.subject)): нет пары №\(l.pair) в звонках")
                continue
            }
            guard let pattern = parseWeeks(l.weeks?.value) else {
                warnings.append("Занятие \(i + 1) (\(l.subject)): непонятные недели «\(l.weeks?.value ?? "")»")
                continue
            }
            if case .cycle = pattern { usesCycle = true }
            rules.append(LessonRule(
                subjectID: ensureSubject(l.subject),
                weekday: weekday,
                slotID: slot.id,
                part: parsePart(l.part),
                pattern: pattern,
                kind: l.kind.flatMap { LessonKind(rawValue: $0.lowercased()) },
                room: l.room,
                note: l.note
            ))
        }

        let cycle = p.cycleWeeks ?? (usesCycle ? 2 : 1)
        let tt = Timetable(name: p.name, mode: mode, cycleLength: cycle, grid: grid, subjects: subjects, rules: rules)
        return ImportResult(timetable: tt, warnings: warnings)
    }

    public static func parsePart(_ s: String?) -> LessonPart {
        switch s?.lowercased().trimmingCharacters(in: .whitespaces) {
        case "first", "firsthalf", "1", "1/2", "первая": .firstHalf
        case "second", "secondhalf", "2", "2/2", "вторая": .secondHalf
        default: .full
        }
    }

    /// nil or "all" → every; "A"/"А" → cycle 0; "B"/"Б" → cycle 1; "1,3,6-11" → weeks.
    public static func parseWeeks(_ s: String?) -> WeekPattern? {
        guard let raw = s?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return .every }
        switch raw.lowercased() {
        case "all", "every", "все", "каждая", "*": return .every
        case "a", "а", "odd", "нечёт", "нечет", "числитель": return .cycle(0)
        case "b", "б", "even", "чёт", "чет", "знаменатель": return .cycle(1)
        default: break
        }
        var set = Set<Int>()
        for token in raw.split(whereSeparator: { $0 == "," || $0 == " " || $0 == ";" }) {
            let range = token.split(whereSeparator: { $0 == "-" || $0 == "–" })
            if range.count == 2, let a = Int(range[0]), let b = Int(range[1]), a <= b, b - a < 100 {
                set.formUnion(a...b)
            } else if range.count == 1, let n = Int(range[0]) {
                set.insert(n)
            } else {
                return nil
            }
        }
        return set.isEmpty ? nil : .weeks(set)
    }

    static func normalizeHex(_ s: String) -> String? {
        var h = s.trimmingCharacters(in: .whitespaces).uppercased()
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, h.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + h
    }

    // MARK: Export

    public static func export(_ tt: Timetable) -> TimetableImportV1 {
        let mode: TimetableImportV1.Mode
        switch tt.mode {
        case .simple(let d):
            mode = .init(type: "simple", start: d.iso)
        case .semester(let s):
            mode = .init(type: "semester", start: s.start.iso, end: s.end.iso, holidays: s.holidays.sorted().map(\.iso))
        }
        let bells = tt.grid.slots.map {
            TimetableImportV1.Bell(number: $0.number, start: $0.start.description, end: $0.end.description,
                                   firstHalfEnd: $0.firstHalfEnd?.description, secondHalfStart: $0.secondHalfStart?.description)
        }
        let subjects = tt.subjects.map {
            TimetableImportV1.SubjectEntry(name: $0.name, short: $0.shortName, color: $0.colorHex, teacher: $0.teacher, room: $0.defaultRoom)
        }
        let lessons: [TimetableImportV1.Lesson] = tt.rules.compactMap { r in
            guard let subject = tt.subject(id: r.subjectID), let slot = tt.grid.slot(id: r.slotID) else { return nil }
            let part: String? = switch r.part {
            case .full: nil
            case .firstHalf: "first"
            case .secondHalf: "second"
            }
            let weeks: String? = switch r.pattern {
            case .every: nil
            case .cycle(let i): i == 0 ? "A" : (i == 1 ? "B" : nil)
            case .weeks(let s): s.sorted().map(String.init).joined(separator: ",")
            }
            return .init(subject: subject.name, day: r.weekday.token, pair: slot.number, part: part,
                         weeks: weeks, room: r.room, kind: r.kind?.rawValue, note: r.note)
        }
        return TimetableImportV1(name: tt.name, mode: mode, cycleWeeks: tt.cycleLength, bells: bells,
                                 subjects: subjects, lessons: lessons)
    }

    public static func exportJSON(_ tt: Timetable) throws -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try enc.encode(export(tt)), as: UTF8.self)
    }
}
