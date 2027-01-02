// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraNotify
import AuraSync
import Foundation
import Testing

/// The relay client over a stubbed network (`URLProtocol`, no server): what it sends, that it
/// sends only over HTTPS, and that a refusal, an error or a timeout is reported as a failure,
/// never taken for a delivery (C7, the 2027-01-01 test round). Fake keys and data only.
@Suite("Relay client", .serialized)
struct AuraRelayClientTests {
    /// Answers every request with the status set here, or fails it, and keeps what was asked.
    final class Stub: URLProtocol, @unchecked Sendable {
        nonisolated(unsafe) static var status = 200
        nonisolated(unsafe) static var fails = false
        nonisolated(unsafe) static var requests: [(url: URL?, method: String?, body: Data?)] = []

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            var body = request.httpBody
            if body == nil, let stream = request.httpBodyStream {
                stream.open()
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable {
                    let n = stream.read(&buffer, maxLength: buffer.count)
                    if n <= 0 { break }
                    data.append(buffer, count: n)
                }
                stream.close()
                body = data
            }
            Self.requests.append((request.url, request.httpMethod, body))
            if Self.fails {
                client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                return
            }
            let response = HTTPURLResponse(
                url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data())
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}

        static func reset(status: Int = 200, fails: Bool = false) {
            self.status = status
            self.fails = fails
            requests = []
        }
    }

    private var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Stub.self]
        return URLSession(configuration: configuration)
    }

    /// A kit of this device and two recipients with push addresses, as JSON would hold it.
    private func kit(relayOn: Bool = true) throws -> AlertKit {
        let me = DeviceIdentity.make()
        func member(_ id: String, _ identity: DeviceIdentity) -> [String: Any] {
            [
                "deviceId": id, "name": "Fake \(id)", "platform": "iphone",
                "agreementKey": identity.agreementPublic.base64EncodedString(),
                "signingKey": identity.signingPublic.base64EncodedString(),
                "pushAddress": "fake-address-\(id)", "pushSecret": Relay.makeSecret(),
                "follows": ["*"], "alerts": true, "removed": false,
            ]
        }
        let json: [String: Any] = [
            "careCircleId": "fake-circle", "deviceId": "me",
            "agreementPrivate": me.agreementPrivate.base64EncodedString(),
            "signingPrivate": me.signingPrivate.base64EncodedString(),
            "members": [
                member("me", me), member("b", DeviceIdentity.make()),
                member("c", DeviceIdentity.make()),
            ],
            "relayOn": relayOn, "alertLocation": false, "namesInAlerts": false,
        ]
        return try JSONDecoder().decode(
            AlertKit.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func content() -> AlertContent {
        AlertContent(
            kind: .started, from: "me", recordingId: "r1", personId: "p1", name: nil,
            startMs: 1_767_225_600_000, alertAtMs: 1_767_225_900_000, sentMs: 1_767_225_600_000)
    }

    private let relay = URL(string: "https://relay.example.invalid")!

    @Test func anAlertIsPostedAsJSONToTheRelayForEveryRecipient() async throws {
        Stub.reset()
        let report = await AuraRelayConfig.send(
            content(), kit: try kit(), base: relay, session: session)
        #expect(report == .init(sent: 2, failed: 0))
        let request = try #require(Stub.requests.first)
        #expect(Stub.requests.count == 1)
        #expect(request.url?.absoluteString == "https://relay.example.invalid/v1/send")
        #expect(request.method == "POST")
        let body = try JSONDecoder().decode(Relay.Request.self, from: try #require(request.body))
        #expect(body.items.count == 2)
        // The relay sees sealed addresses and payloads only: no name, no person or recording id
        // as a value of its own (sealed base64 may hold any letters, so whole values are
        // checked, not substrings).
        let text = String(decoding: try #require(request.body), as: UTF8.self)
        for plain in ["\"Fake", "\"p1\"", "\"r1\"", "\"me\"", "fake-circle"] {
            #expect(!text.contains(plain), "\(plain) is readable by the relay")
        }
    }

    @Test(arguments: [400, 401, 429, 500, 503])
    func aRefusalIsReportedAsAFailure(status: Int) async throws {
        Stub.reset(status: status)
        let report = await AuraRelayConfig.send(
            content(), kit: try kit(), base: relay, session: session)
        #expect(report == .init(sent: 0, failed: 2))
    }

    @Test func aTimeoutIsReportedAsAFailure() async throws {
        Stub.reset(fails: true)
        let report = await AuraRelayConfig.send(
            content(), kit: try kit(), base: relay, session: session)
        #expect(report == .init(sent: 0, failed: 2))
    }

    @Test func nothingIsSentWithoutHTTPSOrWithTheRelayOff() async throws {
        Stub.reset()
        let plain = await AuraRelayConfig.send(
            content(), kit: try kit(), base: URL(string: "http://relay.example.invalid")!,
            session: session)
        let off = await AuraRelayConfig.send(
            content(), kit: try kit(relayOn: false), base: relay, session: session)
        let none = await AuraRelayConfig.send(
            content(), kit: try kit(), base: nil, session: session)
        #expect(plain == .init() && off == .init() && none == .init())
        #expect(Stub.requests.isEmpty)
    }

    @Test func aDeviceThatNeedsTheUpdateSendsNoRelayAlert() async throws {
        // D-34: while versions differ, relay alerts stop both ways.
        Stub.reset()
        var paused = try kit()
        paused.needsUpdate = true
        let report = await AuraRelayConfig.send(
            content(), kit: paused, base: relay, session: session)
        #expect(report == .init())
        #expect(Stub.requests.isEmpty)
    }
}
