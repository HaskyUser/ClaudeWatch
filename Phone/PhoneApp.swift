import SwiftUI
import Speech

@main
struct ClaudePhoneApp: App {
    @StateObject private var bridge = PhoneBridge()
    var body: some Scene { WindowGroup { PhoneView(bridge: bridge) } }
}

struct PhoneView: View {
    @ObservedObject var bridge: PhoneBridge
    @State private var key = ""
    @State private var notice = ""
    @AppStorage("model") private var model = "claude-haiku-4-5"
    @AppStorage("locale") private var locale = "ru-RU"
    @AppStorage("allowCloudSpeech") private var cloud = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Голосовой Claude", systemImage: "waveform.circle.fill")
                        .font(.title2.bold()).foregroundStyle(.orange)
                    Text(bridge.status)
                    Text("Откройте Claude на часах, нажмите микрофон и задайте вопрос.")
                        .foregroundStyle(.secondary)
                }
                Section("Подключение Claude") {
                    SecureField("API-ключ Anthropic", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Сохранить ключ в Keychain") {
                        do {
                            guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                                throw AppFailure("Введите ключ. Для удаления есть отдельная кнопка.")
                            }
                            try KeyStore.save(key); key = ""; notice = "Ключ сохранён на iPhone."
                        } catch { notice = error.localizedDescription }
                    }
                    Button("Удалить ключ", role: .destructive) {
                        do { try KeyStore.save(""); key = ""; notice = "Ключ удалён." }
                        catch { notice = error.localizedDescription }
                    }
                    TextField("Модель Claude", text: $model)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("API оплачивается отдельно по использованию. Подписка Claude не заменяет API-баланс.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Распознавание речи") {
                    Picker("Язык", selection: $locale) {
                        Text("Русский").tag("ru-RU")
                        Text("English").tag("en-US")
                    }
                    Toggle("Разрешить распознавание Apple в облаке", isOn: $cloud)
                    Text("По умолчанию запись обрабатывается на iPhone. Если локальный язык недоступен, приложение сообщит об этом. При включении облака аудио может отправляться Apple. Текст вопроса отправляется Anthropic.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Разрешить распознавание речи") {
                        SFSpeechRecognizer.requestAuthorization { result in
                            DispatchQueue.main.async {
                                notice = result == .authorized ? "Распознавание разрешено." : "Разрешите распознавание в Настройках iPhone → Конфиденциальность → Распознавание речи."
                            }
                        }
                    }
                }
                if !notice.isEmpty { Section { Text(notice) } }
                if !bridge.lastQuestion.isEmpty {
                    Section("Последний разговор · только в памяти") {
                        Text(bridge.lastQuestion).foregroundStyle(.secondary)
                        Text(bridge.lastAnswer)
                    }
                }
                Section {
                    Text("Для первого запуска откройте приложение на iPhone и выдайте разрешение. После перезагрузки iPhone сначала разблокируйте его. Фоновую работу и задержку нужно проверить на вашей паре устройств.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle("Claude Watch")
        }
    }
}
