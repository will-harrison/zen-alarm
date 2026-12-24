import CryptoKit
import DeviceCheck
import Foundation

/// Sends a finished report to the report service, with Apple's word that this app sent it.
/// There is no key in the app: see docs/report-back.md.
struct ReportSender {
    enum Failure: Error { case tooMany, notSupported, notSent }

    var service = URL(string: "https://zenalarm.srv2067137.hstgr.cloud")!
    // Nothing about a report stays in a cache or a cookie.
    var session = URLSession(configuration: .ephemeral)
    var attest: (_ clientDataHash: Data) async throws -> (keyID: String, attestation: Data) = ReportSender.appAttest

    func send(_ report: Data) async throws {
        let answer = try await ask(URLRequest(url: service.appending(path: "v1/challenge")), expecting: 200)
        let challenge = try JSONDecoder().decode(Challenge.self, from: answer).challenge
        let (keyID, attestation) = try await attest(Data(SHA256.hash(data: challenge + report)))

        var request = URLRequest(url: service.appending(path: "v1/reports"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(challenge.base64EncodedString(), forHTTPHeaderField: "X-Challenge")
        request.httpBody = try JSONEncoder().encode(
            Envelope(keyId: keyID, attestation: attestation, report: String(decoding: report, as: UTF8.self)))
        _ = try await ask(request, expecting: 201)
    }

    private struct Challenge: Decodable { let challenge: Data }
    private struct Envelope: Encodable {
        let keyId: String
        let attestation: Data
        let report: String
    }

    private func ask(_ request: URLRequest, expecting status: Int) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case status: return data
        case 429: throw Failure.tooMany
        default: throw Failure.notSent
        }
    }

    /// A new key for each report, so no two reports can be tied to one phone.
    static func appAttest(_ clientDataHash: Data) async throws -> (keyID: String, attestation: Data) {
        let service = DCAppAttestService.shared
        guard service.isSupported else { throw Failure.notSupported }
        let keyID = try await service.generateKey()
        return (keyID, try await service.attestKey(keyID, clientDataHash: clientDataHash))
    }
}
