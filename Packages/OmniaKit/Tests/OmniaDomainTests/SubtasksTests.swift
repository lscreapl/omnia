import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SubtasksTests {
    @Test func splitsPastedLists() {
        #expect(Subtasks.split("1. Прочитать §3\n2) решить №5\n\n- конспект\n• [ ] выучить\n[x] сдать") ==
                ["Прочитать §3", "решить №5", "конспект", "выучить", "сдать"])
        #expect(Subtasks.split("2025 год — итоги") == ["2025 год — итоги"])
        #expect(Subtasks.split("  \n ") == [])
    }

    @Test func captionAndReset() {
        let steps = [Subtask(title: "a", isDone: true), Subtask(title: "b")]
        #expect(Subtasks.caption(steps) == "1/2")
        #expect(Subtasks.caption([]) == nil)
        #expect(!Subtasks.allDone(steps))
        let fresh = Subtasks.reset(steps)
        #expect(fresh.map(\.title) == ["a", "b"] && fresh.allSatisfy { !$0.isDone })
        #expect(fresh[0].id != steps[0].id)
    }
}
