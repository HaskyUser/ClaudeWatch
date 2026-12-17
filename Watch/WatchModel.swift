import Foundation
import Combine
import AVFoundation
import WatchConnectivity
import WatchKit

final class WatchModel: NSObject, ObservableObject, WCSessionDelegate, AVSpeechSynthesizerDelegate, AVAudioRecorderDelegate {
    enum Phase { case ready, recording, waiting, speaking }
    @Published var phase: Phase = .ready
    @Published var status = "Нажмите и говорите"
    @Published var question = ""
    @Published var answer = ""
    @Published var elapsed: Double = 0
    @Published var latency: Double?
    private var recorder: AVAudioRecorder?
    private let speaker = AVSpeechSynthesizer()
    private var recordingTimer: Timer?
    private var deadline: Timer?
    private var activeID: String?
    private var started = Date()
    private var sent = Date()
    private var audioURL: URL?
    private var requestingPermission = false

    override init() {
        super.init()
        speaker.delegate = self
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let error { DispatchQueue.main.async { self.status = error.localizedDescription } }
    }
    func toggle() {
        switch phase {
        case .ready: requestRecording()
        case .recording: stopAndSend()
        case .waiting: cancel()
        case .speaking: cancel()
        }
    }
    private func requestRecording() {
        guard !requestingPermission else { return }
        guard WCSession.default.activationState == .activated else {
            status = "Связь запускается. Повторите через секунду."; return
        }
        guard WCSession.default.isReachable else {
            status = "iPhone недоступен. Откройте приложение на телефоне и проверьте связь."; return
        }
        requestingPermission = true
        AVAudioSession.sharedInstance().requestRecordPermission { allowed in
            DispatchQueue.main.async {
                self.requestingPermission = false
                if allowed { self.startRecording() }
                else { self.status = "Разрешите доступ к микрофону в настройках часов." }
            }
        }
    }
    private func startRecording() {
        do {
            speaker.stopSpeaking(at: .immediate)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            audioURL = url
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 16000
            ])
            recorder.delegate = self
            guard recorder.record() else { throw AppFailure("Не удалось начать запись.") }
            self.recorder = recorder
            phase = .recording; status = "Слушаю… Нажмите для отправки"
            elapsed = 0; latency = nil; started = Date()
            WKInterfaceDevice.current().play(.start)
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.elapsed = Date().timeIntervalSince(self.started)
                if self.elapsed >= Wire.maxDuration { self.stopAndSend() }
            }
        } catch { fail(error.localizedDescription) }
    }
    private func stopAndSend() {
        recordingTimer?.invalidate(); recordingTimer = nil
        recorder?.stop(); recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false)
        guard let url = audioURL else { fail("Нет записи."); return }
        defer { try? FileManager.default.removeItem(at: url); audioURL = nil }
        do {
            let audio = try Data(contentsOf: url)
            guard elapsed >= 0.4, !audio.isEmpty else { throw AppFailure("Слишком коротко. Произнесите вопрос.") }
            guard audio.count <= Wire.maxAudioBytes else { throw AppFailure("Запись слишком большая. Скажите короче.") }
            guard WCSession.default.isReachable else { throw AppFailure("Потеряна связь с iPhone. Повторите вопрос.") }
            let id = UUID().uuidString
            activeID = id; sent = Date(); phase = .waiting; status = "Claude думает…"
            deadline = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
                self?.fail("Нет ответа за 45 секунд. Проверьте приложение и сеть на iPhone.")
            }
            WCSession.default.sendMessage(["version": Wire.version, "id": id, "audio": audio], replyHandler: { [weak self] message in
                DispatchQueue.main.async {
                    guard let self, self.activeID == id else { return }
                    guard let reply = VoiceReply.decode(message), reply.id == id else { self.fail("Некорректный ответ iPhone."); return }
                    self.deadline?.invalidate(); self.deadline = nil; self.activeID = nil
                    self.latency = Date().timeIntervalSince(self.sent)
                    if let error = reply.error { self.fail(error); return }
                    self.question = reply.question; self.answer = reply.answer
                    self.speak(reply.answer)
                }
            }, errorHandler: { [weak self] error in
                DispatchQueue.main.async {
                    guard self?.activeID == id else { return }
                    self?.fail("Связь: \(error.localizedDescription)")
                }
            })
        } catch { fail(error.localizedDescription) }
    }
    func speak(_ text: String) {
        guard !text.isEmpty else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: text.range(of: "[А-Яа-яЁё]", options: .regularExpression) == nil ? "en-US" : "ru-RU")
            phase = .speaking; status = "Говорю…"
            speaker.speak(utterance)
        } catch { fail("Ответ на экране. Озвучка: \(error.localizedDescription)") }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.phase = .ready; self.status = "Нажмите и говорите"; try? AVAudioSession.sharedInstance().setActive(false) }
    }
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        DispatchQueue.main.async { self.fail(error?.localizedDescription ?? "Ошибка записи.") }
    }
    func cancel() {
        activeID = nil; deadline?.invalidate(); deadline = nil
        recordingTimer?.invalidate(); recordingTimer = nil
        recorder?.stop(); recorder = nil
        speaker.stopSpeaking(at: .immediate)
        if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
        audioURL = nil; phase = .ready; status = "Нажмите и говорите"
        try? AVAudioSession.sharedInstance().setActive(false)
    }
    private func fail(_ message: String) {
        cancel(); status = message; WKInterfaceDevice.current().play(.failure)
    }
}
