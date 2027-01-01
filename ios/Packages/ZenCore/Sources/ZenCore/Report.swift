import Foundation

/// What a tester is telling us. The raw values are also the GitHub labels.
public enum ReportType: String, Codable, CaseIterable, Sendable {
    case bug, crash, confusing, idea

    /// What the note box asks for.
    public var prompt: String {
        switch self {
        case .bug: "What happened, and what did you expect?"
        case .crash: "What were you doing just before it closed?"
        case .confusing: "What was hard to understand or find?"
        case .idea: "What would you like it to do?"
        }
    }
}

/// A report being written. It stays on the phone until it has been sent.
public struct ReportDraft: Codable, Equatable, Sendable {
    /// The report service refuses longer notes. It counts the way JavaScript does.
    public static let longestNote = 4000

    public var type: ReportType?
    public var note = ""
    /// A JPEG of the app, only once the tester has chosen to use it.
    public var screenshot: Data?

    public init() {}

    public var isEmpty: Bool { self == ReportDraft() }
    public var charactersOver: Int { max(note.utf16.count - Self.longestNote, 0) }
    public var isNoteEmpty: Bool { note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var canSend: Bool { type != nil && charactersOver == 0 && !isNoteEmpty }
}

/// The only things sent besides the draft.
public struct ReportContext: Equatable, Sendable {
    public let app: String
    public let ios: String
    public let device: String

    public init(app: String, ios: String, device: String) {
        self.app = app
        self.ios = ios
        self.device = device
    }

    /// The report as the service reads it (`report-service/src/report.ts`), or nil if it isn't finished.
    public func body(for draft: ReportDraft) throws -> Data? {
        guard draft.canSend, let type = draft.type else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Body(app: app, device: device, ios: ios, note: draft.note,
                                       screenshot: draft.screenshot, type: type))
    }

    private struct Body: Encodable {
        let app, device, ios, note: String
        let screenshot: Data?
        let type: ReportType
    }
}
