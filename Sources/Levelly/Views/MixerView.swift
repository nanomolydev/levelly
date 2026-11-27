import AppKit
import SwiftUI

struct MixerView: View {
    @ObservedObject var engine: MixerEngine

    var body: some View {
        VStack(spacing: 0) {
            header

            if engine.permissionDenied {
                permissionBanner
            } else if let message = engine.lastErrorMessage {
                errorBanner(message)
            }

            Divider()

            if engine.apps.isEmpty {
                VStack(spacing: 6) {
                    Text("Нет звучащих приложений")
                        .foregroundStyle(.secondary)
                    Text("Включи звук где-нибудь — приложение появится здесь")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(engine.apps) { app in
                            AppRowView(app: app)
                            if app.id != engine.apps.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .frame(maxHeight: 340)
            }

            Divider()
            footer
        }
        .frame(width: 320)
        .onAppear { engine.start() }
    }

    private var header: some View {
        HStack {
            Image(systemName: "slider.horizontal.3")
            Text("Levelly")
                .font(.system(size: 14, weight: .semibold))
            Spacer()
            Circle()
                .fill(engine.isRunning ? Color.green : Color.gray)
                .frame(width: 7, height: 7)
        }
        .padding(14)
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Нужен доступ к аудио других приложений")
                .font(.system(size: 12, weight: .medium))
            Text("Системные настройки → Конфиденциальность и безопасность → Запись звука → включи Levelly.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Открыть настройки") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
                    NSWorkspace.shared.open(url)
                }
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(Color.yellow.opacity(0.15))
    }

    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.red)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.08))
    }

    private var footer: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.1")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Slider(value: $engine.masterVolume, in: 0...1.5)
                Text("Общая")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Выйти из Levelly") {
                engine.stop()
                NSApplication.shared.terminate(nil)
            }
            .controlSize(.small)
        }
        .padding(12)
    }
}
