import SwiftUI

public enum MediaProActionMode: Identifiable, Sendable {
    case compressToTarget(URL)
    case extractAudio(URL)
    case transcribe(URL)

    public var id: String {
        switch self {
        case .compressToTarget(let u): return "compress-\(u.absoluteString)"
        case .extractAudio(let u): return "audio-\(u.absoluteString)"
        case .transcribe(let u): return "transcribe-\(u.absoluteString)"
        }
    }

    public var sourceURL: URL {
        switch self {
        case .compressToTarget(let u), .extractAudio(let u), .transcribe(let u): return u
        }
    }
}

public struct MediaProActionModalView: View {
    public let mode: MediaProActionMode
    public let onCompleted: ([URL]) -> Void
    public let onClose: () -> Void

    @ViewState private var targetMBText: String = "5.0"
    @ViewState private var audioFormat: MediaProToolsService.AudioOutputFormat = .m4a
    @ViewState private var exportSRT: Bool = true
    @ViewState private var localeID: String = ""
    @ViewState private var isRunning: Bool = false
    @ViewState private var errorText: String? = nil

    private let loc = LocalizationManager.shared

    public init(
        mode: MediaProActionMode,
        onCompleted: @escaping ([URL]) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.mode = mode
        self.onCompleted = onCompleted
        self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: iconName)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.headline)
                    Text(mode.sourceURL.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            Divider()

            switch mode {
            case .compressToTarget:
                VStack(alignment: .leading, spacing: 8) {
                    Text(loc.text(es: "Tamaño objetivo máximo (MB):", en: "Target Maximum Size (MB):"))
                        .font(.subheadline.weight(.medium))
                    HStack(spacing: 8) {
                        TextField("5.0", text: $targetMBText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                        ForEach(["1", "5", "10", "25"], id: \.self) { preset in
                            Button("\(preset) MB") { targetMBText = preset }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                    Text(loc.text(
                        es: "Optimiza automáticamente calidad/escala de PDF, imagen o video hasta quedar por debajo del límite.",
                        en: "Automatically tunes quality/scale of PDF, image, or video to stay under the target size."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

            case .extractAudio:
                VStack(alignment: .leading, spacing: 8) {
                    Text(loc.text(es: "Formato de audio de salida:", en: "Output Audio Format:"))
                        .font(.subheadline.weight(.medium))
                    Picker("", selection: $audioFormat) {
                        ForEach(MediaProToolsService.AudioOutputFormat.allCases) { fmt in
                            Text(fmt.title).tag(fmt)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

            case .transcribe:
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(loc.text(es: "Exportar subtítulos con tiempos (.srt)", en: "Export timestamped subtitles (.srt)"), isOn: $exportSRT)
                    HStack {
                        Text(loc.text(es: "Idioma (opcional, ej. es-AR, en-US):", en: "Language (optional, e.g. es-AR, en-US):"))
                            .font(.caption)
                        TextField(loc.text(es: "Automático (Sistema)", en: "System Default"), text: $localeID)
                            .textFieldStyle(.roundedBorder)
                    }
                    Text(loc.text(
                        es: "Usa Apple Speech localmente en tu Mac (100% privado y gratuito).",
                        en: "Runs locally on your Mac using Apple Speech (100% private & free)."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    onClose()
                }
                .disabled(isRunning)

                Button {
                    runAction()
                } label: {
                    if isRunning {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(loc.text(es: "Ejecutar", en: "Run"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunning)
            }
        }
        .padding(18)
        .frame(width: 440)
    }

    private var iconName: String {
        switch mode {
        case .compressToTarget: return "arrow.down.right.and.arrow.up.left"
        case .extractAudio: return "waveform"
        case .transcribe: return "captions.bubble"
        }
    }

    private var titleText: String {
        switch mode {
        case .compressToTarget:
            return loc.text(es: "Comprimir a tamaño objetivo", en: "Compress to Target Size")
        case .extractAudio:
            return loc.text(es: "Extraer / Convertir audio", en: "Extract / Convert Audio")
        case .transcribe:
            return loc.text(es: "Transcribir audio/video localmente", en: "Transcribe Audio/Video Locally")
        }
    }

    private func runAction() {
        isRunning = true
        errorText = nil
        Task { @MainActor in
            do {
                let outputURL: URL
                switch mode {
                case .compressToTarget(let url):
                    let mb = Double(targetMBText.replacingOccurrences(of: ",", with: ".")) ?? 5.0
                    outputURL = try await MediaProToolsService.compressToTargetSize(sourceURL: url, targetMegabytes: max(0.2, mb))
                case .extractAudio(let url):
                    outputURL = try await MediaProToolsService.extractOrConvertAudio(sourceURL: url, format: audioFormat)
                case .transcribe(let url):
                    let trimmedLocale = localeID.trimmingCharacters(in: .whitespacesAndNewlines)
                    outputURL = try await MediaProToolsService.transcribeLocally(
                        sourceURL: url,
                        localeIdentifier: trimmedLocale.isEmpty ? nil : trimmedLocale,
                        exportSRT: exportSRT
                    )
                }
                isRunning = false
                onCompleted([outputURL])
            } catch {
                isRunning = false
                errorText = error.localizedDescription
            }
        }
    }
}
