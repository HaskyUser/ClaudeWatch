import Foundation
import Combine
import UIKit
import WatchConnectivity

@MainActor
final class PhoneBridge: NSObject, WCSessionDelegate, ObservableObject {
    @Published var status = "Ожидание часов"
    @Published var lastQuestion = ""
    @Published var lastAnswer = ""
    private var busy = false
    private let speech = SpeechService()

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.status = error?.localizedDescription ?? "Связь активна. Можно говорить с часов." }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let id = message["id"] as? String else { replyHandler(["error": "Missing request ID"]); return }
        guard let audio = message["audio"] as? Data, !audio.isEmpty, audio.count <= Wire.maxAudioBytes,
              message["version"] as? Int == Wire.version else {
            replyHandler(VoiceReply(id: id, question: "", answer: "", error: "Некорректная запись. Повторите короткую фразу.", processingSeconds: 0).message)
            return
        }
        Task { @MainActor in
            guard !self.busy else {
                replyHandler(VoiceReply(id: id, question: "", answer: "", error: "iPhone ещё обрабатывает предыдущий запрос.", processingSeconds: 0).message)
                return
            }
            self.busy = true
            let start = Date()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            var worker: Task<Void, Never>?
            var background = UIBackgroundTaskIdentifier.invalid
            background = UIApplication.shared.beginBackgroundTask(withName: "Voice question") {
                self.speech.cancel()
                worker?.cancel()
            }
            worker = Task { @MainActor in
                defer {
                    self.busy = false
                    try? FileManager.default.removeItem(at: url)
                    if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
                }
                var question = ""
                do {
                    try audio.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    self.status = "Распознаю речь…"
                    question = try await self.speech.transcribe(url)
                    try Task.checkCancellation()
                    self.lastQuestion = question
                    self.status = "Claude отвечает…"
                    let answer = try await ClaudeClient.answer(question)
                    try Task.checkCancellation()
                    self.lastAnswer = answer
                    self.status = "Ответ отправлен на часы"
                    replyHandler(VoiceReply(id: id, question: question, answer: answer, error: nil, processingSeconds: Date().timeIntervalSince(start)).message)
                } catch {
                    self.status = error.localizedDescription
                    replyHandler(VoiceReply(id: id, question: question, answer: "", error: error.localizedDescription, processingSeconds: Date().timeIntervalSince(start)).message)
                }
            }
        }
    }
}
