import Foundation

/// Text the user copies into any chatbot (ChatGPT, Claude, DeepSeek…) together with
/// a photo or text of their schedule. The bot answers with JSON (or plain text with JSON
/// inside) that `TimetableImporter.decode` accepts. No API key or MCP needed.
public enum AIInstructions {
    public static let timetable = #"""
    Ты помогаешь перенести учебное расписание в приложение Omnia.
    Я пришлю расписание (фото, таблицу или текст). Ответь ТОЛЬКО одним JSON-объектом
    в формате ниже, без пояснений. Если не умеешь создавать файлы — просто напиши JSON текстом.

    {
      "format": "omnia.timetable",
      "version": 1,
      "name": "1 семестр",
      "mode": { "type": "simple", "start": "2026-09-01" },
      "cycleWeeks": 2,
      "bells": [
        { "number": 1, "start": "09:00", "end": "10:35", "firstHalfEnd": "09:45", "secondHalfStart": "09:50" },
        { "number": 2, "start": "10:45", "end": "12:20" }
      ],
      "subjects": [
        { "name": "Китайский язык", "short": "Китайский", "teacher": "Ли Мин", "room": "301" }
      ],
      "lessons": [
        { "subject": "Китайский язык", "day": "tue", "pair": 2, "weeks": "A", "kind": "seminar", "room": "301" },
        { "subject": "Физика", "day": "thu", "pair": 3, "part": "second", "weeks": "3,6,11", "kind": "lab" }
      ]
    }

    Правила:
    - "day": mon, tue, wed, thu, fri, sat, sun.
    - "pair": номер пары из "bells". Время занятия берётся из звонков, отдельно его не пиши.
    - "part": "full" (по умолчанию), "first" — первая половина пары, "second" — вторая.
    - "weeks": "all" (по умолчанию), "A" — первая неделя (числитель), "B" — вторая (знаменатель),
      или список номеров учебных недель: "1,3,5-9".
    - "kind": "lecture", "seminar", "lab" или "other".
    - "mode": { "type": "simple", "start": "<любой день недели А>" } — бессрочное расписание,
      или { "type": "semester", "start": "ГГГГ-ММ-ДД", "end": "ГГГГ-ММ-ДД", "holidays": ["ГГГГ-ММ-ДД"] } — семестр с датами.
    - "cycleWeeks": 2, если расписание различается по неделям А/Б, иначе 1.
    - Если звонки не указаны, пропусти "bells" — приложение подставит стандартную сетку.
    - Названия предметов пиши одинаково во всех занятиях. Ничего не выдумывай: если чего-то нет, пропусти поле.
    """#
}
