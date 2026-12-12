import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SummaryTermsTests {
    @Test func extract() {
        let summary = """
        Лекция о производных.
        - Производная — скорость изменения
        Задачи:
        - Решить №5 к пятнице
        **Термины:**
        - **Производная** — предел отношения приращений
        - Дифференциал: главная линейная часть приращения
        - просто текст без определения

        Ещё что-то
        """
        let cards = SummaryTerms.extract(summary)
        #expect(cards.map(\.front) == ["Производная", "Дифференциал"])
        #expect(cards.first?.back == "предел отношения приращений")
        #expect(SummaryTasks.extract(summary) == ["Решить №5 к пятнице"])
    }
}
