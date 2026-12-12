import SwiftUI
import Vision
import OmniaDomain

/// On-device text recognition for board photos (Russian and English).
enum BoardText {
    nonisolated static func recognize(_ urls: [URL]) async -> String {
        var pages: [String] = []
        for url in urls {
            var request = RecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = [Locale.Language(identifier: "ru-RU"), Locale.Language(identifier: "en-US")]
            guard let observations = try? await request.perform(on: url) else { continue }
            let lines = observations.compactMap { $0.topCandidates(1).first?.string }
            if !lines.isEmpty { pages.append(lines.joined(separator: "\n")) }
        }
        return pages.joined(separator: "\n\n")
    }
}

/// What was read off the board: copy it, put it into the lesson note, or make flashcards of it.
struct BoardTextSheet: View {
    let text: String
    let subjectID: UUID?
    var onAddToNote: ((String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var edited = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $edited).frame(minHeight: 220)
                } footer: {
                    Text("Распознано на телефоне, без интернета. Поправь, если нужно.")
                }
                Section {
                    if let onAddToNote {
                        Button("В заметку к паре", systemImage: "note.text.badge.plus") {
                            onAddToNote(edited)
                            dismiss()
                        }
                    }
                    let cards = Flashcards.parse(edited, dashesOnly: true)
                    if let subjectID, !cards.isEmpty {
                        Button("Сделать карточки: \(cards.count)", systemImage: "rectangle.stack.badge.plus") {
                            FlashcardStore.shared.add(cards, subjectID: subjectID)
                            FlashcardStore.shared.refreshReminders()
                            dismiss()
                        }
                    }
                    Button("Скопировать", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = edited
                    }
                }
            }
            .navigationTitle("Текст с доски")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
            .onAppear { if edited.isEmpty { edited = text } }
        }
    }
}

struct BoardTextResult: Identifiable {
    let text: String
    let id = UUID()
}
