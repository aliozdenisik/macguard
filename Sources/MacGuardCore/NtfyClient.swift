import Foundation

public enum NtfyClientError: Error, Equatable, Sendable {
    case invalidTopic
    case invalidResponse
    case httpStatus(Int)
}

public struct NtfyClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let baseURL = URL(string: "https://ntfy.sh")!
    private let transport: Transport

    public init(transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }) {
        self.transport = transport
    }

    public static func buildRequest(
        topic: String,
        accessToken: String?,
        payload: AlertPayload
    ) throws -> URLRequest {
        let trimmedTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTopic.isEmpty, !trimmedTopic.contains("/") else {
            throw NtfyClientError.invalidTopic
        }

        let url = baseURL.appendingPathComponent(trimmedTopic)
        var request = URLRequest(url: url, timeoutInterval: 10)
        if let attachment = payload.attachment, !attachment.isEmpty {
            request.httpMethod = "PUT"
            request.httpBody = attachment
            request.setValue(payload.filename ?? "snapshot.jpg", forHTTPHeaderField: "Filename")
            request.setValue(payload.message, forHTTPHeaderField: "Message")
        } else {
            request.httpMethod = "POST"
            request.httpBody = Data(payload.message.utf8)
        }
        request.setValue(payload.title, forHTTPHeaderField: "Title")
        request.setValue(String(payload.priority), forHTTPHeaderField: "Priority")

        if !payload.tags.isEmpty {
            request.setValue(payload.tags.joined(separator: ","), forHTTPHeaderField: "Tags")
        }
        if let token = accessToken?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    public func send(topic: String, accessToken: String?, payload: AlertPayload) async throws {
        let request = try Self.buildRequest(topic: topic, accessToken: accessToken, payload: payload)
        let (_, response) = try await transport(request)
        guard let http = response as? HTTPURLResponse else {
            throw NtfyClientError.invalidResponse
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw NtfyClientError.httpStatus(http.statusCode)
        }
    }
}
