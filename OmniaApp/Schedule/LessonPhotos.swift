import SwiftUI
import PhotosUI
import UIKit
import OmniaDomain

/// Photos of the board / slides, kept per lesson in the app's Documents folder.
enum LessonPhotoStore {
    static var root: URL {
        URL.documentsDirectory.appending(path: "LessonPhotos", directoryHint: .isDirectory)
    }

    static func dir(_ lessonID: UUID) -> URL {
        root.appending(path: lessonID.uuidString, directoryHint: .isDirectory)
    }

    /// Oldest first, so the order matches the lesson.
    static func photos(_ lessonID: UUID) -> [URL] {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: dir(lessonID), includingPropertiesForKeys: [.creationDateKey])) ?? []
        return urls.filter { $0.pathExtension == "jpg" }.sorted { created($0) < created($1) }
    }

    static func photos(lessons: [UUID]) -> [(lessonID: UUID, url: URL)] {
        lessons.flatMap { id in photos(id).map { (lessonID: id, url: $0) } }
    }

    @discardableResult
    static func save(_ image: UIImage, lessonID: UUID) -> URL? {
        let scaled = downscale(image, maxSide: 2400)
        guard let data = scaled.jpegData(compressionQuality: 0.8) else { return nil }
        let folder = dir(lessonID)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(4)).jpg")
        do { try data.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication) } catch { return nil }
        return url
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    private static func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }

    private static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return image }
        let k = maxSide / longest
        let target = CGSize(width: (size.width * k).rounded(), height: (size.height * k).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// A horizontal strip of thumbnails; tap opens the full-screen viewer.
struct PhotoStrip: View {
    let urls: [URL]
    /// nil: view only, no delete button.
    var onDelete: ((URL) -> Void)?
    @State private var opened: PhotoPage?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(urls.enumerated()), id: \.element) { i, url in
                    Button { opened = PhotoPage(index: i) } label: {
                        Thumbnail(url: url)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
        .fullScreenCover(item: $opened) { page in
            PhotoViewer(urls: urls, index: page.index, onDelete: onDelete)
        }
    }

    struct PhotoPage: Identifiable { let index: Int; var id: Int { index } }
}

private struct Thumbnail: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.fill.tertiary)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .task(id: url) {
            image = await Task.detached(priority: .utility) { [url] in
                guard let full = UIImage(contentsOfFile: url.path) else { return nil as UIImage? }
                return full.preparingThumbnail(of: CGSize(width: 216, height: 216))
            }.value
        }
    }
}

private struct PhotoViewer: View {
    let urls: [URL]
    @State var index: Int
    var onDelete: ((URL) -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TabView(selection: $index) {
                ForEach(Array(urls.enumerated()), id: \.element) { i, url in
                    ZoomableImage(url: url).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .automatic : .never))
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
                if urls.indices.contains(index) {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: urls[index])
                    }
                    if let onDelete {
                        ToolbarItem(placement: .bottomBar) {
                            Button("Удалить", systemImage: "trash", role: .destructive) {
                                onDelete(urls[index])
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ZoomableImage: View {
    let url: URL
    @State private var scale: CGFloat = 1

    var body: some View {
        Group {
            if let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFit()
                    .scaleEffect(scale)
                    .gesture(MagnifyGesture().onChanged { scale = max(1, min(5, $0.magnification)) }
                        .onEnded { _ in withAnimation { if scale < 1.2 { scale = 1 } } })
                    .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2.5 } }
            } else {
                ContentUnavailableView("Фото не найдено", systemImage: "photo")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// "Фото" inside a lesson: take a picture of the board or pick from the library.
struct LessonPhotosSection: View {
    let lessonID: UUID
    var subjectID: UUID? = nil
    /// Appends recognized board text to the lesson note.
    var onAddToNote: ((String) -> Void)? = nil
    @State private var urls: [URL] = []
    @State private var recognizing = false
    @State private var recognized: BoardTextResult?
    @State private var picked: [PhotosPickerItem] = []
    @State private var showCamera = false

    var body: some View {
        Section("Фото") {
            if !urls.isEmpty {
                PhotoStrip(urls: urls) { url in
                    LessonPhotoStore.delete(url)
                    reload()
                }
            }
            if !urls.isEmpty {
                Button {
                    recognizing = true
                    let photos = urls
                    Task {
                        let text = await BoardText.recognize(photos)
                        recognizing = false
                        recognized = BoardTextResult(text: text.isEmpty ? "Текст не найден." : text)
                    }
                } label: {
                    HStack {
                        Label("Распознать текст", systemImage: "text.viewfinder")
                        if recognizing { Spacer(); ProgressView() }
                    }
                }
                .disabled(recognizing)
            }
            HStack {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Снять доску", systemImage: "camera") { showCamera = true }
                        .buttonStyle(.borderless)
                    Spacer()
                }
                PhotosPicker(selection: $picked, maxSelectionCount: 10, matching: .images) {
                    Label("Из галереи", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.borderless)
            }
        }
        .onAppear(perform: reload)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        LessonPhotoStore.save(image, lessonID: lessonID)
                    }
                }
                picked = []
                reload()
            }
        }
        .sheet(item: $recognized) { r in
            BoardTextSheet(text: r.text, subjectID: subjectID, onAddToNote: onAddToNote)
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                LessonPhotoStore.save(image, lessonID: lessonID)
                reload()
            }
            .ignoresSafeArea()
        }
    }

    private func reload() { urls = LessonPhotoStore.photos(lessonID) }
}

/// System camera; calls back with the shot and closes itself.
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
