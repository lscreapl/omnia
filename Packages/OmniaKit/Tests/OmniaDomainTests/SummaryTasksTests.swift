import Testing
@testable import OmniaDomain

@Suite struct SummaryTasksTests {
    @Test func bulletsUnderHeader() {
        let s = """
        Лекция о реформах 1860-х.
        - Крестьянская реформа
        - Земская реформа

        **Задачи:**
        - Конспект главы 4 к пятнице
        - Прочитать статью Зайончковского
        """
        #expect(SummaryTasks.extract(s) == ["Конспект главы 4 к пятнице", "Прочитать статью Зайончковского"])
    }

    @Test func numberedSectionAndInline() {
        let s = """
        1) Семинар по матану.
        2) Главное:
        - Ряды
        3) Задачи, сроки и домашние задания:
        1. Решить №214–220 к среде
        """
        #expect(SummaryTasks.extract(s) == ["Решить №214–220 к среде"])
        #expect(SummaryTasks.extract("Задачи: сдать отчёт завтра") == ["Сдать отчёт завтра"])
    }

    @Test func noneMentioned() {
        #expect(SummaryTasks.extract("Задачи: не упоминались.").isEmpty)
        #expect(SummaryTasks.extract("Просто разговор.\n- пункт").isEmpty)
    }
}
