import Foundation

enum ClaudeClient {
    struct Response: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        let content: [Block]
    }
    static func answer(_ question: String) async throws -> String {
        let key = KeyStore.read()
        guard !key.isEmpty else { throw AppFailure("Откройте приложение на iPhone и сохраните API-ключ.") }
        let model = UserDefaults.standard.string(forKey: "model") ?? "claude-haiku-4-5"
        guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AppFailure("Укажите модель на iPhone.")
        }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "max_tokens": 180,
            "system": "Ты голосовой помощник на часах. Отвечай на языке пользователя, кратко, обычно 1–3 предложения, без Markdown. Не утверждай, что выполнил действия вне этого разговора.",
            "messages": [["role": "user", "content": question]]
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AppFailure("Нет ответа сервера.") }
        guard (200..<300).contains(http.statusCode) else {
            // Do not display server bodies: they can contain user content.
            let hint: String
            switch http.statusCode {
            case 401, 403: hint = "Проверьте API-ключ и доступ к модели."
            case 402: hint = "Проверьте баланс API."
            case 404: hint = "Проверьте название модели на iPhone."
            case 429: hint = "Лимит API. Попробуйте позже."
            default: hint = "Проверьте доступ к API и баланс; повторите позже."
            }
            throw AppFailure("Claude HTTP \(http.statusCode). \(hint)")
        }
        let result = try JSONDecoder().decode(Response.self, from: data)
        let text = result.content.filter { $0.type == "text" }.compactMap(\.text).joined(separator: "\n")
        guard !text.isEmpty else { throw AppFailure("Claude вернул пустой ответ.") }
        return text
    }
}
