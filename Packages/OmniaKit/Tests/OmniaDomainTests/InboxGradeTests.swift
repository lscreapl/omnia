import Testing
@testable import OmniaDomain

@Suite struct InboxGradeTests {
    @Test func recognises() {
        #expect(InboxGrade.value(in: "Получил 5 по физике") == 5)
        #expect(InboxGrade.value(in: "четвёрка за эссе") == 4)
        #expect(InboxGrade.value(in: "оценка 3 за контрольную") == 3)
        #expect(InboxGrade.value(in: "Двойка по химии(") == 2)
    }

    @Test func ignoresOrdinaryNotes() {
        #expect(InboxGrade.value(in: "2 пары физики завтра") == nil)
        #expect(InboxGrade.value(in: "решить 5 задач") == nil)
        #expect(InboxGrade.value(in: "купить молоко") == nil)
    }
}
