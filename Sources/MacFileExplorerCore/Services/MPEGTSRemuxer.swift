import AVFoundation
import CoreMedia
import Foundation

/// Demultiplexor y remuxer nativo en Swift puro para archivos de video MPEG Transport Stream (`.ts`, `.m2ts`, `.mts`)
/// hacia `.mp4` usando `AVAssetWriter` + `CoreMedia`, sin depender de `ffmpeg` ni herramientas externas.
///
/// Soporta:
/// - Paquetes MPEG-TS estándar de 188 bytes y AVCHD/Blu-ray M2TS de 192 bytes.
/// - Detección rápida por bytes mágicos (`0x47`) para distinguir videos `.ts` de archivos de código TypeScript `.ts`.
/// - Video H.264 (AVC) y H.265 (HEVC) en formato Annex-B → AVCC/HVCC sin recodificar (remux sin pérdida).
/// - Audio AAC (ADTS) sin recodificar.
public enum MPEGTSRemuxer {

    public enum RemuxError: LocalizedError {
        case invalidTransportStream
        case noSupportedMediaTracks
        case writerFailed(String)

        public var errorDescription: String? {
            let es = LocalizationManager.currentLanguageIsSpanish()
            switch self {
            case .invalidTransportStream:
                return es
                    ? "El archivo no es un flujo de video MPEG-TS válido."
                    : "The file is not a valid MPEG-TS video stream."
            case .noSupportedMediaTracks:
                return es
                    ? "No se encontraron pistas H.264/HEVC o AAC compatibles dentro del archivo .ts."
                    : "No compatible H.264/HEVC or AAC tracks were found inside the .ts file."
            case .writerFailed(let detail):
                return es
                    ? "No se pudo escribir el archivo MP4: \(detail)"
                    : "Could not write the MP4 file: \(detail)"
            }
        }
    }

    /// Detecta en microsegundos si un archivo `.ts` es un video MPEG Transport Stream real (y no código TypeScript).
    public static func isMPEGTransportStream(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: 1024)) ?? Data()
        return detectPacketLayout(in: header) != nil
    }

    private struct PacketLayout {
        let packetSize: Int   // 188 (TS) o 192 (M2TS)
        let syncOffset: Int   // 0 (TS) o 4 (M2TS)
    }

    private static func detectPacketLayout(in data: Data) -> PacketLayout? {
        guard data.count >= 188 else { return nil }
        let bytes = [UInt8](data)

        // 1) MPEG-TS estándar: 188 bytes, sync byte 0x47 en 0, 188, 376...
        if bytes[0] == 0x47 {
            if bytes.count < 376 {
                return PacketLayout(packetSize: 188, syncOffset: 0)
            }
            var ok = true
            var checks = 0
            var pos = 0
            while pos < bytes.count && checks < 4 {
                if bytes[pos] != 0x47 { ok = false; break }
                pos += 188
                checks += 1
            }
            if ok && checks >= 2 {
                return PacketLayout(packetSize: 188, syncOffset: 0)
            }
        }

        // 2) M2TS / MTS (AVCHD / Blu-ray): 192 bytes, 4 bytes de timestamp + 0x47 en 4, 196, 388...
        if bytes.count >= 196 && bytes[4] == 0x47 {
            var ok = true
            var checks = 0
            var pos = 4
            while pos < bytes.count && checks < 4 {
                if bytes[pos] != 0x47 { ok = false; break }
                pos += 192
                checks += 1
            }
            if ok && checks >= 2 {
                return PacketLayout(packetSize: 192, syncOffset: 4)
            }
        }

        return nil
    }

    // MARK: - Modelos internos de demux

    private enum VideoCodec {
        case h264
        case hevc
    }

    private struct PESUnit {
        let streamID: UInt8
        let pts90k: Int64?
        let dts90k: Int64?
        let payload: Data
    }

    private struct VideoFrame {
        let avccData: Data
        let pts: CMTime
        let dts: CMTime
        let isKeyframe: Bool
    }

    private struct AudioFrame {
        let payload: Data
        let pts: CMTime
        let sampleRate: Double
        let channels: Int
        let profileObjectType: Int
        let sampleCount: Int
    }

    // MARK: - API Principal de Remux (.ts / .m2ts / .mts -> .mp4)

    public static func remuxToMP4(sourceURL: URL, destinationURL: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            try remuxSync(sourceURL: sourceURL, destinationURL: destinationURL)
        }.value
    }

    private static func remuxSync(sourceURL: URL, destinationURL: URL) throws {
        let fileData = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        guard let layout = detectPacketLayout(in: fileData) else {
            throw RemuxError.invalidTransportStream
        }

        let totalBytes = fileData.count
        var pmtPID: UInt16? = nil
        var videoPID: UInt16? = nil
        var videoCodec: VideoCodec? = nil
        var audioPID: UInt16? = nil
        var audioIsAAC = false

        var pesBuffers: [UInt16: Data] = [:]
        var videoPESUnits: [PESUnit] = []
        var audioPESUnits: [PESUnit] = []

        func flushPES(for pid: UInt16) {
            guard let raw = pesBuffers[pid], raw.count >= 9 else {
                pesBuffers[pid] = nil
                return
            }
            pesBuffers[pid] = nil
            guard let unit = parsePES(raw) else { return }

            if pid == videoPID {
                videoPESUnits.append(unit)
            } else if pid == audioPID {
                audioPESUnits.append(unit)
            } else if videoPID == nil && (unit.streamID >= 0xE0 && unit.streamID <= 0xEF) {
                // Fallback para archivos .ts sin PAT/PMT
                videoPID = pid
                videoCodec = detectVideoCodec(fromAnnexB: unit.payload) ?? .h264
                videoPESUnits.append(unit)
            } else if audioPID == nil && (unit.streamID >= 0xC0 && unit.streamID <= 0xDF) {
                if unit.payload.count >= 7 && unit.payload[0] == 0xFF && (unit.payload[1] & 0xF0) == 0xF0 {
                    audioPID = pid
                    audioIsAAC = true
                    audioPESUnits.append(unit)
                }
            }
        }

        // 1. Recorrer todos los paquetes TS
        fileData.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            var offset = 0
            while offset + layout.packetSize <= totalBytes {
                let pkt = base.advanced(by: offset + layout.syncOffset)
                offset += layout.packetSize

                guard pkt[0] == 0x47 else { continue }
                let pusi = (pkt[1] & 0x40) != 0
                let pid = (UInt16(pkt[1] & 0x1F) << 8) | UInt16(pkt[2])
                if pid == 0x1FFF { continue } // Null packet

                let adaptationControl = (pkt[3] >> 4) & 0x03
                let hasAdaptation = (adaptationControl & 0x02) != 0
                let hasPayload = (adaptationControl & 0x01) != 0
                guard hasPayload else { continue }

                var payloadStart = 4
                if hasAdaptation {
                    let adaptLen = Int(pkt[4])
                    payloadStart = 5 + adaptLen
                }
                guard payloadStart < 188 else { continue }
                let payloadLen = 188 - payloadStart
                let payloadPtr = pkt.advanced(by: payloadStart)

                // PAT (PID 0)
                if pid == 0x0000 && pusi {
                    let pointerField = Int(payloadPtr[0])
                    let secStart = 1 + pointerField
                    if secStart + 12 <= payloadLen {
                        let sec = payloadPtr.advanced(by: secStart)
                        if sec[0] == 0x00 { // table_id == PAT
                            let sectionLen = (Int(sec[1] & 0x0F) << 8) | Int(sec[2])
                            let entriesEnd = min(payloadLen - secStart, 3 + sectionLen - 4)
                            var p = 8
                            while p + 4 <= entriesEnd {
                                let progNum = (UInt16(sec[p]) << 8) | UInt16(sec[p + 1])
                                let mapPID = (UInt16(sec[p + 2] & 0x1F) << 8) | UInt16(sec[p + 3])
                                if progNum != 0 && pmtPID == nil {
                                    pmtPID = mapPID
                                    break
                                }
                                p += 4
                            }
                        }
                    }
                    continue
                }

                // PMT
                if let targetPMT = pmtPID, pid == targetPMT, pusi {
                    let pointerField = Int(payloadPtr[0])
                    let secStart = 1 + pointerField
                    if secStart + 12 <= payloadLen {
                        let sec = payloadPtr.advanced(by: secStart)
                        if sec[0] == 0x02 { // table_id == PMT
                            let sectionLen = (Int(sec[1] & 0x0F) << 8) | Int(sec[2])
                            let progInfoLen = (Int(sec[10] & 0x0F) << 8) | Int(sec[11])
                            let entriesEnd = min(payloadLen - secStart, 3 + sectionLen - 4)
                            var p = 12 + progInfoLen
                            while p + 5 <= entriesEnd {
                                let streamType = sec[p]
                                let elemPID = (UInt16(sec[p + 1] & 0x1F) << 8) | UInt16(sec[p + 2])
                                let esInfoLen = (Int(sec[p + 3] & 0x0F) << 8) | Int(sec[p + 4])
                                if streamType == 0x1B && videoPID == nil {
                                    videoPID = elemPID
                                    videoCodec = .h264
                                } else if streamType == 0x24 && videoPID == nil {
                                    videoPID = elemPID
                                    videoCodec = .hevc
                                } else if streamType == 0x0F && audioPID == nil {
                                    audioPID = elemPID
                                    audioIsAAC = true
                                }
                                p += 5 + esInfoLen
                            }
                        }
                    }
                    continue
                }

                // PES streams (video / audio)
                let isKnownMedia = (pid == videoPID || pid == audioPID)
                let allowHeuristic = (videoPID == nil || audioPID == nil)
                guard isKnownMedia || allowHeuristic else { continue }

                if pusi {
                    flushPES(for: pid)
                    if payloadLen >= 6 && payloadPtr[0] == 0x00 && payloadPtr[1] == 0x00 && payloadPtr[2] == 0x01 {
                        let sid = payloadPtr[3]
                        let isAV = (sid >= 0xC0 && sid <= 0xEF)
                        if isKnownMedia || isAV {
                            pesBuffers[pid] = Data(bytes: payloadPtr, count: payloadLen)
                        }
                    }
                } else if pesBuffers[pid] != nil {
                    pesBuffers[pid]?.append(payloadPtr, count: payloadLen)
                }
            }
        }

        // Volcar los últimos PES acumulados
        for pid in Array(pesBuffers.keys) {
            flushPES(for: pid)
        }

        // 2. Normalizar timestamps base (mínimo DTS/PTS = 0)
        var minTS90k: Int64? = nil
        for u in videoPESUnits {
            if let ts = u.dts90k ?? u.pts90k {
                minTS90k = minTS90k.map { min($0, ts) } ?? ts
            }
        }
        for u in audioPESUnits {
            if let ts = u.pts90k {
                minTS90k = minTS90k.map { min($0, ts) } ?? ts
            }
        }
        let baseTS90k = minTS90k ?? 0

        // 3. Extraer parameter sets y frames de video
        var h264SPS: Data? = nil
        var h264PPS: Data? = nil
        var hevcVPS: Data? = nil
        var hevcSPS: Data? = nil
        var hevcPPS: Data? = nil
        var videoFrames: [VideoFrame] = []
        let resolvedVideoCodec = videoCodec ?? .h264

        for (idx, unit) in videoPESUnits.enumerated() {
            let nalus = splitAnnexBNALUs(unit.payload)
            var frameAVCC = Data()
            var isKey = false

            for nalu in nalus {
                guard !nalu.isEmpty else { continue }
                switch resolvedVideoCodec {
                case .h264:
                    let naluType = nalu[0] & 0x1F
                    if naluType == 7 {
                        if h264SPS == nil { h264SPS = nalu }
                        continue
                    } else if naluType == 8 {
                        if h264PPS == nil { h264PPS = nalu }
                        continue
                    } else if naluType == 9 { // AUD
                        continue
                    } else if naluType == 5 {
                        isKey = true
                    }
                case .hevc:
                    let naluType = (nalu[0] >> 1) & 0x3F
                    if naluType == 32 {
                        if hevcVPS == nil { hevcVPS = nalu }
                        continue
                    } else if naluType == 33 {
                        if hevcSPS == nil { hevcSPS = nalu }
                        continue
                    } else if naluType == 34 {
                        if hevcPPS == nil { hevcPPS = nalu }
                        continue
                    } else if naluType == 35 { // AUD
                        continue
                    } else if (naluType >= 16 && naluType <= 21) {
                        isKey = true
                    }
                }

                var lenBE = UInt32(nalu.count).bigEndian
                withUnsafeBytes(of: &lenBE) { frameAVCC.append(contentsOf: $0) }
                frameAVCC.append(nalu)
            }

            guard !frameAVCC.isEmpty else { continue }
            let fallbackTS = Int64(idx) * 3000 // ~30 fps si faltara PTS
            let rawPTS = unit.pts90k ?? unit.dts90k ?? (baseTS90k + fallbackTS)
            let rawDTS = unit.dts90k ?? rawPTS
            let pts = CMTime(value: max(0, rawPTS - baseTS90k), timescale: 90_000)
            let dts = CMTime(value: max(0, rawDTS - baseTS90k), timescale: 90_000)
            videoFrames.append(VideoFrame(avccData: frameAVCC, pts: pts, dts: dts, isKeyframe: isKey))
        }

        var videoFormatDesc: CMVideoFormatDescription? = nil
        if !videoFrames.isEmpty {
            switch resolvedVideoCodec {
            case .h264:
                if let sps = h264SPS, let pps = h264PPS {
                    videoFormatDesc = makeH264FormatDescription(sps: sps, pps: pps)
                }
            case .hevc:
                if let vps = hevcVPS, let sps = hevcSPS, let pps = hevcPPS {
                    videoFormatDesc = makeHEVCFormatDescription(vps: vps, sps: sps, pps: pps)
                }
            }
        }

        // 4. Extraer frames de audio AAC ADTS
        var audioFrames: [AudioFrame] = []
        if audioIsAAC {
            for unit in audioPESUnits {
                let rawPTS = unit.pts90k ?? baseTS90k
                let unitStartSec = Double(max(0, rawPTS - baseTS90k)) / 90_000.0
                let parsed = parseADTSFrames(from: unit.payload, startSeconds: unitStartSec)
                audioFrames.append(contentsOf: parsed)
            }
        }

        var audioFormatDesc: CMAudioFormatDescription? = nil
        if let firstAudio = audioFrames.first {
            audioFormatDesc = makeAACFormatDescription(
                sampleRate: firstAudio.sampleRate,
                channels: firstAudio.channels,
                objectType: firstAudio.profileObjectType
            )
        }

        guard videoFormatDesc != nil || audioFormatDesc != nil else {
            throw RemuxError.noSupportedMediaTracks
        }

        // 5. Escribir el MP4 final con AVAssetWriter (paso directo sin recodificar)
        try? FileManager.default.removeItem(at: destinationURL)
        let writer = try AVAssetWriter(outputURL: destinationURL, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true

        var videoInput: AVAssetWriterInput? = nil
        if let vDesc = videoFormatDesc {
            let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: vDesc)
            vIn.expectsMediaDataInRealTime = false
            if writer.canAdd(vIn) {
                writer.add(vIn)
                videoInput = vIn
            }
        }

        var audioInput: AVAssetWriterInput? = nil
        if let aDesc = audioFormatDesc {
            let aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: aDesc)
            aIn.expectsMediaDataInRealTime = false
            if writer.canAdd(aIn) {
                writer.add(aIn)
                audioInput = aIn
            }
        }

        guard writer.startWriting() else {
            throw RemuxError.writerFailed(writer.error?.localizedDescription ?? "startWriting failed")
        }
        writer.startSession(atSourceTime: .zero)

        // Ordenar frames de video por DTS creciente para cumplir estrictamente con MP4
        let sortedVideo = videoFrames.sorted { $0.dts < $1.dts }
        if let vIn = videoInput, let vDesc = videoFormatDesc {
            var lastDTS = CMTime(value: -1, timescale: 90_000)
            for i in 0..<sortedVideo.count {
                let frame = sortedVideo[i]
                var dts = frame.dts
                if dts <= lastDTS {
                    dts = CMTimeAdd(lastDTS, CMTime(value: 1, timescale: 90_000))
                }
                lastDTS = dts
                let pts = frame.pts < dts ? dts : frame.pts
                let dur: CMTime
                if i + 1 < sortedVideo.count {
                    let delta = CMTimeSubtract(sortedVideo[i + 1].dts, dts)
                    dur = delta > .zero ? delta : CMTime(value: 3000, timescale: 90_000)
                } else {
                    dur = CMTime(value: 3000, timescale: 90_000)
                }
                if let sampleBuf = makeSampleBuffer(
                    data: frame.avccData,
                    formatDescription: vDesc,
                    pts: pts,
                    dts: dts,
                    duration: dur,
                    isKeyframe: frame.isKeyframe
                ) {
                    while !vIn.isReadyForMoreMediaData && writer.status == .writing {
                        Thread.sleep(forTimeInterval: 0.002)
                    }
                    if writer.status == .writing {
                        vIn.append(sampleBuf)
                    }
                }
            }
            vIn.markAsFinished()
        }

        if let aIn = audioInput, let aDesc = audioFormatDesc {
            var lastAudioPTS = CMTime(value: -1, timescale: 90_000)
            for frame in audioFrames {
                var pts = frame.pts
                if pts <= lastAudioPTS {
                    let step = CMTime(value: Int64(frame.sampleCount), timescale: CMTimeScale(frame.sampleRate))
                    pts = CMTimeAdd(lastAudioPTS, step)
                }
                lastAudioPTS = pts
                let dur = CMTime(value: Int64(frame.sampleCount), timescale: CMTimeScale(frame.sampleRate))
                if let sampleBuf = makeSampleBuffer(
                    data: frame.payload,
                    formatDescription: aDesc,
                    pts: pts,
                    dts: .invalid,
                    duration: dur,
                    isKeyframe: true
                ) {
                    while !aIn.isReadyForMoreMediaData && writer.status == .writing {
                        Thread.sleep(forTimeInterval: 0.002)
                    }
                    if writer.status == .writing {
                        aIn.append(sampleBuf)
                    }
                }
            }
            aIn.markAsFinished()
        }

        let finishSema = DispatchSemaphore(value: 0)
        writer.finishWriting {
            finishSema.signal()
        }
        finishSema.wait()

        if writer.status != .completed {
            try? FileManager.default.removeItem(at: destinationURL)
            throw RemuxError.writerFailed(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)")
        }
    }

    // MARK: - Parsers PES / Annex-B / ADTS / CoreMedia

    private static func parsePES(_ data: Data) -> PESUnit? {
        guard data.count >= 9, data[0] == 0x00, data[1] == 0x00, data[2] == 0x01 else { return nil }
        let streamID = data[3]
        let ptsDtsFlags = (data[7] >> 6) & 0x03
        let headerDataLen = Int(data[8])
        let payloadStart = 9 + headerDataLen
        guard payloadStart <= data.count else { return nil }

        var pts: Int64? = nil
        var dts: Int64? = nil
        if (ptsDtsFlags == 2 || ptsDtsFlags == 3), data.count >= 14 {
            pts = decodePTS(data, at: 9)
        }
        if ptsDtsFlags == 3, data.count >= 19 {
            dts = decodePTS(data, at: 14)
        }

        let payload = data.subdata(in: payloadStart..<data.count)
        return PESUnit(streamID: streamID, pts90k: pts, dts90k: dts, payload: payload)
    }

    private static func decodePTS(_ data: Data, at offset: Int) -> Int64 {
        let b0 = Int64(data[offset])
        let b1 = Int64(data[offset + 1])
        let b2 = Int64(data[offset + 2])
        let b3 = Int64(data[offset + 3])
        let b4 = Int64(data[offset + 4])
        return ((b0 & 0x0E) << 29)
            | ((b1 & 0xFF) << 22)
            | ((b2 & 0xFE) << 14)
            | ((b3 & 0xFF) << 7)
            | ((b4 & 0xFE) >> 1)
    }

    private static func detectVideoCodec(fromAnnexB data: Data) -> VideoCodec? {
        for nalu in splitAnnexBNALUs(data) {
            guard !nalu.isEmpty else { continue }
            let h264Type = nalu[0] & 0x1F
            if h264Type == 7 || h264Type == 8 { return .h264 }
            let hevcType = (nalu[0] >> 1) & 0x3F
            if hevcType == 32 || hevcType == 33 || hevcType == 34 { return .hevc }
        }
        return nil
    }

    private static func splitAnnexBNALUs(_ data: Data) -> [Data] {
        let count = data.count
        guard count >= 4 else { return [] }
        var nalus: [Data] = []
        data.withUnsafeBytes { rawBuf in
            guard let bytes = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            var i = 0
            var currentStart: Int? = nil

            while i < count {
                var startCodeLen = 0
                if i + 3 < count && bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 0 && bytes[i + 3] == 1 {
                    startCodeLen = 4
                } else if i + 2 < count && bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 1 {
                    startCodeLen = 3
                }

                if startCodeLen > 0 {
                    if let s = currentStart, i > s {
                        nalus.append(Data(bytes: bytes.advanced(by: s), count: i - s))
                    }
                    i += startCodeLen
                    currentStart = i
                } else {
                    i += 1
                }
            }

            if let s = currentStart, count > s {
                nalus.append(Data(bytes: bytes.advanced(by: s), count: count - s))
            }
        }
        return nalus
    }

    private static let aacSampleRates: [Double] = [
        96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350
    ]

    private static func parseADTSFrames(from data: Data, startSeconds: Double) -> [AudioFrame] {
        var frames: [AudioFrame] = []
        var offset = 0
        var elapsedSamples: Double = 0
        let count = data.count

        while offset + 7 <= count {
            if data[offset] != 0xFF || (data[offset + 1] & 0xF0) != 0xF0 {
                offset += 1
                continue
            }
            let protectionAbsent = (data[offset + 1] & 0x01) != 0
            let headerLen = protectionAbsent ? 7 : 9
            let profileObjectType = Int((data[offset + 2] >> 6) & 0x03) + 1
            let srIndex = Int((data[offset + 2] >> 2) & 0x0F)
            let channels = Int(((data[offset + 2] & 0x01) << 2) | ((data[offset + 3] >> 6) & 0x03))
            let frameLength = (Int(data[offset + 3] & 0x03) << 11)
                | (Int(data[offset + 4]) << 3)
                | Int((data[offset + 5] >> 5) & 0x07)

            guard frameLength > headerLen, offset + frameLength <= count,
                  srIndex < aacSampleRates.count, channels > 0 else {
                break
            }

            let sampleRate = aacSampleRates[srIndex]
            let payload = data.subdata(in: (offset + headerLen)..<(offset + frameLength))
            let ptsSec = startSeconds + (elapsedSamples / sampleRate)
            let pts = CMTime(seconds: ptsSec, preferredTimescale: 90_000)

            frames.append(AudioFrame(
                payload: payload,
                pts: pts,
                sampleRate: sampleRate,
                channels: channels,
                profileObjectType: profileObjectType,
                sampleCount: 1024
            ))

            elapsedSamples += 1024.0
            offset += frameLength
        }

        return frames
    }

    private static func makeH264FormatDescription(sps: Data, pps: Data) -> CMVideoFormatDescription? {
        var formatDesc: CMFormatDescription? = nil
        let status: OSStatus = sps.withUnsafeBytes { spsBuf in
            pps.withUnsafeBytes { ppsBuf in
                guard let spsPtr = spsBuf.bindMemory(to: UInt8.self).baseAddress,
                      let ppsPtr = ppsBuf.bindMemory(to: UInt8.self).baseAddress else {
                    return -1
                }
                let pointers: [UnsafePointer<UInt8>] = [spsPtr, ppsPtr]
                let sizes: [Int] = [sps.count, pps.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: 2,
                    parameterSetPointers: pointers,
                    parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &formatDesc
                )
            }
        }
        return status == noErr ? formatDesc : nil
    }

    private static func makeHEVCFormatDescription(vps: Data, sps: Data, pps: Data) -> CMVideoFormatDescription? {
        var formatDesc: CMFormatDescription? = nil
        let status: OSStatus = vps.withUnsafeBytes { vpsBuf in
            sps.withUnsafeBytes { spsBuf in
                pps.withUnsafeBytes { ppsBuf in
                    guard let vpsPtr = vpsBuf.bindMemory(to: UInt8.self).baseAddress,
                          let spsPtr = spsBuf.bindMemory(to: UInt8.self).baseAddress,
                          let ppsPtr = ppsBuf.bindMemory(to: UInt8.self).baseAddress else {
                        return -1
                    }
                    let pointers: [UnsafePointer<UInt8>] = [vpsPtr, spsPtr, ppsPtr]
                    let sizes: [Int] = [vps.count, sps.count, pps.count]
                    return CMVideoFormatDescriptionCreateFromHEVCParameterSets(
                        allocator: kCFAllocatorDefault,
                        parameterSetCount: 3,
                        parameterSetPointers: pointers,
                        parameterSetSizes: sizes,
                        nalUnitHeaderLength: 4,
                        extensions: nil,
                        formatDescriptionOut: &formatDesc
                    )
                }
            }
        }
        return status == noErr ? formatDesc : nil
    }

    private static func makeAACFormatDescription(sampleRate: Double, channels: Int, objectType: Int) -> CMAudioFormatDescription? {
        var asbd = AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatMPEG4AAC,
            mFormatFlags: UInt32(objectType),
            mBytesPerPacket: 0,
            mFramesPerPacket: 1024,
            mBytesPerFrame: 0,
            mChannelsPerFrame: UInt32(channels),
            mBitsPerChannel: 0,
            mReserved: 0
        )
        var formatDesc: CMAudioFormatDescription? = nil
        let status = CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: &asbd,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &formatDesc
        )
        return status == noErr ? formatDesc : nil
    }

    private static func makeSampleBuffer(
        data: Data,
        formatDescription: CMFormatDescription,
        pts: CMTime,
        dts: CMTime,
        duration: CMTime,
        isKeyframe: Bool
    ) -> CMSampleBuffer? {
        var blockBuffer: CMBlockBuffer? = nil
        let length = data.count
        let createStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: length,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: length,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard createStatus == kCMBlockBufferNoErr, let block = blockBuffer else { return nil }

        let copyStatus = data.withUnsafeBytes { rawBuf -> OSStatus in
            guard let base = rawBuf.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: block,
                offsetIntoDestination: 0,
                dataLength: length
            )
        }
        guard copyStatus == kCMBlockBufferNoErr else { return nil }

        var timing = CMSampleTimingInfo(
            duration: duration,
            presentationTimeStamp: pts,
            decodeTimeStamp: dts
        )
        var sampleSize = length
        var sampleBuffer: CMSampleBuffer? = nil
        let sbStatus = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: formatDescription,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSize,
            sampleBufferOut: &sampleBuffer
        )
        guard sbStatus == noErr, let sb = sampleBuffer else { return nil }

        if !isKeyframe, let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_NotSync).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }
        return sb
    }
}
