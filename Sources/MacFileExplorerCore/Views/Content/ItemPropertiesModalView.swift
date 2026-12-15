@preconcurrency import AVFoundation
import ImageIO
import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Metadatos EXIF y multimedia extraídos para imágenes y videos.
public struct MediaMetadataInfo: Sendable, Equatable {
    public var resolution: String?
    public var dpi: String?
    public var colorSpace: String?
    public var camera: String?
    public var lens: String?
    public var focalLength: String?
    public var aperture: String?
    public var shutterSpeed: String?
    public var iso: String?
    public var captureDate: String?
    public var duration: String?
    public var frameRate: String?
    public var audioInfo: String?

    public var isEmpty: Bool {
        resolution == nil && dpi == nil && colorSpace == nil && camera == nil
            && lens == nil && focalLength == nil && aperture == nil
            && shutterSpeed == nil && iso == nil && captureDate == nil
            && duration == nil && frameRate == nil && audioInfo == nil
    }
}

/// Metadatos instantáneos de un disco o volumen montado en macOS (sin recorrido recursivo lento).
public struct VolumeMetadataInfo: Sendable, Equatable {
    public var volumeName: String = ""
    public var formatDescription: String = ""
    public var totalCapacityBytes: Int64 = 0
    public var availableBytes: Int64 = 0
    public var purgeableBytes: Int64 = 0
    public var usedBytes: Int64 = 0
    public var mountPoint: String = "/"
    public var devicePath: String = ""
    public var isInternal: Bool = true
    public var isRemovable: Bool = false
    public var isEjectable: Bool = false
    public var isReadOnly: Bool = false
    public var isRootFileSystem: Bool = false
    public var isLocal: Bool = true

    public var usedRatio: Double {
        guard totalCapacityBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalCapacityBytes)))
    }

    public var purgeableRatio: Double {
        guard totalCapacityBytes > 0, purgeableBytes > 0 else { return 0 }
        return min(max(0.0, 1.0 - usedRatio), Double(purgeableBytes) / Double(totalCapacityBytes))
    }
}

/// Estadísticas detalladas calculadas en segundo plano para el diálogo de "Propiedades" (estilo Windows 11 Explorer).
public struct DetailedItemMetadata: Sendable {
    public var logicalBytes: Int64 = 0
    public var allocatedBytes: Int64 = 0
    public var fileCount: Int = 0
    public var folderCount: Int = 0
    public var isScanningFolder: Bool = false
    public var lastAccessDate: Date? = nil
    public var isReadable: Bool = true
    public var isWritable: Bool = true
    public var isExecutable: Bool = false
    public var posixPermissionsOctal: String = ""
    public var ownerName: String = ""
    public var media: MediaMetadataInfo = MediaMetadataInfo()
    public var volume: VolumeMetadataInfo? = nil
}

/// Modal "Propiedades / Properties" estilo Windows 11 Explorer con estética nativa de macOS.
public struct ItemPropertiesModalView: View {
    public let item: FileItem
    @Environment(\.dismiss) private var dismiss

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(item: FileItem) {
        self.item = item
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Barra superior estilo pestaña "General" de Propiedades de Windows 11
            headerBar

            Divider()

            ItemPropertiesContentView(item: item)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            // Pie del modal con botón Aceptar / Cerrar
            footerBar
        }
        .frame(width: 440, height: item.isDirectory ? 560 : 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Barra Superior y Pie del Modal

    private var headerBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Text(loc.text(
                es: "Propiedades de \(item.name)",
                en: "\(item.name) Properties"
            ))
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .truncationMode(.middle)

            Spacer()

            // Píldora de pestaña "General" estilo Windows 11
            Text("General")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                )
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .background(.bar)
    }

    private var footerBar: some View {
        HStack {
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Label(loc.text(es: "Mostrar en Finder", en: "Show in Finder"), systemImage: "macwindow")
                    .font(.system(size: 12))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            Spacer()

            Button(loc.text(es: "Aceptar", en: "OK")) {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))
    }
}

/// Contenido reutilizable de "Propiedades" (identidad, tipo, ubicación, tamaño recursivo, fechas, atributos y permisos).
/// Usado tanto en `ItemPropertiesModalView` como dentro de Quick Look (`Espacio`) al previsualizar carpetas.
public struct ItemPropertiesContentView: View {
    public let item: FileItem
    public var horizontalPadding: CGFloat = 22
    public var verticalPadding: CGFloat = 16

    @ViewState private var metadata = DetailedItemMetadata()
    @ViewState private var previewThumbnail: NSImage? = nil
    @ViewState private var copiedPathFeedback: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(item: FileItem, horizontalPadding: CGFloat = 22, verticalPadding: CGFloat = 16) {
        self.item = item
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Identidad del archivo, carpeta o disco (Icono/Miniatura + Nombre)
                identitySection

                Divider()

                if let vol = metadata.volume {
                    // Vista instantánea de Propiedades de Disco / Volumen (estilo macOS Storage + Windows Drive Properties)
                    volumeStorageSection(vol)

                    Divider()

                    volumeDetailsSection(vol)

                    Divider()

                    timestampsSection

                    Divider()

                    attributesSection
                } else {
                    // 2. Tipo de archivo y "Se abre con"
                    typeAndAppSection

                    Divider()

                    // 3. Ubicación, Tamaño, Tamaño en disco y Conteo (para carpetas)
                    locationAndSizeSection

                    Divider()

                    // 4. Fechas (Creado, Modificado, Último acceso)
                    timestampsSection

                    Divider()

                    // 5. Atributos y Permisos (Solo lectura, Oculto, Permisos POSIX)
                    attributesSection

                    if !metadata.media.isEmpty {
                        Divider()
                        mediaMetadataSection
                    }
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
        }
        .task(id: item.id) {
            previewThumbnail = nil
            // Cargar miniatura si es imagen/multimedia
            if ThumbnailCacheService.shared.supportsThumbnail(for: item) {
                previewThumbnail = await ThumbnailCacheService.shared.thumbnail(for: item, maxPixelSize: 160)
            }
            // Calcular metadatos extendidos y tamaño recursivo si es carpeta
            await inspectItemMetadata()
            await inspectMediaMetadata()
        }
    }

    @ViewBuilder
    private var mediaMetadataSection: some View {
        let m = metadata.media
        VStack(alignment: .leading, spacing: 8) {
            Text(loc.text(es: "Metadatos EXIF y Multimedia", en: "EXIF & Media Metadata"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            if let resolution = m.resolution {
                propertyRow(label: loc.text(es: "Resolución:", en: "Resolution:"), value: resolution)
            }
            if let dpi = m.dpi {
                propertyRow(label: loc.text(es: "PPP (DPI):", en: "DPI:"), value: dpi)
            }
            if let colorSpace = m.colorSpace {
                propertyRow(label: loc.text(es: "Espacio de color:", en: "Color space:"), value: colorSpace)
            }
            if let duration = m.duration {
                propertyRow(label: loc.text(es: "Duración:", en: "Duration:"), value: duration)
            }
            if let frameRate = m.frameRate {
                propertyRow(label: loc.text(es: "Cuadros/seg:", en: "Frame rate:"), value: frameRate)
            }
            if let audioInfo = m.audioInfo {
                propertyRow(label: loc.text(es: "Audio:", en: "Audio:"), value: audioInfo)
            }
            if let camera = m.camera {
                propertyRow(label: loc.text(es: "Cámara:", en: "Camera:"), value: camera)
            }
            if let lens = m.lens {
                propertyRow(label: loc.text(es: "Lente:", en: "Lens:"), value: lens)
            }
            if let focalLength = m.focalLength {
                propertyRow(label: loc.text(es: "Distancia focal:", en: "Focal length:"), value: focalLength)
            }
            if let aperture = m.aperture {
                propertyRow(label: loc.text(es: "Apertura:", en: "Aperture:"), value: aperture)
            }
            if let shutterSpeed = m.shutterSpeed {
                propertyRow(label: loc.text(es: "Velocidad:", en: "Shutter speed:"), value: shutterSpeed)
            }
            if let iso = m.iso {
                propertyRow(label: "ISO:", value: iso)
            }
            if let captureDate = m.captureDate {
                propertyRow(label: loc.text(es: "Fecha captura:", en: "Capture date:"), value: captureDate)
            }
        }
    }

    private func inspectMediaMetadata() async {
        let url = item.url
        if QuickActionsService.isImageURL(url) {
            let extracted = await Task.detached(priority: .utility) { () -> MediaMetadataInfo in
                var info = MediaMetadataInfo()
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
                    return info
                }
                if let w = props[kCGImagePropertyPixelWidth] as? Int,
                   let h = props[kCGImagePropertyPixelHeight] as? Int {
                    info.resolution = "\(w) × \(h) px"
                }
                if let dpiW = props[kCGImagePropertyDPIWidth] as? Double {
                    info.dpi = "\(Int(dpiW.rounded())) PPP"
                }
                if let colorModel = props[kCGImagePropertyColorModel] as? String {
                    info.colorSpace = colorModel
                }
                if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                    let make = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let combined = [make, model].filter { !$0.isEmpty }.joined(separator: " ")
                    if !combined.isEmpty {
                        info.camera = combined
                    }
                }
                if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                    if let lensModel = exif[kCGImagePropertyExifLensModel] as? String, !lensModel.isEmpty {
                        info.lens = lensModel
                    }
                    if let focal = exif[kCGImagePropertyExifFocalLength] as? Double {
                        info.focalLength = String(format: "%.1f mm", focal)
                    }
                    if let fNumber = exif[kCGImagePropertyExifFNumber] as? Double {
                        info.aperture = String(format: "f/%.1f", fNumber)
                    }
                    if let exp = exif[kCGImagePropertyExifExposureTime] as? Double, exp > 0 {
                        if exp < 1.0 {
                            info.shutterSpeed = "1/\(Int((1.0 / exp).rounded())) s"
                        } else {
                            info.shutterSpeed = String(format: "%.1f s", exp)
                        }
                    }
                    if let isoArray = exif[kCGImagePropertyExifISOSpeedRatings] as? [Int], let firstISO = isoArray.first {
                        info.iso = "\(firstISO)"
                    }
                    if let dateStr = exif[kCGImagePropertyExifDateTimeOriginal] as? String, !dateStr.isEmpty {
                        info.captureDate = dateStr
                    }
                }
                return info
            }.value
            metadata.media = extracted
        } else if QuickActionsService.isVideoURL(url) {
            let asset = AVURLAsset(url: url)
            var info = MediaMetadataInfo()
            if let cmDuration = try? await asset.load(.duration) {
                let totalSecs = max(0, CMTimeGetSeconds(cmDuration))
                let mins = Int(totalSecs) / 60
                let secs = Int(totalSecs) % 60
                info.duration = String(format: "%02d:%02d", mins, secs)
            }
            if let videoTrack = try? await asset.loadTracks(withMediaType: .video).first {
                if let naturalSize = try? await videoTrack.load(.naturalSize),
                   let transform = try? await videoTrack.load(.preferredTransform) {
                    let transformed = naturalSize.applying(transform)
                    let w = Int(abs(transformed.width).rounded())
                    let h = Int(abs(transformed.height).rounded())
                    if w > 0 && h > 0 {
                        info.resolution = "\(w) × \(h) px"
                    }
                }
                if let fps = try? await videoTrack.load(.nominalFrameRate), fps > 0 {
                    info.frameRate = String(format: "%.2f fps", fps)
                }
            }
            if let audioTracks = try? await asset.loadTracks(withMediaType: .audio) {
                let loc = LocalizationManager.shared
                if audioTracks.isEmpty {
                    info.audioInfo = loc.text(es: "Sin audio", en: "No audio")
                } else {
                    info.audioInfo = audioTracks.count == 1
                        ? loc.text(es: "1 pista", en: "1 track")
                        : loc.text(es: "\(audioTracks.count) pistas", en: "\(audioTracks.count) tracks")
                }
            }
            metadata.media = info
        }
    }

    // MARK: - Secciones de la Vista

    private var identitySection: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                    .frame(width: 58, height: 58)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7)
                    )

                if let thumb = previewThumbnail {
                    Image(nsImage: thumb)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxWidth: 48, maxHeight: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                } else {
                    Image(nsImage: FileIconProvider.shared.icon(for: item, size: 44))
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(metadata.volume?.volumeName.isEmpty == false ? (metadata.volume?.volumeName ?? item.name) : item.name)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .lineLimit(2)

                Text(identitySubtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    private var identitySubtitle: String {
        if let vol = metadata.volume {
            let typeLabel = volumeTypeLabel(for: vol)
            if !vol.formatDescription.isEmpty {
                return "\(typeLabel) · \(vol.formatDescription)"
            }
            return typeLabel
        }
        return loc.localizedKindDescription(for: item)
    }

    private func volumeTypeLabel(for vol: VolumeMetadataInfo) -> String {
        if !vol.isLocal {
            return loc.text(es: "Volumen de red", en: "Network Volume")
        }
        if vol.isRootFileSystem || (vol.isInternal && !vol.isEjectable && !vol.isRemovable) {
            return loc.text(es: "Disco local", en: "Local Disk")
        }
        if vol.isRemovable {
            return loc.text(es: "Unidad externa", en: "External Drive")
        }
        if vol.isEjectable {
            return loc.text(es: "Volumen extraíble / Imagen de disco", en: "Ejectable Volume / Disk Image")
        }
        return loc.text(es: "Volumen local", en: "Local Volume")
    }

    private func volumeBarColor(for ratio: Double) -> Color {
        if ratio >= 0.90 { return Color.red }
        if ratio >= 0.78 { return Color.orange }
        return Color.accentColor
    }

    @ViewBuilder
    private func volumeStorageSection(_ vol: VolumeMetadataInfo) -> some View {
        let usedPercent = Int((vol.usedRatio * 100.0).rounded())
        let barColor = volumeBarColor(for: vol.usedRatio)

        VStack(alignment: .leading, spacing: 11) {
            // Encabezado + porcentaje usado
            HStack(alignment: .firstTextBaseline) {
                Text(loc.text(es: "Almacenamiento del disco", en: "Disk Storage"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Text(loc.text(es: "\(usedPercent)% en uso", en: "\(usedPercent)% used"))
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(barColor)
            }

            // Barra visual estilo macOS Almacenamiento / Windows Propiedades de disco
            GeometryReader { geo in
                let totalW = max(1, geo.size.width)
                let usedW = max(vol.usedRatio > 0 ? 4 : 0, totalW * vol.usedRatio)
                let purgeW = totalW * vol.purgeableRatio

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.09))

                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(barColor.gradient)
                            .frame(width: usedW)

                        if purgeW > 1.5 {
                            Rectangle()
                                .fill(Color.secondary.opacity(0.32))
                                .frame(width: min(purgeW, max(0, totalW - usedW)))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            .frame(height: 14)

            // Leyenda compacta estilo macOS
            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Circle().fill(barColor).frame(width: 8, height: 8)
                    Text(loc.text(es: "Usado: \(formattedShortBytes(vol.usedBytes))", en: "Used: \(formattedShortBytes(vol.usedBytes))"))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.primary)
                }

                if vol.purgeableBytes > 100_000_000 {
                    HStack(spacing: 5) {
                        Circle().fill(Color.secondary.opacity(0.45)).frame(width: 8, height: 8)
                        Text(loc.text(es: "Purgable: \(formattedShortBytes(vol.purgeableBytes))", en: "Purgeable: \(formattedShortBytes(vol.purgeableBytes))"))
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                HStack(spacing: 5) {
                    Circle().fill(Color.primary.opacity(0.14)).frame(width: 8, height: 8)
                    Text(loc.text(es: "Libre: \(formattedShortBytes(vol.availableBytes))", en: "Free: \(formattedShortBytes(vol.availableBytes))"))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Divider().opacity(0.5)

            // Filas detalladas idénticas a Obtener información de macOS + Propiedades de disco
            propertyRow(
                label: loc.text(es: "Capacidad:", en: "Capacity:"),
                value: formattedBytesWithExactCount(vol.totalCapacityBytes),
                monospaced: true
            )

            propertyRow(
                label: loc.text(es: "Espacio usado:", en: "Used space:"),
                value: formattedBytesWithExactCount(vol.usedBytes),
                monospaced: true
            )

            propertyRow(
                label: loc.text(es: "Disponible:", en: "Available:"),
                value: vol.purgeableBytes > 100_000_000
                    ? "\(formattedBytesWithExactCount(vol.availableBytes)) (\(formattedShortBytes(vol.purgeableBytes)) \(loc.text(es: "purgable", en: "purgeable")))"
                    : formattedBytesWithExactCount(vol.availableBytes),
                monospaced: true
            )

            if vol.isRootFileSystem {
                HStack {
                    Spacer()
                    Button {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label(
                            loc.text(es: "Abrir Almacenamiento de macOS…", en: "Open macOS Storage Settings…"),
                            systemImage: "internaldrive"
                        )
                        .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func volumeDetailsSection(_ vol: VolumeMetadataInfo) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            propertyRow(
                label: loc.text(es: "Tipo:", en: "Type:"),
                value: volumeTypeLabel(for: vol)
            )

            if !vol.formatDescription.isEmpty {
                propertyRow(
                    label: loc.text(es: "Sistema de archivos:", en: "File system:"),
                    value: vol.formatDescription
                )
            }

            HStack(alignment: .top, spacing: 8) {
                Text(loc.text(es: "Punto de montaje:", en: "Mount point:"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 118, alignment: .leading)

                Text(vol.mountPoint)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(vol.mountPoint, forType: .string)
                    copiedPathFeedback = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copiedPathFeedback = false
                    }
                } label: {
                    Image(systemName: copiedPathFeedback ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(copiedPathFeedback ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Copiar ruta de montaje", en: "Copy mount path"))
            }

            if !vol.devicePath.isEmpty {
                propertyRow(
                    label: loc.text(es: "Dispositivo:", en: "Device:"),
                    value: vol.devicePath,
                    monospaced: true
                )
            }
        }
    }

    private func formattedShortBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 KB" }
        return bytes.formatted(
            .byteCount(
                style: .file,
                allowedUnits: [.kb, .mb, .gb, .tb],
                spellsOutZero: false,
                includesActualByteCount: false
            )
        )
    }

    private var typeAndAppSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            propertyRow(
                label: loc.text(es: "Tipo:", en: "Type of file:"),
                value: formattedTypeDescription
            )

            if !item.isNavigableFolder, let defaultAppURL = NSWorkspace.shared.urlForApplication(toOpen: item.url) {
                HStack(alignment: .center, spacing: 8) {
                    Text(loc.text(es: "Se abre con:", en: "Opens with:"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 118, alignment: .leading)

                    HStack(spacing: 6) {
                        Image(nsImage: appIcon(for: defaultAppURL))
                            .resizable()
                            .frame(width: 16, height: 16)

                        Text(appDisplayName(for: defaultAppURL))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                    }

                    Spacer()
                }
            }
        }
    }

    private var locationAndSizeSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Text(loc.text(es: "Ubicación:", en: "Location:"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 118, alignment: .leading)

                Text(parentDirectoryPath)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(item.url.path(percentEncoded: false), forType: .string)
                    copiedPathFeedback = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copiedPathFeedback = false
                    }
                } label: {
                    Image(systemName: copiedPathFeedback ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(copiedPathFeedback ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Copiar ruta completa", en: "Copy full path"))
            }

            HStack(alignment: .center, spacing: 8) {
                Text(loc.text(es: "Tamaño:", en: "Size:"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 118, alignment: .leading)

                HStack(spacing: 6) {
                    Text(formattedBytesWithExactCount(metadata.logicalBytes))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)

                    if metadata.isScanningFolder {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.65)
                    }
                }

                Spacer()
            }

            propertyRow(
                label: loc.text(es: "Tamaño en disco:", en: "Size on disk:"),
                value: formattedBytesWithExactCount(metadata.allocatedBytes),
                monospaced: true
            )

            if item.isDirectory {
                propertyRow(
                    label: loc.text(es: "Contiene:", en: "Contains:"),
                    value: loc.text(
                        es: "\(metadata.fileCount.formatted()) Archivos, \(metadata.folderCount.formatted()) Carpetas",
                        en: "\(metadata.fileCount.formatted()) Files, \(metadata.folderCount.formatted()) Folders"
                    ),
                    monospaced: true
                )
            }
        }
    }

    private var timestampsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            propertyRow(
                label: loc.text(es: "Creado:", en: "Created:"),
                value: formatFullDate(item.creationDate)
            )

            propertyRow(
                label: loc.text(es: "Modificado:", en: "Modified:"),
                value: formatFullDate(item.modificationDate)
            )

            propertyRow(
                label: loc.text(es: "Último acceso:", en: "Accessed:"),
                value: formatFullDate(metadata.lastAccessDate ?? item.modificationDate)
            )
        }
    }

    private var attributesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(loc.text(es: "Atributos:", en: "Attributes:"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 118, alignment: .leading)

                HStack(spacing: 14) {
                    attributeBadge(
                        title: loc.text(es: "Solo lectura", en: "Read-only"),
                        isActive: !metadata.isWritable
                    )

                    attributeBadge(
                        title: loc.text(es: "Oculto", en: "Hidden"),
                        isActive: item.isHidden
                    )
                }

                Spacer()
            }

            if !metadata.posixPermissionsOctal.isEmpty {
                propertyRow(
                    label: loc.text(es: "Permisos:", en: "Permissions:"),
                    value: metadata.ownerName.isEmpty
                        ? metadata.posixPermissionsOctal
                        : "\(metadata.posixPermissionsOctal) (\(metadata.ownerName))",
                    monospaced: true
                )
            }
        }
    }

    // MARK: - Componentes de Fila

    private func propertyRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 118, alignment: .leading)

            Text(value)
                .font(monospaced ? .system(size: 12).monospacedDigit() : .system(size: 12))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    private func attributeBadge(title: String, isActive: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: isActive ? "checkmark.square.fill" : "square")
                .font(.system(size: 12.5))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary.opacity(0.6))

            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Formateo de Datos

    private var formattedTypeDescription: String {
        let baseKind = loc.localizedKindDescription(for: item)
        if item.isNavigableFolder {
            return baseKind
        }
        if !item.fileExtension.isEmpty {
            return "\(baseKind) (.\(item.fileExtension.lowercased()))"
        }
        return baseKind
    }

    private var parentDirectoryPath: String {
        let parent = item.url.deletingLastPathComponent().path(percentEncoded: false)
        return parent.isEmpty ? "/" : parent
    }

    private func formattedBytesWithExactCount(_ bytes: Int64) -> String {
        if bytes <= 0 {
            let zeroBytes = loc.text(es: "0 bytes", en: "0 bytes")
            return "0 KB (\(zeroBytes))"
        }
        let shortFormatted = bytes.formatted(
            .byteCount(
                style: .file,
                allowedUnits: [.kb, .mb, .gb, .tb],
                spellsOutZero: false,
                includesActualByteCount: false
            )
        )
        let exactNumber = bytes.formatted(.number)
        return "\(shortFormatted) (\(exactNumber) bytes)"
    }

    private func formatFullDate(_ date: Date) -> String {
        guard date != .distantPast else { return "—" }
        let locale = Locale(identifier: loc.isSpanish ? "es_ES" : "en_US")
        return date.formatted(
            .dateTime
                .locale(locale)
                .day(.twoDigits)
                .month(.wide)
                .year()
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
                .second(.twoDigits)
        )
    }

    private func appDisplayName(for appURL: URL) -> String {
        let rawName = FileManager.default.displayName(atPath: appURL.path(percentEncoded: false))
        if rawName.lowercased().hasSuffix(".app") {
            return String(rawName.dropLast(4))
        }
        return rawName
    }

    private func appIcon(for appURL: URL) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: appURL.path(percentEncoded: false))
        let copy = (icon.copy() as? NSImage) ?? icon
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    // MARK: - Inspección Asíncrona de Metadatos y Tamaño de Carpeta

    private func inspectItemMetadata() async {
        let targetURL = item.url
        let isDir = item.isDirectory

        // 1. Leer atributos directos del elemento (y metadatos instantáneos si es un disco / volumen)
        let initial = await Task.detached(priority: .userInitiated) { () -> DetailedItemMetadata in
            var result = DetailedItemMetadata()
            let fm = FileManager.default
            let keys: Set<URLResourceKey> = [
                .fileSizeKey,
                .totalFileAllocatedSizeKey,
                .fileAllocatedSizeKey,
                .contentAccessDateKey,
                .isReadableKey,
                .isWritableKey,
                .isExecutableKey,
                .isVolumeKey,
                .volumeNameKey,
                .volumeLocalizedFormatDescriptionKey,
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeIsInternalKey,
                .volumeIsRemovableKey,
                .volumeIsEjectableKey,
                .volumeIsReadOnlyKey,
                .volumeIsRootFileSystemKey,
                .volumeIsLocalKey
            ]

            let standardizedPath = targetURL.standardizedFileURL.path(percentEncoded: false)
            var detectedVolume = (standardizedPath == "/")

            if let values = try? targetURL.resourceValues(forKeys: keys) {
                result.lastAccessDate = values.contentAccessDate
                result.isReadable = values.isReadable ?? true
                result.isWritable = values.isWritable ?? true
                result.isExecutable = values.isExecutable ?? false

                if values.isVolume == true {
                    detectedVolume = true
                }

                if detectedVolume {
                    var vol = VolumeMetadataInfo()
                    vol.volumeName = values.volumeName ?? targetURL.lastPathComponent
                    vol.formatDescription = values.volumeLocalizedFormatDescription ?? ""
                    vol.mountPoint = standardizedPath.isEmpty ? "/" : standardizedPath
                    vol.isInternal = values.volumeIsInternal ?? true
                    vol.isRemovable = values.volumeIsRemovable ?? false
                    vol.isEjectable = values.volumeIsEjectable ?? false
                    vol.isReadOnly = values.volumeIsReadOnly ?? false
                    vol.isRootFileSystem = values.volumeIsRootFileSystem ?? (standardizedPath == "/")
                    vol.isLocal = values.volumeIsLocal ?? true

                    let totalCap = Int64(values.volumeTotalCapacity ?? 0)
                    let rawAvail = Int64(values.volumeAvailableCapacity ?? 0)
                    let importantAvail = values.volumeAvailableCapacityForImportantUsage ?? rawAvail
                    let bestAvail = max(rawAvail, importantAvail)

                    vol.totalCapacityBytes = totalCap
                    vol.availableBytes = bestAvail
                    vol.purgeableBytes = max(0, importantAvail - rawAvail)
                    vol.usedBytes = max(0, totalCap - bestAvail)

                    var fsInfo = statfs()
                    if statfs(vol.mountPoint, &fsInfo) == 0 {
                        let devName = withUnsafePointer(to: &fsInfo.f_mntfromname) { ptr in
                            ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { cStr in
                                String(cString: cStr)
                            }
                        }
                        vol.devicePath = devName
                        if vol.totalCapacityBytes <= 0 {
                            let bsize = Int64(fsInfo.f_bsize)
                            vol.totalCapacityBytes = Int64(fsInfo.f_blocks) * bsize
                            vol.availableBytes = Int64(fsInfo.f_bavail) * bsize
                            vol.usedBytes = max(0, vol.totalCapacityBytes - vol.availableBytes)
                        }
                    }

                    result.volume = vol
                    result.logicalBytes = vol.usedBytes
                    result.allocatedBytes = vol.usedBytes
                } else if !isDir {
                    let logical = Int64(values.fileSize ?? 0)
                    let allocated = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? Int(logical))
                    result.logicalBytes = logical
                    result.allocatedBytes = max(logical, allocated)
                }
            }

            if let attrs = try? fm.attributesOfItem(atPath: targetURL.path(percentEncoded: false)) {
                if let posix = attrs[.posixPermissions] as? NSNumber {
                    let mode = posix.uint16Value & 0o777
                    result.posixPermissionsOctal = Self.formatPermissions(mode)
                }
                if let owner = attrs[.ownerAccountName] as? String {
                    result.ownerName = owner
                }
            }

            // Nunca hacer recorrido recursivo en un disco/volumen completo: los datos ya llegan al instante desde macOS.
            result.isScanningFolder = isDir && (result.volume == nil)
            return result
        }.value

        metadata = initial

        guard isDir, metadata.volume == nil else { return }

        // 2. Si es carpeta o paquete, calcular recursivamente tamaño, tamaño en disco y cantidad de archivos/carpetas
        let stream = AsyncStream<(Int64, Int64, Int, Int, Bool)> { continuation in
            let task = Task.detached(priority: .utility) {
                let fm = FileManager.default
                let resourceKeys: [URLResourceKey] = [
                    .isDirectoryKey,
                    .isRegularFileKey,
                    .fileSizeKey,
                    .totalFileAllocatedSizeKey,
                    .fileAllocatedSizeKey
                ]
                let keySet = Set(resourceKeys)

                guard let enumerator = fm.enumerator(
                    at: targetURL,
                    includingPropertiesForKeys: resourceKeys,
                    options: [],
                    errorHandler: { _, _ in true }
                ) else {
                    continuation.yield((0, 0, 0, 0, false))
                    continuation.finish()
                    return
                }

                var totalLogical: Int64 = 0
                var totalAllocated: Int64 = 0
                var files = 0
                var folders = 0
                var counter = 0

                while let nextObj = enumerator.nextObject() {
                    if Task.isCancelled { break }
                    guard let fileURL = nextObj as? URL else { continue }
                    if fileURL.lastPathComponent.hasPrefix(".macfileexplorer_") {
                        continue
                    }

                    if let values = try? fileURL.resourceValues(forKeys: keySet) {
                        if values.isDirectory == true {
                            folders += 1
                        } else {
                            files += 1
                            let logical = Int64(values.fileSize ?? 0)
                            let allocated = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? Int(logical))
                            totalLogical += logical
                            totalAllocated += max(logical, allocated)
                        }
                    }

                    counter += 1
                    if counter % 250 == 0 {
                        continuation.yield((totalLogical, totalAllocated, files, folders, true))
                    }
                }

                continuation.yield((totalLogical, totalAllocated, files, folders, false))
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }

        for await (logical, allocated, files, folders, scanning) in stream {
            if Task.isCancelled { break }
            metadata.logicalBytes = logical
            metadata.allocatedBytes = allocated
            metadata.fileCount = files
            metadata.folderCount = folders
            metadata.isScanningFolder = scanning
        }
    }

    private nonisolated static func formatPermissions(_ mode: UInt16) -> String {
        let chars: [Character] = [
            (mode & 0o400) != 0 ? "r" : "-",
            (mode & 0o200) != 0 ? "w" : "-",
            (mode & 0o100) != 0 ? "x" : "-",
            (mode & 0o040) != 0 ? "r" : "-",
            (mode & 0o020) != 0 ? "w" : "-",
            (mode & 0o010) != 0 ? "x" : "-",
            (mode & 0o004) != 0 ? "r" : "-",
            (mode & 0o002) != 0 ? "w" : "-",
            (mode & 0o001) != 0 ? "x" : "-"
        ]
        let rwx = String(chars)
        let octal = String(format: "%03o", mode)
        return "\(rwx) (\(octal))"
    }
}
