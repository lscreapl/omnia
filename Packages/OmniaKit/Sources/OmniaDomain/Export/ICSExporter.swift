import Foundation

/// Lessons → iCalendar (.ics) for Apple Calendar / Google Calendar import.
/// Every lesson is its own event (moves and cancellations already applied), so no RRULEs.
public enum ICSExporter {
    public static func make(lessons: [ResolvedLesson], calendarName: String,
                            timeZone: TimeZone = .current, now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        var lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Omnia//Timetable//RU",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH",
            "X-WR-CALNAME:\(escape(calendarName))",
            "X-WR-TIMEZONE:\(timeZone.identifier)",
        ]
        let stamp = utc(now)
        for l in lessons where l.occurrence.status == .scheduled {
            guard let start = l.day.date(at: l.time.start, calendar: cal),
                  let end = l.day.date(at: l.time.end, calendar: cal) else { continue }
            var summary = l.subject.name
            if let kind = l.occurrence.kind { summary += " (\(kind.titleRu.lowercased()))" }
            var desc: [String] = ["\(l.slot.number) пара"]
            if let t = l.subject.teacher, !t.isEmpty { desc.append(t) }
            if let n = l.occurrence.note, !n.isEmpty { desc.append(n) }
            lines += [
                "BEGIN:VEVENT",
                "UID:\(l.id.uuidString)@omnia",
                "DTSTAMP:\(stamp)",
                "DTSTART:\(utc(start))",
                "DTEND:\(utc(end))",
                "SUMMARY:\(escape(summary))",
            ]
            if let room = l.occurrence.room ?? l.subject.defaultRoom, !room.isEmpty {
                lines.append("LOCATION:\(escape(room))")
            }
            lines.append("DESCRIPTION:\(escape(desc.joined(separator: "\n")))")
            lines.append("END:VEVENT")
        }
        lines.append("END:VCALENDAR")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    static func utc(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let x = c.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
        return String(format: "%04d%02d%02dT%02d%02d%02dZ", x.year!, x.month!, x.day!, x.hour!, x.minute!, x.second!)
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    /// RFC 5545: lines longer than 75 octets are folded (continuation starts with a space).
    static func fold(_ line: String) -> String {
        var out = "", current = ""
        var size = 0
        for ch in line {
            let n = String(ch).utf8.count
            if size + n > 75 {
                out += current + "\r\n "
                current = ""
                size = 1
            }
            current.append(ch)
            size += n
        }
        return out + current
    }
}
