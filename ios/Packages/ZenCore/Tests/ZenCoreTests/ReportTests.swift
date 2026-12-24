import Foundation
import Testing
@testable import ZenCore

struct ReportTests {
    private func draft(_ note: String, type: ReportType? = .bug) -> ReportDraft {
        var draft = ReportDraft()
        draft.type = type
        draft.note = note
        return draft
    }
    private let context = ReportContext(app: "1.0 (27)", ios: "26.1", device: "iPhone18,3")

    @Test func needsATypeAndANote() throws {
        #expect(draft("It stopped").canSend)
        #expect(!draft("It stopped", type: nil).canSend)
        #expect(!draft("").canSend)
        #expect(!draft(" \n ").canSend)
        #expect(try context.body(for: draft("", type: .idea)) == nil)
    }

    @Test func aNoteCanBeAsLongAsTheServiceTakes() {
        #expect(draft(String(repeating: "a", count: 4000)).canSend)
        #expect(draft(String(repeating: "a", count: 4001)).charactersOver == 1)
        // JavaScript counts this emoji as 2.
        #expect(draft(String(repeating: "🙂", count: 2000)).canSend)
        #expect(!draft(String(repeating: "🙂", count: 2001)).canSend)
    }

    /// The service's tests read this same text, so the two sides can't drift apart.
    @Test func bodyIsWhatTheServiceReads() throws {
        var report = draft("The \"timer\"\nstopped at 5/6 🙂")
        #expect(String(decoding: try #require(try context.body(for: report)), as: UTF8.self)
            == #"{"app":"1.0 (27)","device":"iPhone18,3","ios":"26.1","note":"The \"timer\"\nstopped at 5/6 🙂","type":"bug"}"#)
        report.screenshot = Data([0xFF, 0xD8, 0xFF])
        #expect(String(decoding: try #require(try context.body(for: report)), as: UTF8.self)
            == #"{"app":"1.0 (27)","device":"iPhone18,3","ios":"26.1","note":"The \"timer\"\nstopped at 5/6 🙂","screenshot":"/9j/","type":"bug"}"#)
    }

    @Test func everyTypeHasItsOwnQuestion() {
        #expect(ReportType.allCases.map(\.rawValue) == ["bug", "crash", "confusing", "idea"])
        #expect(Set(ReportType.allCases.map(\.prompt)).count == 4)
    }
}
