import Foundation
import Testing
@testable import OmniaServices

@Suite struct ServicesTests {
    @Test func multipartLayout() {
        var form = MultipartForm(boundary: "B")
        form.addField("model", "whisper-large-v3-turbo")
        form.addFile("file", fileName: "a.m4a", mimeType: "audio/mp4", data: Data("XYZ".utf8))
        let s = String(decoding: form.finalize(), as: UTF8.self)
        #expect(s.hasPrefix("--B\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\nwhisper-large-v3-turbo\r\n"))
        #expect(s.contains("filename=\"a.m4a\"\r\nContent-Type: audio/mp4\r\n\r\nXYZ\r\n"))
        #expect(s.hasSuffix("--B--\r\n"))
    }

    @Test func mimeTypes() {
        #expect(GroqClient.mimeType(for: URL(fileURLWithPath: "/x/rec.m4a")) == "audio/mp4")
        #expect(GroqClient.mimeType(for: URL(fileURLWithPath: "/x/rec.WAV")) == "audio/wav")
    }

    @Test func transientErrors() {
        #expect(ServiceError.http(status: 429, body: "").isTransient)
        #expect(ServiceError.http(status: 503, body: "").isTransient)
        #expect(!ServiceError.http(status: 401, body: "").isTransient)
        #expect(!ServiceError.missingAPIKey.isTransient)
    }
}
