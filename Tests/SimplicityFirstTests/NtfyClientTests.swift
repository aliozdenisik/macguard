import Foundation
import SimplicityFirstCore
import Testing

struct NtfyClientTests {
    @Test func buildsSecurityAlertRequestWithPriority5AndNoAuthHeaderWhenPublic() throws {
        let payload = AlertPayload.securityAlert(reason: "Motion detected")
        let request = try NtfyClient.buildRequest(
            topic: "sf-0123456789abcdef0123456789abcdef",
            accessToken: nil,
            payload: payload
        )

        #expect(request.url?.absoluteString == "https://ntfy.sh/sf-0123456789abcdef0123456789abcdef")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Priority") == "5")
        #expect(request.value(forHTTPHeaderField: "Title") == payload.title)
        #expect(request.value(forHTTPHeaderField: "Tags") == "rotating_light,lock")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.httpBody == Data("Motion detected".utf8))
    }

    @Test func includesBearerAuthorizationWhenAccessTokenProvided() throws {
        let request = try NtfyClient.buildRequest(
            topic: "sf-private-topic",
            accessToken: "tk_private_token",
            payload: .testAlert()
        )

        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tk_private_token")
        #expect(request.value(forHTTPHeaderField: "Priority") == "3")
    }

    @Test func throwsOnNon2xxResponse() async {
        let client = NtfyClient { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 403,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(), response)
        }

        await #expect(throws: NtfyClientError.httpStatus(403)) {
            try await client.send(
                topic: "sf-private-topic",
                accessToken: nil,
                payload: .testAlert()
            )
        }
    }

    @Test func propagatesNetworkTimeoutAndOfflineErrors() async {
        let client = NtfyClient { _ in
            throw URLError(.timedOut)
        }

        await #expect(throws: URLError.self) {
            try await client.send(
                topic: "sf-0123456789abcdef0123456789abcdef",
                accessToken: nil,
                payload: .securityAlert(reason: "Lid moved")
            )
        }
    }

    @Test func succeedsOn200Response() async throws {
        let client = NtfyClient { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(), response)
        }

        try await client.send(
            topic: "sf-0123456789abcdef0123456789abcdef",
            accessToken: nil,
            payload: .testAlert()
        )
    }

    @Test func buildsPutRequestWithRawJpegBodyAndAttachmentHeaders() throws {
        let jpegBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        let payload = AlertPayload.securityAlert(reason: "Power adapter disconnected")
            .withAttachment(jpegBytes)
        let request = try NtfyClient.buildRequest(
            topic: "sf-0123456789abcdef0123456789abcdef",
            accessToken: "tk_secret",
            payload: payload
        )

        #expect(request.url?.absoluteString == "https://ntfy.sh/sf-0123456789abcdef0123456789abcdef")
        #expect(request.httpMethod == "PUT")
        #expect(request.httpBody == jpegBytes)
        #expect(request.value(forHTTPHeaderField: "Filename") == "snapshot.jpg")
        #expect(request.value(forHTTPHeaderField: "Message") == "Power adapter disconnected")
        #expect(request.value(forHTTPHeaderField: "Title") == payload.title)
        #expect(request.value(forHTTPHeaderField: "Priority") == "5")
        #expect(request.value(forHTTPHeaderField: "Tags") == "rotating_light,lock")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tk_secret")
    }
}
