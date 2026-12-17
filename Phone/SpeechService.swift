import Foundation
import Speech

// All completion paths run on the main queue, so the continuation resumes once.
@MainActor
final class SpeechService {
    private var task: SFSpeechRecognitionTask?
    private var timeout: Task<Void, Never>?
    private var continuation: CheckedContinuation<String, Error>?
    private var recognizer: SFSpeechRecognizer?

    func transcribe(_ url: URL) async throws -> String {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw AppFailure("Разрешите распознавание речи в приложении на iPhone.")
        }
        let locale = UserDefaults.standard.string(forKey: "locale") ?? "ru-RU"
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)), recognizer.isAvailable else {
            throw AppFailure("Распознавание недоступно. Проверьте язык и сеть iPhone.")
        }
        let cloud = UserDefaults.standard.bool(forKey: "allowCloudSpeech")
        guard cloud || recognizer.supportsOnDeviceRecognition else {
            throw AppFailure("Для этого языка нет локального STT. Включите облачное распознавание на iPhone или смените язык.")
        }
        self.recognizer = recognizer
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = !cloud
        request.shouldReportPartialResults = false
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            self.task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    if let result, result.isFinal {
                        let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                        self?.finish(text.isEmpty ? .failure(AppFailure("Речь не распознана.")) : .success(text))
                    } else if let error { self?.finish(.failure(error)) }
                }
            }
            self.timeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 12_000_000_000)
                guard !Task.isCancelled else { return }
                self?.finish(.failure(AppFailure("Распознавание заняло слишком долго.")))
            }
        }
    }
    func cancel() { finish(.failure(AppFailure("iOS завершила время фоновой обработки. Повторите с открытым приложением на iPhone."))) }
    private func finish(_ result: Result<String, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel(); timeout = nil
        task?.cancel(); task = nil; recognizer = nil
        continuation.resume(with: result)
    }
}
