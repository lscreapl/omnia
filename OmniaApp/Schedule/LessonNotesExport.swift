import SwiftUI
import UIKit
import OmniaDomain

/// Renders a lesson's "конспект" (text + board photos) into an A4 PDF.
enum LessonNotesPDF {
    static func make(_ notes: LessonNotes, photos: [URL]) -> URL? {
        make(fileName: notes.fileName, cover: nil, lessons: [(notes, photos)])
    }

    /// Several lessons in one file (a subject's whole term), with an optional cover line on top.
    static func make(fileName: String, cover: (title: String, subtitle: String)?, lessons: [(LessonNotes, [URL])]) -> URL? {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let width = page.width - margin * 2
        let url = FileManager.default.temporaryDirectory.appending(path: fileName + ".pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        do {
            try renderer.writePDF(to: url) { ctx in
                var y = page.height
                func ensure(_ h: CGFloat) {
                    if y + h > page.height - margin {
                        ctx.beginPage()
                        y = margin
                    }
                }
                func draw(_ s: NSAttributedString, spacing: CGFloat = 4) {
                    // Long paragraphs are broken into sentences so they can flow across pages.
                    for piece in pieces(s, width: width, maxHeight: page.height - margin * 2) {
                        let h = ceil(piece.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
                        ensure(h)
                        piece.draw(with: CGRect(x: margin, y: y, width: width, height: h),
                                   options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                        y += h + spacing
                    }
                }
                ensure(.greatestFiniteMagnitude)
                if let cover {
                    draw(attr(cover.title, .systemFont(ofSize: 26, weight: .bold)))
                    draw(attr(cover.subtitle, .systemFont(ofSize: 12), .darkGray), spacing: 24)
                }
                for (i, (notes, photos)) in lessons.enumerated() {
                    if i > 0 { y += 18 }
                    ensure(60)
                    draw(attr(notes.title, .systemFont(ofSize: cover == nil ? 22 : 18, weight: .semibold)))
                    if !notes.subtitle.isEmpty { draw(attr(notes.subtitle, .systemFont(ofSize: 12), .darkGray), spacing: 14) }
                    for section in notes.sections where section.heading != "Фото" {
                        draw(attr(section.heading, .systemFont(ofSize: 14, weight: .semibold)), spacing: 4)
                        for para in section.body.components(separatedBy: "\n") {
                            draw(attr(para, .systemFont(ofSize: 12)), spacing: 2)
                        }
                        y += 10
                    }
                    for photo in photos {
                        guard let image = UIImage(contentsOfFile: photo.path), image.size.width > 0 else { continue }
                        var size = CGSize(width: width, height: width * image.size.height / image.size.width)
                        let maxH = page.height - margin * 2
                        if size.height > maxH { size = CGSize(width: size.width * maxH / size.height, height: maxH) }
                        ensure(size.height)
                        image.draw(in: CGRect(x: margin + (width - size.width) / 2, y: y, width: size.width, height: size.height))
                        y += size.height + 12
                    }
                }
            }
        } catch {
            return nil
        }
        return url
    }

    nonisolated private static func attr(_ s: String, _ font: UIFont, _ color: UIColor = .black) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    }

    nonisolated private static func pieces(_ s: NSAttributedString, width: CGFloat, maxHeight: CGFloat) -> [NSAttributedString] {
        let h = s.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                               options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
        guard h > maxHeight / 3, s.length > 0 else { return [s] }
        let attrs = s.attributes(at: 0, effectiveRange: nil)
        var chunks: [String] = [], current = ""
        for sentence in s.string.split(separator: ".", omittingEmptySubsequences: false) {
            current += sentence + "."
            if current.count > 600 { chunks.append(current); current = "" }
        }
        if !current.isEmpty { chunks.append(String(current.dropLast())) }
        return chunks.map { NSAttributedString(string: $0.trimmingCharacters(in: .whitespaces), attributes: attrs) }
    }
}

/// System share sheet for an already-built file.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}
