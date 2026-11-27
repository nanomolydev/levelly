import SwiftUI

struct AppRowView: View {
    @ObservedObject var app: AppMixerState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if let icon = app.process.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 24, height: 24)
                } else {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(.secondary.opacity(0.2))
                        .frame(width: 24, height: 24)
                }

                Text(app.process.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                Spacer()

                Button {
                    app.normalizeEnabled.toggle()
                } label: {
                    Image(systemName: "waveform.path.ecg")
                        .foregroundStyle(app.normalizeEnabled ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(
                    "Стабилизация звука для этого приложения: тихие места (диалоги) " +
                    "станут громче, а резкие пики (скримеры, взрывы) прижмутся вниз. " +
                    "На остальные приложения не влияет."
                )

                Button {
                    app.isMuted.toggle()
                } label: {
                    Image(systemName: app.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .foregroundStyle(app.isMuted ? Color.red : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(app.isMuted ? "Включить звук" : "Выключить звук только для этого приложения")
            }

            HStack(spacing: 8) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                Slider(value: $app.volume, in: 0...1.5)
                    .disabled(app.isMuted)
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                Text("\(Int(app.volume * 100))%")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }
        }
        .padding(.vertical, 6)
        .opacity(app.isMuted ? 0.55 : 1)
    }
}
