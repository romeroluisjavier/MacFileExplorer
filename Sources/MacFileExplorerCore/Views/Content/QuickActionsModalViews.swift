@preconcurrency import AVFoundation
import AVKit
import SwiftUI

/// Modal para convertir una o más imágenes a `.jpg` o `.png` con calidad, PPP (DPI), ancho y peso máximo en MB.
public struct QuickActionImageConvertModalView: View {
    @Bindable var viewModel: ExplorerViewModel
    let targetURLs: [URL]
    @Environment(\.dismiss) private var dismiss

    @ViewState private var options = QuickActionImageConvertOptions()
    @ViewState private var isProcessing = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(viewModel: ExplorerViewModel, targetURLs: [URL]) {
        self.viewModel = viewModel
        self.targetURLs = targetURLs
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "photo.badge.arrow.down")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(loc.text(es: "Convertir imagen(es)", en: "Convert Image(s)"))
                        .font(.system(size: 15, weight: .semibold))
                    Text(loc.text(
                        es: "\(targetURLs.count) archivo(s) seleccionado(s)",
                        en: "\(targetURLs.count) file(s) selected"
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }
            }

            Divider()

            Form {
                Picker(loc.text(es: "Formato de salida:", en: "Output format:"), selection: $options.format) {
                    ForEach(QuickActionImageFormat.allCases) { format in
                        Text(format.displayTitle).tag(format)
                    }
                }
                .pickerStyle(.segmented)

                if options.format == .jpg {
                    HStack {
                        Text(loc.text(es: "Calidad JPG:", en: "JPG Quality:"))
                        Slider(value: $options.quality, in: 0.1...1.0, step: 0.05)
                        Text("\(Int((options.quality * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 42, alignment: .trailing)
                    }
                }

                HStack {
                    Text(loc.text(es: "Resolución (PPP / DPI):", en: "Resolution (DPI):"))
                    Spacer()
                    Picker("", selection: $options.dpi) {
                        Text(loc.text(es: "72 PPP (Pantalla)", en: "72 DPI (Screen)")).tag(72)
                        Text(loc.text(es: "150 PPP (Web/Doc)", en: "150 DPI (Web/Doc)")).tag(150)
                        Text(loc.text(es: "300 PPP (Impresión)", en: "300 DPI (Print)")).tag(300)
                    }
                    .frame(width: 190)
                }

                Toggle(
                    loc.text(es: "Mantener tamaño original", en: "Keep original size"),
                    isOn: $options.keepOriginalSize
                )

                if !options.keepOriginalSize {
                    HStack {
                        Text(loc.text(es: "Ancho esperado (px):", en: "Target width (px):"))
                        Spacer()
                        TextField("1920", value: $options.targetWidth, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 100)
                        Text("px")
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(
                    loc.text(es: "Limitar peso máximo esperado (MB)", en: "Limit target file size (MB)"),
                    isOn: $options.useTargetMaxSizeMB
                )

                if options.useTargetMaxSizeMB {
                    HStack {
                        Text(loc.text(es: "Peso máximo (MB):", en: "Max size (MB):"))
                        Spacer()
                        TextField("1.0", value: $options.targetMaxSizeMB, format: .number.precision(.fractionLength(1...2)))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 100)
                        Text("MB")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    isProcessing = true
                    let urls = targetURLs
                    let opts = options
                    Task { @MainActor in
                        do {
                            let created = try await QuickActionsService.convertImages(urls, options: opts)
                            await viewModel.reloadDirectoryAndSelect(created, startRenameOn: nil)
                            isProcessing = false
                            dismiss()
                        } catch {
                            viewModel.errorMessage = error.localizedDescription
                            isProcessing = false
                        }
                    }
                } label: {
                    if isProcessing {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(loc.text(es: "Convertir", en: "Convert"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isProcessing)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 470)
    }
}

/// Modal para convertir videos (`.mov`, etc.) a `.mp4` eligiendo calidad y peso máximo en MB.
public struct QuickActionVideoConvertModalView: View {
    @Bindable var viewModel: ExplorerViewModel
    let targetURLs: [URL]
    @Environment(\.dismiss) private var dismiss

    @ViewState private var options = QuickActionVideoConvertOptions()
    @ViewState private var isProcessing = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(viewModel: ExplorerViewModel, targetURLs: [URL]) {
        self.viewModel = viewModel
        self.targetURLs = targetURLs
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "film.stack")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(loc.text(es: "Convertir video(s) a MP4", en: "Convert Video(s) to MP4"))
                        .font(.system(size: 15, weight: .semibold))
                    Text(loc.text(
                        es: "\(targetURLs.count) video(s) seleccionado(s)",
                        en: "\(targetURLs.count) video(s) selected"
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }
            }

            Divider()

            Form {
                Picker(loc.text(es: "Calidad de exportación:", en: "Export quality:"), selection: $options.quality) {
                    ForEach(QuickActionVideoQuality.allCases) { quality in
                        Text(quality.localizedTitle(using: loc)).tag(quality)
                    }
                }

                Toggle(
                    loc.text(es: "Limitar peso máximo esperado (MB)", en: "Limit target file size (MB)"),
                    isOn: $options.useTargetMaxSizeMB
                )

                if options.useTargetMaxSizeMB {
                    HStack {
                        Text(loc.text(es: "Peso máximo (MB):", en: "Max size (MB):"))
                        Spacer()
                        TextField("10.0", value: $options.targetMaxSizeMB, format: .number.precision(.fractionLength(1...2)))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 100)
                        Text("MB")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    isProcessing = true
                    let urls = targetURLs
                    let opts = options
                    Task { @MainActor in
                        do {
                            let created = try await QuickActionsService.convertVideosToMP4(urls, options: opts)
                            await viewModel.reloadDirectoryAndSelect(created, startRenameOn: nil)
                            isProcessing = false
                            dismiss()
                        } catch {
                            viewModel.errorMessage = error.localizedDescription
                            isProcessing = false
                        }
                    }
                } label: {
                    if isProcessing {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(loc.text(es: "Convertir a MP4", en: "Convert to MP4"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isProcessing)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 450)
    }
}

/// Modal para recortar (Trim) un video con vista previa en vivo, milisegundos, zoom de línea de tiempo y Fade In / Fade Out.
public struct QuickActionVideoTrimModalView: View {
    @Bindable var viewModel: ExplorerViewModel
    let targetURL: URL
    @Environment(\.dismiss) private var dismiss

    @ViewState private var player: AVPlayer? = nil
    @ViewState private var durationSeconds: Double = 10.0
    @ViewState private var startSeconds: Double = 0.0
    @ViewState private var endSeconds: Double = 10.0
    @ViewState private var currentPlayheadSeconds: Double = 0.0
    @ViewState private var isPlaying = false
    @ViewState private var timelineThumbnails: [NSImage] = []
    @ViewState private var timelineZoom: Double = 1.0
    @ViewState private var fadeInSeconds: Double = 0.0
    @ViewState private var fadeOutSeconds: Double = 0.0
    @ViewState private var isLoaded = false
    @ViewState private var isProcessing = false
    @ViewState private var segmentStopTask: Task<Void, Never>? = nil
    @ViewState private var timeObserverToken: Any? = nil
    @ViewState private var observedPlayer: AVPlayer? = nil

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(viewModel: ExplorerViewModel, targetURL: URL) {
        self.viewModel = viewModel
        self.targetURL = targetURL
    }

    private func zoomedRange(around anchor: Double) -> ClosedRange<Double> {
        let total = max(0.2, durationSeconds)
        guard timelineZoom > 1.0 else { return 0...total }
        let span = total / timelineZoom
        let half = span / 2.0
        var low = max(0, anchor - half)
        var high = min(total, low + span)
        if high - low < span {
            low = max(0, high - span)
        }
        if high <= low { high = min(total, low + 0.1) }
        return low...high
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "scissors")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(loc.text(es: "Recortar video (Trim)", en: "Trim Video"))
                        .font(.system(size: 15, weight: .semibold))
                    Text(targetURL.lastPathComponent)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isLoaded {
                    Picker("", selection: $timelineZoom) {
                        Text("1×").tag(1.0)
                        Text("2×").tag(2.0)
                        Text("5×").tag(5.0)
                        Text("10×").tag(10.0)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                    .help(loc.text(es: "Expandir línea de tiempo para mayor precisión", en: "Expand timeline for finer precision"))
                }

                if isLoaded, player != nil {
                    Button {
                        playSelectedSegment()
                    } label: {
                        Label(
                            loc.text(es: "Reproducir recorte", en: "Play Trim"),
                            systemImage: "play.fill"
                        )
                        .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            // Vista previa del video en vivo
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.92))

                if let player, !isProcessing {
                    NativeTrimAVPlayerView(player: player)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onTapGesture {
                            togglePlayPause()
                        }
                } else if isProcessing {
                    VStack(spacing: 8) {
                        ProgressView()
                            .tint(.white)
                        Text(loc.text(es: "Recortando y guardando video…", en: "Trimming & saving video…"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                } else {
                    ProgressView(loc.text(es: "Cargando video…", en: "Loading video…"))
                        .tint(.white)
                }
            }
            .frame(height: 280)

            // Barra de reproducción interactiva con miniaturas y marcas visuales de corte (Inicio / Fin)
            if isLoaded {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Button {
                            togglePlayPause()
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 22)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(loc.text(es: "Reproducir / Pausar", en: "Play / Pause"))

                        Text("\(formatTime(currentPlayheadSeconds)) / \(formatTime(durationSeconds))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)

                        Spacer()

                        HStack(spacing: 10) {
                            HStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.yellow)
                                    .frame(width: 8, height: 8)
                                Text(loc.text(
                                    es: "Corte: \(formatTime(startSeconds)) → \(formatTime(endSeconds))",
                                    en: "Trim: \(formatTime(startSeconds)) → \(formatTime(endSeconds))"
                                ))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.primary)
                            }
                        }
                    }

                    TrimTimelineBarView(
                        duration: durationSeconds,
                        startSeconds: $startSeconds,
                        endSeconds: $endSeconds,
                        playheadSeconds: $currentPlayheadSeconds,
                        thumbnails: timelineThumbnails,
                        onSeek: { secs in
                            seekPlayer(to: secs)
                        }
                    )
                    .frame(height: 48)
                }
            }

            if isLoaded {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text(loc.text(es: "Inicio:", en: "Start:"))
                            .frame(width: 46, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { startSeconds },
                                set: { newVal in
                                    let clamped = min(newVal, max(0, endSeconds - 0.05))
                                    startSeconds = clamped
                                    seekPlayer(to: clamped)
                                }
                            ),
                            in: zoomedRange(around: startSeconds)
                        )
                        Button("-0.1s") {
                            let next = max(0, startSeconds - 0.1)
                            startSeconds = next
                            seekPlayer(to: next)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        Button("+0.1s") {
                            let next = min(max(0, endSeconds - 0.05), startSeconds + 0.1)
                            startSeconds = next
                            seekPlayer(to: next)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Text(formatTime(startSeconds))
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(width: 78, alignment: .trailing)

                        Button {
                            if let current = player?.currentTime() {
                                let secs = CMTimeGetSeconds(current)
                                if secs.isFinite {
                                    startSeconds = min(max(0, secs), max(0, endSeconds - 0.05))
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.left.to.line")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help(loc.text(es: "Fijar inicio en la posición actual del video", en: "Set start to current playhead"))
                    }

                    HStack(spacing: 6) {
                        Text(loc.text(es: "Fin:", en: "End:"))
                            .frame(width: 46, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { endSeconds },
                                set: { newVal in
                                    let clamped = max(newVal, min(durationSeconds, startSeconds + 0.05))
                                    endSeconds = clamped
                                    seekPlayer(to: clamped)
                                }
                            ),
                            in: zoomedRange(around: endSeconds)
                        )
                        Button("-0.1s") {
                            let next = max(min(durationSeconds, startSeconds + 0.05), endSeconds - 0.1)
                            endSeconds = next
                            seekPlayer(to: next)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        Button("+0.1s") {
                            let next = min(durationSeconds, endSeconds + 0.1)
                            endSeconds = next
                            seekPlayer(to: next)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Text(formatTime(endSeconds))
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(width: 78, alignment: .trailing)

                        Button {
                            if let current = player?.currentTime() {
                                let secs = CMTimeGetSeconds(current)
                                if secs.isFinite {
                                    endSeconds = max(min(durationSeconds, secs), min(durationSeconds, startSeconds + 0.05))
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.right.to.line")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help(loc.text(es: "Fijar fin en la posición actual del video", en: "Set end to current playhead"))
                    }

                    HStack(spacing: 16) {
                        HStack(spacing: 6) {
                            Text(loc.text(es: "Fade In (negro):", en: "Fade In (black):"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Picker("", selection: $fadeInSeconds) {
                                Text("0s").tag(0.0)
                                Text("0.5s").tag(0.5)
                                Text("1.0s").tag(1.0)
                                Text("1.5s").tag(1.5)
                                Text("2.0s").tag(2.0)
                            }
                            .frame(width: 82)
                        }

                        HStack(spacing: 6) {
                            Text(loc.text(es: "Fade Out (negro):", en: "Fade Out (black):"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Picker("", selection: $fadeOutSeconds) {
                                Text("0s").tag(0.0)
                                Text("0.5s").tag(0.5)
                                Text("1.0s").tag(1.0)
                                Text("1.5s").tag(1.5)
                                Text("2.0s").tag(2.0)
                            }
                            .frame(width: 82)
                        }

                        Spacer()

                        Text(loc.text(
                            es: "Duración: \(formatTime(max(0, endSeconds - startSeconds)))",
                            en: "Duration: \(formatTime(max(0, endSeconds - startSeconds)))"
                        ))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                    }
                }
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    cleanupPlayer()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    cleanupPlayer()
                    isProcessing = true
                    let url = targetURL
                    let start = startSeconds
                    let end = endSeconds
                    let fIn = fadeInSeconds
                    let fOut = fadeOutSeconds
                    Task { @MainActor in
                        do {
                            let created = try await QuickActionsService.trimVideo(
                                url,
                                startSeconds: start,
                                endSeconds: end,
                                fadeInSeconds: fIn,
                                fadeOutSeconds: fOut
                            )
                            isProcessing = false
                            dismiss()
                            await viewModel.reloadDirectoryAndSelect([created], startRenameOn: nil)
                        } catch {
                            viewModel.errorMessage = error.localizedDescription
                            isProcessing = false
                        }
                    }
                } label: {
                    if isProcessing {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(loc.text(es: "Recortar y guardar", en: "Trim & Save"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isLoaded || isProcessing || endSeconds <= startSeconds)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 680)
        .task {
            let asset = AVURLAsset(url: targetURL)
            var loadedDuration = 10.0
            if let cmDuration = try? await asset.load(.duration) {
                let secs = max(0.5, CMTimeGetSeconds(cmDuration))
                loadedDuration = secs
                durationSeconds = secs
                startSeconds = 0
                endSeconds = secs
            }
            let newPlayer = AVPlayer(url: targetURL)
            player = newPlayer
            installTimeObserver(on: newPlayer)
            isLoaded = true

            // Generar tira de miniaturas en segundo plano para la barra de reproducción
            let urlCopy = targetURL
            let durCopy = loadedDuration
            let thumbs = await Task.detached(priority: .utility) { () -> [NSImage] in
                let thumbAsset = AVURLAsset(url: urlCopy)
                let gen = AVAssetImageGenerator(asset: thumbAsset)
                gen.appliesPreferredTrackTransform = true
                gen.maximumSize = CGSize(width: 140, height: 80)
                let count = 12
                var images: [NSImage] = []
                images.reserveCapacity(count)
                for i in 0..<count {
                    if Task.isCancelled { break }
                    let frac = (Double(i) + 0.5) / Double(count)
                    let t = CMTime(seconds: durCopy * frac, preferredTimescale: 600)
                    if let cg = try? gen.copyCGImage(at: t, actualTime: nil) {
                        images.append(NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                    }
                }
                return images
            }.value
            if !Task.isCancelled {
                timelineThumbnails = thumbs
            }
        }
        .onDisappear {
            cleanupPlayer()
        }
    }

    private func installTimeObserver(on avPlayer: AVPlayer) {
        removeTimeObserver()
        let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600)
        let token = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            let secs = CMTimeGetSeconds(time)
            if secs.isFinite {
                Task { @MainActor in
                    currentPlayheadSeconds = max(0, min(durationSeconds, secs))
                    isPlaying = avPlayer.rate > 0.01
                }
            }
        }
        timeObserverToken = token
        observedPlayer = avPlayer
    }

    private func removeTimeObserver() {
        if let token = timeObserverToken, let obs = observedPlayer {
            obs.removeTimeObserver(token)
        }
        timeObserverToken = nil
        observedPlayer = nil
    }

    private func togglePlayPause() {
        guard let player else { return }
        segmentStopTask?.cancel()
        if player.rate > 0.01 {
            player.pause()
            isPlaying = false
        } else {
            if currentPlayheadSeconds >= durationSeconds - 0.05 {
                let start = CMTime(seconds: max(0, startSeconds), preferredTimescale: 1000)
                player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
                currentPlayheadSeconds = startSeconds
            }
            player.play()
            isPlaying = true
        }
    }

    private func seekPlayer(to seconds: Double) {
        segmentStopTask?.cancel()
        player?.pause()
        isPlaying = false
        let clamped = max(0, min(durationSeconds, seconds))
        currentPlayheadSeconds = clamped
        let target = CMTime(seconds: clamped, preferredTimescale: 1000)
        player?.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func playSelectedSegment() {
        guard let player else { return }
        segmentStopTask?.cancel()
        let start = CMTime(seconds: max(0, startSeconds), preferredTimescale: 1000)
        let segmentDuration = max(0.05, endSeconds - startSeconds)
        currentPlayheadSeconds = startSeconds
        player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
            Task { @MainActor in
                player.play()
                isPlaying = true
            }
        }
        segmentStopTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(segmentDuration))
            if !Task.isCancelled {
                player.pause()
                isPlaying = false
            }
        }
    }

    private func cleanupPlayer() {
        segmentStopTask?.cancel()
        segmentStopTask = nil
        removeTimeObserver()
        player?.pause()
        isPlaying = false
        player = nil
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, seconds)
        let mins = Int(total) / 60
        let secs = Int(total) % 60
        let millis = Int((total - Double(Int(total))) * 1000.0)
        return String(format: "%02d:%02d.%03d", mins, secs, millis)
    }
}

/// Barra de reproducción interactiva con tira de fotogramas, cabezal en vivo y marcas arrastrables de corte (Inicio / Fin).
private struct TrimTimelineBarView: View {
    let duration: Double
    @Binding var startSeconds: Double
    @Binding var endSeconds: Double
    @Binding var playheadSeconds: Double
    let thumbnails: [NSImage]
    let onSeek: (Double) -> Void

    private enum DragTarget {
        case none
        case startHandle
        case endHandle
        case playhead
    }

    @ViewState private var activeDrag: DragTarget = .none

    private let handleWidth: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let totalWidth = max(1, geo.size.width)
            let trackWidth = max(1, totalWidth - handleWidth * 2)
            let safeDuration = max(0.1, duration)
            let startRatio = min(1, max(0, startSeconds / safeDuration))
            let endRatio = min(1, max(startRatio, endSeconds / safeDuration))
            let playheadRatio = min(1, max(0, playheadSeconds / safeDuration))

            let startX = handleWidth + CGFloat(startRatio) * trackWidth
            let endX = handleWidth + CGFloat(endRatio) * trackWidth
            let playheadX = handleWidth + CGFloat(playheadRatio) * trackWidth

            ZStack(alignment: .leading) {
                // 1. Fondo con tira de fotogramas del video (filmstrip)
                HStack(spacing: 0) {
                    if thumbnails.isEmpty {
                        LinearGradient(
                            colors: [Color.white.opacity(0.08), Color.white.opacity(0.04)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        ForEach(Array(thumbnails.enumerated()), id: \.offset) { _, img in
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: trackWidth / CGFloat(thumbnails.count), height: geo.size.height - 6)
                                .clipped()
                        }
                    }
                }
                .frame(width: trackWidth, height: geo.size.height - 6)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .offset(x: handleWidth)

                // 2. Zonas oscurecidas fuera del recorte (lo que se descarta)
                if startX > handleWidth {
                    Rectangle()
                        .fill(Color.black.opacity(0.64))
                        .frame(width: max(0, startX - handleWidth), height: geo.size.height - 6)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .offset(x: handleWidth)
                }

                if endX < handleWidth + trackWidth {
                    Rectangle()
                        .fill(Color.black.opacity(0.64))
                        .frame(width: max(0, (handleWidth + trackWidth) - endX), height: geo.size.height - 6)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .offset(x: endX)
                }

                // 3. Marco amarillo/ámbar del segmento seleccionado (estilo QuickTime)
                VStack(spacing: 0) {
                    Rectangle().fill(Color.yellow).frame(height: 3)
                    Spacer()
                    Rectangle().fill(Color.yellow).frame(height: 3)
                }
                .frame(width: max(2, endX - startX), height: geo.size.height - 4)
                .offset(x: startX)

                // 4. Marca / tirador de corte INICIO (izquierda)
                trimHandle(isStart: true, isActive: activeDrag == .startHandle)
                    .frame(width: handleWidth, height: geo.size.height - 4)
                    .offset(x: startX - handleWidth)

                // 5. Marca / tirador de corte FIN (derecha)
                trimHandle(isStart: false, isActive: activeDrag == .endHandle)
                    .frame(width: handleWidth, height: geo.size.height - 4)
                    .offset(x: endX)

                // 6. Cabezal de reproducción en vivo (playhead blanco)
                ZStack(alignment: .top) {
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2, height: geo.size.height)
                        .shadow(color: .black.opacity(0.75), radius: 2, x: 0, y: 0)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 8, height: 8)
                        .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                        .offset(y: -2)
                }
                .offset(x: playheadX - 4)
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let x = value.location.x
                        if activeDrag == .none {
                            let distStart = abs(x - (startX - handleWidth * 0.5))
                            let distEnd = abs(x - (endX + handleWidth * 0.5))
                            let hitThreshold: CGFloat = 18
                            if distStart <= hitThreshold && distStart <= distEnd {
                                activeDrag = .startHandle
                            } else if distEnd <= hitThreshold {
                                activeDrag = .endHandle
                            } else {
                                activeDrag = .playhead
                            }
                        }

                        let normalized = Double(min(max(0, x - handleWidth), trackWidth) / trackWidth)
                        let targetSecs = normalized * safeDuration

                        switch activeDrag {
                        case .startHandle:
                            let clamped = min(max(0, targetSecs), max(0, endSeconds - 0.05))
                            startSeconds = clamped
                            onSeek(clamped)
                        case .endHandle:
                            let clamped = max(min(safeDuration, targetSecs), min(safeDuration, startSeconds + 0.05))
                            endSeconds = clamped
                            onSeek(clamped)
                        case .playhead, .none:
                            let clamped = min(max(0, targetSecs), safeDuration)
                            playheadSeconds = clamped
                            onSeek(clamped)
                        }
                    }
                    .onEnded { _ in
                        activeDrag = .none
                    }
            )
        }
    }

    private func trimHandle(isStart: Bool, isActive: Bool) -> some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: isStart ? 6 : 0,
                bottomLeadingRadius: isStart ? 6 : 0,
                bottomTrailingRadius: isStart ? 0 : 6,
                topTrailingRadius: isStart ? 0 : 6
            )
            .fill(isActive ? Color.orange : Color.yellow)
            .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)

            Image(systemName: isStart ? "chevron.compact.left" : "chevron.compact.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.85))
        }
    }
}

/// Reproductor nativo AppKit (`AVPlayerView`) para evitar el crash de `_AVKit_SwiftUI.VideoPlayer`
/// (`_swift_initClassMetadataImpl` / `getSuperclassMetadata`) en paquetes SwiftPM con macOS 15/26.
private struct NativeTrimAVPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.showsFullScreenToggleButton = false
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}
