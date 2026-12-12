import SwiftUI
import UIKit
import Observation
import OmniaDomain

/// Links per subject. Kept beside the database so no schema change is needed.
@Observable
final class SubjectLinkStore {
    static let shared = SubjectLinkStore()
    private static let key = "omnia.subject.links.v1"

    private(set) var links: [UUID: [SubjectLink]] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([UUID: [SubjectLink]].self, from: data) {
            links = decoded
        }
    }

    func links(for subjectID: UUID) -> [SubjectLink] { links[subjectID] ?? [] }

    func set(_ list: [SubjectLink], for subjectID: UUID) {
        links[subjectID] = list.isEmpty ? nil : list
        if let data = try? JSONEncoder().encode(links) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// "Ссылки" on a subject page: course, chat, drive, call — one tap to open.
struct SubjectLinksSection: View {
    let subjectID: UUID
    private let store = SubjectLinkStore.shared
    @State private var newURL = ""
    @State private var newTitle = ""
    @Environment(\.openURL) private var openURL

    var body: some View {
        let list = store.links(for: subjectID)
        let parsed = SubjectLinks.url(from: newURL)
        Section {
            ForEach(list) { link in
                Button { openURL(link.url) } label: {
                    HStack {
                        Label(link.title, systemImage: link.symbol)
                        Spacer()
                        Text(link.url.host ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .contextMenu {
                    Button("Скопировать", systemImage: "doc.on.doc") { UIPasteboard.general.url = link.url }
                    ShareLink(item: link.url)
                }
            }
            .onDelete { offsets in
                var l = list
                l.remove(atOffsets: offsets)
                store.set(l, for: subjectID)
            }
            TextField("Ссылка: чат, курс, диск, зум…", text: $newURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(add)
            if let parsed {
                HStack {
                    TextField(SubjectLinks.defaultTitle(for: parsed), text: $newTitle)
                    Button("Добавить", systemImage: "plus.circle.fill", action: add).labelStyle(.iconOnly)
                }
            }
        } header: {
            Text("Ссылки")
        } footer: {
            if list.isEmpty { Text("Ссылки видны и в карточке каждой пары этого предмета.") }
        }
    }

    private func add() {
        guard let url = SubjectLinks.url(from: newURL) else { return }
        let title = newTitle.trimmingCharacters(in: .whitespaces)
        store.set(store.links(for: subjectID) + [SubjectLink(title: title.isEmpty ? SubjectLinks.defaultTitle(for: url) : title, url: url)],
                  for: subjectID)
        newURL = ""
        newTitle = ""
    }
}

/// Compact row of a subject's links for the lesson card.
struct SubjectLinksRow: View {
    let subjectID: UUID
    @Environment(\.openURL) private var openURL

    var body: some View {
        let list = SubjectLinkStore.shared.links(for: subjectID)
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list) { link in
                        Button { openURL(link.url) } label: {
                            Label(link.title, systemImage: link.symbol).font(.subheadline).lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }
}
