import SwiftUI

@main
struct ClaudeWatchApp: App {
    @StateObject private var model = WatchModel()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            ScrollView {
                VStack(spacing: 10) {
                    Text("CLAUDE").font(.caption2.weight(.semibold)).tracking(3).foregroundStyle(.orange)
                    Button { model.toggle() } label: {
                        ZStack {
                            Circle().fill(model.phase == .recording ? Color.red.gradient : Color.orange.gradient)
                            if model.phase == .waiting { ProgressView().tint(.white) }
                            else {
                                Image(systemName: model.phase == .recording || model.phase == .speaking ? "stop.fill" : "mic.fill")
                                    .font(.system(size: 30, weight: .medium)).foregroundStyle(.white)
                            }
                        }.frame(width: 84, height: 84)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(model.phase == .ready ? "Записать вопрос" : "Остановить")
                    if model.phase == .recording {
                        Text(String(format: "%.1f / 15 с", model.elapsed)).monospacedDigit().foregroundStyle(.red)
                    }
                    Text(model.status).font(.footnote).multilineTextAlignment(.center)
                    if let latency = model.latency {
                        Text(String(format: "Ответ за %.1f с", latency)).font(.caption2).foregroundStyle(.secondary)
                    }
                    if !model.answer.isEmpty {
                        Text(model.question).font(.caption2).foregroundStyle(.secondary)
                        Text(model.answer).font(.body)
                        Button("Повторить ответ") { model.speak(model.answer) }
                            .disabled(model.phase != .ready)
                    }
                }.padding(.horizontal, 8)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { model.cancel() }
            }
        }
    }
}
