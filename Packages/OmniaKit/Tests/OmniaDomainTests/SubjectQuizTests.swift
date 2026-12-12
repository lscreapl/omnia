import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SubjectQuizTests {
    let reply = """
    Вот тест:
    ### 1
    **Вопрос:** Что такое производная?
    А) Площадь под графиком
    Б) Предел отношения приращений
    В) Сумма ряда
    Г) Корень уравнения
    Ответ: Б
    Пояснение: По определению.
    ### 2
    Вопрос: Что считает интеграл?
    A) Площадь
    B) Скорость
    C) Наклон
    D) Ничего
    Ответ: а
    ### 3
    Вопрос: Без ответа
    А) x
    Б) y
    """

    @Test func parsesQuestionsSkipsIncomplete() throws {
        let qs = SubjectQuiz.parse(reply)
        #expect(qs.count == 2)
        let first = try #require(qs.first)
        #expect(first.question == "Что такое производная?" && first.options.count == 4)
        #expect(first.correctText == "Предел отношения приращений" && first.explanation == "По определению.")
        #expect(qs[1].correct == 0 && qs[1].options[0] == "Площадь" && qs[1].number == 2)
    }

    @Test func scoreAndCards() {
        #expect(SubjectQuiz.scoreLine(right: 5, total: 5) == "5 из 5. Отлично.")
        #expect(SubjectQuiz.scoreLine(right: 2, total: 5) == "2 из 5. Стоит вернуться к конспектам.")
        let q = SubjectQuiz.parse(reply)[0]
        let card = SubjectQuiz.flashcards(missed: [q])[0]
        #expect(card.front == "Что такое производная?" && card.back == "Предел отношения приращений\nПо определению.")
    }
}
