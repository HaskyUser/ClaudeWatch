import Foundation

enum Wire {
    static let version = 1
    static let maxAudioBytes = 60_000
    static let maxDuration: TimeInterval = 15
}

struct VoiceReply: Codable {
    let id: String
    let question: String
    let answer: String
    let error: String?
    let processingSeconds: Double

    var message: [String: Any] {
        ["reply": (try? JSONEncoder().encode(self)) ?? Data()]
    }
    static func decode(_ message: [String: Any]) -> VoiceReply? {
        guard let data = message["reply"] as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}

struct AppFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
