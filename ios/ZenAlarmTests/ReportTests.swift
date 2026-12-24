import CryptoKit
import Foundation
import Testing
import UIKit
@testable import ZenAlarm
import ZenCore

@MainActor
struct ReportDraftFileTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID())/draft.json")

    @Test func aDraftIsThereNextTimeAndAnEmptyOneLeavesNoFile() {
        let center = ReportCenter(file: file)
        #expect(center.draft.isEmpty)
        center.draft.type = .idea
        center.draft.note = "Bigger numbers"
        center.draft.screenshot = Data([1, 2, 3])
        center.saveDraft()
        #expect(ReportCenter(file: file).draft == center.draft)

        center.draft = ReportDraft()
        center.saveDraft()
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aDamagedFileIsAnEmptyDraft() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: file)
        #expect(ReportCenter(file: file).draft.isEmpty)
    }

    /// In the exact forms the report service checks for.
    @Test func versionsAreInTheFormTheServiceTakes() throws {
        let context = ReportCenter.context
        #expect(try #/[\d.]{1,20} \(\d{1,10}\)/#.wholeMatch(in: context.app) != nil, "\(context.app)")
        #expect(try #/[\d.]{1,12}/#.wholeMatch(in: context.ios) != nil, "\(context.ios)")
        #expect(try #/[\w,]{1,32}/#.wholeMatch(in: context.device) != nil, "\(context.device)")
    }

    @Test func theScreenshotShowsTheAppAndFitsTheLimit() throws {
        let window = try #require(ReportCenter.appWindow)
        let data = ReportCenter.picture(of: window)
        #expect(data.starts(with: [0xFF, 0xD8]))
        #expect(data.count * 4 / 3 < 3_500_000)
        let image = try #require(UIImage(data: data)?.cgImage)
        #expect(image.width == Int(window.bounds.width * window.traitCollection.displayScale))
        // A blank picture has one color. Shrunk to 16 by 32, a real screen still has several.
        var pixels = [UInt32](repeating: 0, count: 16 * 32)
        let small = try #require(CGContext(data: &pixels, width: 16, height: 32, bitsPerComponent: 8, bytesPerRow: 64,
                                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        small.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 32))
        #expect(Set(pixels).count > 4)
    }
}

/// Answers the sender's requests in place of the service.
private final class StubService: URLProtocol {
    nonisolated(unsafe) static var answers: [(Int, String)] = []
    nonisolated(unsafe) static var requests: [(URLRequest, Data)] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[..<count]) }
        }
        Self.requests.append((request, body))
        guard !Self.answers.isEmpty, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let (status, text) = Self.answers.removeFirst()
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor @Suite(.serialized)
struct ReportSenderTests {
    private let challenge = Data(repeating: 7, count: 32)
    private var given: (Int, String) { (200, #"{"challenge":"\#(challenge.base64EncodedString())"}"#) }

    private func sender(_ answers: [(Int, String)]) -> ReportSender {
        StubService.answers = answers
        StubService.requests = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubService.self]
        return ReportSender(session: URLSession(configuration: configuration), attest: { ("key", $0) })
    }

    @Test func asksAppleToVouchForTheChallengeAndTheExactReport() async throws {
        let report = Data(#"{"note":"a/b \"c\" 🙂"}"#.utf8)
        try await sender([given, (201, "{}")]).send(report)
        let (request, body) = try #require(StubService.requests.last)
        #expect(request.url?.absoluteString == "https://zenalarm.srv2067137.hstgr.cloud/v1/reports")
        #expect(request.value(forHTTPHeaderField: "X-Challenge") == challenge.base64EncodedString())
        let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(sent["report"].map { Data($0.utf8) } == report)
        #expect(sent["keyId"] == "key")
        // The stand-in for Apple hands back the hash it was asked to vouch for.
        #expect(sent["attestation"] == Data(SHA256.hash(data: challenge + report)).base64EncodedString())
    }

    @Test func aRefusalOrNoConnectionIsAnError() async {
        await #expect(throws: ReportSender.Failure.tooMany) { try await sender([(429, "{}")]).send(Data()) }
        await #expect(throws: ReportSender.Failure.tooMany) { try await sender([given, (429, "{}")]).send(Data()) }
        await #expect(throws: ReportSender.Failure.notSent) { try await sender([given, (502, "{}")]).send(Data()) }
        await #expect(throws: ReportSender.Failure.notSent) { try await sender([given, (200, "{}")]).send(Data()) }
        await #expect(throws: (any Error).self) { try await sender([]).send(Data()) }
    }

    @Test func nothingIsSentWhenAppleWontVouch() async {
        var refused = sender([given, (201, "{}")])
        refused.attest = { _ in throw ReportSender.Failure.notSupported }
        await #expect(throws: ReportSender.Failure.notSupported) { try await refused.send(Data()) }
        #expect(StubService.requests.count == 1)
    }
}
