import AppKit
import AVFoundation
import Foundation
import PDFKit
import Speech

/// Servicios Multimedia Pro:
/// - #42 Compresor por Tamaño Objetivo (PDF, Imágenes y Video)
/// - #43 Extractor y Conversor de Audio (M4A / WAV + Trim)
/// - #45 Transcripción Local de Audio/Video a `.txt` o `.srt` con Apple Speech
public enum MediaProToolsService {

    // MARK: - #42 Compresor por Tamaño Objetivo

    public static func compressToTargetSize(
        sourceURL: URL,
        targetMegabytes: Double
    ) async throws -> URL {
        let targetBytes = max(100 * 1024, Int64(targetMegabytes * 1024 * 1024))
        let ext = sourceURL.pathExtension.lowercased()

        if ext == "pdf" {
            return try await compressPDFToTarget(sourceURL: sourceURL, targetBytes: targetBytes)
        } else if QuickActionsService.isVideoURL(sourceURL) {
            return try await compressVideoToTarget(sourceURL: sourceURL, targetBytes: targetBytes)
        } else {
            return try await compressImageToTarget(sourceURL: sourceURL, targetBytes: targetBytes)
        }
    }

    private static func compressImageToTarget(sourceURL: URL, targetBytes: Int64) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            guard let image = NSImage(contentsOf: sourceURL),
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff) else {
                throw NSError(domain: "MacFileExplorer.MediaPro", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot load image"])
            }

            let outURL = uniqueSiblingURL(for: sourceURL, suffix: "_compressed", ext: "jpg")
            var bestData: Data? = nil
            var scale: CGFloat = 1.0

            for _ in 0..<4 {
                let targetW = max(120, Int(CGFloat(rep.pixelsWide) * scale))
                let targetH = max(120, Int(CGFloat(rep.pixelsHigh) * scale))
                let scaledRep = resizedBitmap(from: image, width: targetW, height: targetH) ?? rep

                var lo: Double = 0.08
                var hi: Double = 0.94
                for _ in 0..<6 {
                    let mid = (lo + hi) * 0.5
                    if let d = scaledRep.representation(using: .jpeg, properties: [.compressionFactor: mid]) {
                        bestData = d
                        if Int64(d.count) <= targetBytes {
                            lo = mid
                        } else {
                            hi = mid
                        }
                    }
                }
                if let d = scaledRep.representation(using: .jpeg, properties: [.compressionFactor: lo]),
                   Int64(d.count) <= targetBytes {
                    bestData = d
                    break
                }
                scale *= 0.65
            }

            guard let finalData = bestData else {
                throw NSError(domain: "MacFileExplorer.MediaPro", code: 2, userInfo: [NSLocalizedDescriptionKey: "Compression failed"])
            }
            try finalData.write(to: outURL, options: .atomic)
            return outURL
        }.value
    }

    private static func compressPDFToTarget(sourceURL: URL, targetBytes: Int64) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            guard let pdf = PDFDocument(url: sourceURL), pdf.pageCount > 0 else {
                throw NSError(domain: "MacFileExplorer.MediaPro", code: 3, userInfo: [NSLocalizedDescriptionKey: "Cannot open PDF"])
            }
            let outURL = uniqueSiblingURL(for: sourceURL, suffix: "_compressed", ext: "pdf")
            let qualities: [(dpiScale: CGFloat, jpegQ: Double)] = [
                (1.5, 0.72), (1.2, 0.55), (1.0, 0.42), (0.8, 0.30)
            ]

            for attempt in qualities {
                let outPDF = PDFDocument()
                for idx in 0..<pdf.pageCount {
                    guard let page = pdf.page(at: idx) else { continue }
                    let bounds = page.bounds(for: .mediaBox)
                    let pxW = max(200, Int(bounds.width * attempt.dpiScale))
                    let pxH = max(200, Int(bounds.height * attempt.dpiScale))
                    let thumb = page.thumbnail(of: NSSize(width: pxW, height: pxH), for: .mediaBox)
                    if let tiff = thumb.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: attempt.jpegQ]),
                       let compressedImg = NSImage(data: jpegData),
                       let newPage = PDFPage(image: compressedImg) {
                        outPDF.insert(newPage, at: outPDF.pageCount)
                    }
                }
                outPDF.write(to: outURL)
                let size = (try? FileManager.default.attributesOfItem(atPath: outURL.path(percentEncoded: false))[.size] as? Int64) ?? Int64.max
                if size <= targetBytes {
                    return outURL
                }
            }
            return outURL
        }.value
    }

    private static func compressVideoToTarget(sourceURL: URL, targetBytes: Int64) async throws -> URL {
        let outURL = uniqueSiblingURL(for: sourceURL, suffix: "_compressed", ext: "mp4")
        let presets = [
            AVAssetExportPreset1280x720,
            AVAssetExportPreset960x540,
            AVAssetExportPreset640x480,
            AVAssetExportPresetLowQuality
        ]
        let asset = AVURLAsset(url: sourceURL)
        for preset in presets {
            try? FileManager.default.removeItem(at: outURL)
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            session.outputURL = outURL
            session.outputFileType = .mp4
            session.shouldOptimizeForNetworkUse = true
            await session.export()
            let size = (try? FileManager.default.attributesOfItem(atPath: outURL.path(percentEncoded: false))[.size] as? Int64) ?? Int64.max
            if size <= targetBytes {
                return outURL
            }
        }
        return outURL
    }

    // MARK: - #43 Extractor y Conversor de Audio

    public enum AudioOutputFormat: String, CaseIterable, Identifiable, Sendable {
        case m4a
        case wav

        public var id: String { rawValue }
        public var title: String { rawValue.uppercased() }
    }

    public static func extractOrConvertAudio(
        sourceURL: URL,
        format: AudioOutputFormat
    ) async throws -> URL {
        let outURL = uniqueSiblingURL(for: sourceURL, suffix: "_audio", ext: format.rawValue)
        let asset = AVURLAsset(url: sourceURL)
        let preset = (format == .m4a) ? AVAssetExportPresetAppleM4A : AVAssetExportPresetPassthrough
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw NSError(domain: "MacFileExplorer.Audio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot export audio"])
        }
        session.outputURL = outURL
        session.outputFileType = (format == .m4a) ? .m4a : .wav
        await session.export()
        if let err = session.error {
            throw err
        }
        return outURL
    }

    // MARK: - #45 Transcripción Local de Audio/Video a Texto o Subtítulos (.txt / .srt)

    public static func transcribeLocally(
        sourceURL: URL,
        localeIdentifier: String?,
        exportSRT: Bool
    ) async throws -> URL {
        let authStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard authStatus == .authorized else {
            let msg = await MainActor.run {
                LocalizationManager.shared.text(
                    es: "Habilitá el permiso de Reconocimiento de Voz en Ajustes del Sistema → Privacidad y Seguridad.",
                    en: "Enable Speech Recognition permission in System Settings → Privacy & Security."
                )
            }
            throw NSError(
                domain: "MacFileExplorer.Speech",
                code: 10,
                userInfo: [NSLocalizedDescriptionKey: msg]
            )
        }

        let recognizer: SFSpeechRecognizer?
        if let localeIdentifier, !localeIdentifier.isEmpty {
            recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))
        } else {
            recognizer = SFSpeechRecognizer()
        }
        guard let recognizer, recognizer.isAvailable else {
            throw NSError(domain: "MacFileExplorer.Speech", code: 11, userInfo: [NSLocalizedDescriptionKey: "Speech recognizer unavailable"])
        }

        // Si es video, extraer audio temporal primero a m4a para máxima compatibilidad
        var recognitionURL = sourceURL
        var tempAudioURL: URL? = nil
        if QuickActionsService.isVideoURL(sourceURL) {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mfe_speech_\(UUID().uuidString).m4a")
            let asset = AVURLAsset(url: sourceURL)
            if let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) {
                session.outputURL = tmp
                session.outputFileType = .m4a
                await session.export()
                if FileManager.default.fileExists(atPath: tmp.path(percentEncoded: false)) {
                    recognitionURL = tmp
                    tempAudioURL = tmp
                }
            }
        }
        defer {
            if let tempAudioURL { try? FileManager.default.removeItem(at: tempAudioURL) }
        }

        let request = SFSpeechURLRecognitionRequest(url: recognitionURL)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let outputString: String = try await withCheckedThrowingContinuation { cont in
            var didResume = false
            recognizer.recognitionTask(with: request) { res, err in
                if didResume { return }
                if let err {
                    didResume = true
                    cont.resume(throwing: err)
                    return
                }
                if let res, res.isFinal {
                    didResume = true
                    let text = exportSRT
                        ? buildSRT(from: res.bestTranscription)
                        : res.bestTranscription.formattedString
                    cont.resume(returning: text)
                }
            }
        }

        let ext = exportSRT ? "srt" : "txt"
        let outURL = uniqueSiblingURL(for: sourceURL, suffix: "_transcript", ext: ext)
        try Data(outputString.utf8).write(to: outURL, options: .atomic)
        return outURL
    }

    private static func buildSRT(from transcription: SFTranscription) -> String {
        let segments = transcription.segments
        guard !segments.isEmpty else { return transcription.formattedString }
        var lines: [String] = []
        var chunk: [SFTranscriptionSegment] = []
        var cueIndex = 1

        func flushChunk() {
            guard let first = chunk.first, let last = chunk.last else { return }
            let startStr = formatSRTTime(first.timestamp)
            let endStr = formatSRTTime(last.timestamp + max(0.4, last.duration))
            let text = chunk.map(\.substring).joined(separator: " ")
            lines.append("\(cueIndex)\n\(startStr) --> \(endStr)\n\(text)\n")
            cueIndex += 1
            chunk.removeAll()
        }

        for seg in segments {
            chunk.append(seg)
            let span = (seg.timestamp + seg.duration) - (chunk.first?.timestamp ?? seg.timestamp)
            if chunk.count >= 8 || span >= 4.0 {
                flushChunk()
            }
        }
        if !chunk.isEmpty { flushChunk() }
        return lines.joined(separator: "\n")
    }

    private static func formatSRTTime(_ seconds: TimeInterval) -> String {
        let ms = Int((seconds * 1000).rounded())
        let h = ms / 3_600_000
        let m = (ms % 3_600_000) / 60_000
        let s = (ms % 60_000) / 1000
        let remMs = ms % 1000
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, remMs)
    }

    private static func resizedBitmap(from image: NSImage, width: Int, height: Int) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func uniqueSiblingURL(for source: URL, suffix: String, ext: String) -> URL {
        let dir = source.deletingLastPathComponent()
        let stem = source.deletingPathExtension().lastPathComponent
        var candidate = dir.appendingPathComponent("\(stem)\(suffix).\(ext)")
        var idx = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = dir.appendingPathComponent("\(stem)\(suffix) (\(idx)).\(ext)")
            idx += 1
        }
        return candidate
    }
}
