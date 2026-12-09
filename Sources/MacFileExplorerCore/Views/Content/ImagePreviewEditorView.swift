import AppKit
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

// MARK: - Soporte Nativo de Vista Previa y Edición de Imágenes

/// Determina qué archivos de imagen rasterizada usan el visor y editor nativo `ImagePreviewEditorView`
/// dentro de Vista Rápida (`Espacio`).
public enum ImagePreviewSupport {
    public static let supportedRasterExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "tif", "bmp", "avif"
    ]

    public static func supportsNativeImagePreview(for url: URL) -> Bool {
        supportedRasterExtensions.contains(url.pathExtension.lowercased())
    }
}

// MARK: - Modelos y Opciones del Editor de Imágenes

public enum ImageExportFormat: String, CaseIterable, Identifiable, Sendable {
    case png
    case jpeg
    case tiff
    case heic

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .tiff: return "tiff"
        case .heic: return "heic"
        }
    }

    public var displayTitle: String {
        switch self {
        case .png: return "PNG (.png)"
        case .jpeg: return "JPEG (.jpg)"
        case .tiff: return "TIFF (.tiff)"
        case .heic: return "HEIC (.heic)"
        }
    }

    public var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .tiff: return .tiff
        case .heic: return .heic
        }
    }

    public var supportsLossyQuality: Bool {
        self == .jpeg || self == .heic
    }

    public static func from(url: URL) -> ImageExportFormat {
        switch url.pathExtension.lowercased() {
        case "png": return .png
        case "jpg", "jpeg": return .jpeg
        case "tiff", "tif": return .tiff
        case "heic", "heif": return .heic
        default: return .png
        }
    }
}

public enum ImageCropPreset: String, CaseIterable, Identifiable, Sendable {
    case square1x1
    case wide16x9
    case classic4x3
    case photo3x2
    case trim10Percent

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .square1x1: return loc.text(es: "Cuadrado 1:1", en: "1:1 Square")
        case .wide16x9: return loc.text(es: "Panorámico 16:9", en: "16:9 Widescreen")
        case .classic4x3: return loc.text(es: "Clásico 4:3", en: "4:3 Classic")
        case .photo3x2: return loc.text(es: "Fotografía 3:2", en: "3:2 Photo")
        case .trim10Percent: return loc.text(es: "Recortar bordes 10%", en: "Trim 10% Margin")
        }
    }

    public var symbolName: String {
        switch self {
        case .square1x1: return "square"
        case .wide16x9: return "rectangle.ratio.16.to.9"
        case .classic4x3: return "rectangle.ratio.4.to.3"
        case .photo3x2: return "rectangle.ratio.3.to.2"
        case .trim10Percent: return "crop"
        }
    }
}

public enum ImageCreativeFilter: String, CaseIterable, Identifiable, Sendable {
    case none
    case mono
    case sepia
    case noir
    case invert
    case vignette
    case blur

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .none: return loc.text(es: "Ninguno (Original)", en: "None (Original)")
        case .mono: return loc.text(es: "Escala de grises (Mono)", en: "Grayscale / Mono")
        case .sepia: return loc.text(es: "Sepia", en: "Sepia")
        case .noir: return loc.text(es: "Noir (Alto contraste)", en: "Noir")
        case .invert: return loc.text(es: "Invertir colores", en: "Invert Colors")
        case .vignette: return loc.text(es: "Viñeta", en: "Vignette")
        case .blur: return loc.text(es: "Desenfoque suave", en: "Soft Blur")
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "photo"
        case .mono: return "circle.lefthalf.filled"
        case .sepia: return "sun.dust"
        case .noir: return "moon.stars.fill"
        case .invert: return "circle.righthalf.filled.inverse"
        case .vignette: return "camera.aperture"
        case .blur: return "drop.halffull"
        }
    }
}

public enum ImageWatermarkPosition: String, CaseIterable, Identifiable, Sendable {
    case topLeft
    case topCenter
    case topRight
    case middleLeft
    case center
    case middleRight
    case bottomLeft
    case bottomCenter
    case bottomRight
    case tiledDiagonal

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .topLeft: return loc.text(es: "Superior izquierda", en: "Top Left")
        case .topCenter: return loc.text(es: "Superior centro", en: "Top Center")
        case .topRight: return loc.text(es: "Superior derecha", en: "Top Right")
        case .middleLeft: return loc.text(es: "Centro izquierda", en: "Middle Left")
        case .center: return loc.text(es: "Centro", en: "Center")
        case .middleRight: return loc.text(es: "Centro derecha", en: "Middle Right")
        case .bottomLeft: return loc.text(es: "Inferior izquierda", en: "Bottom Left")
        case .bottomCenter: return loc.text(es: "Inferior centro", en: "Bottom Center")
        case .bottomRight: return loc.text(es: "Inferior derecha", en: "Bottom Right")
        case .tiledDiagonal: return loc.text(es: "Mosaico diagonal", en: "Diagonal Tile")
        }
    }
}

public enum ImageBackdropMode: String, CaseIterable, Identifiable, Sendable {
    case checkerboard
    case dark
    case light
    case system

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .checkerboard: return loc.text(es: "Cuadrícula de transparencia", en: "Transparency Checkerboard")
        case .dark: return loc.text(es: "Fondo oscuro", en: "Dark Canvas")
        case .light: return loc.text(es: "Fondo claro", en: "Light Canvas")
        case .system: return loc.text(es: "Fondo del sistema", en: "System Background")
        }
    }
}

public struct ImageAdjustments: Equatable, Sendable {
    public var brightness: Double = 0.0   // -0.5 ... +0.5
    public var contrast: Double = 1.0     // 0.5 ... 2.0
    public var saturation: Double = 1.0   // 0.0 ... 2.0
    public var sharpness: Double = 0.0    // 0.0 ... 2.0
    public var exposure: Double = 0.0     // -2.0 ... +2.0 EV
    public var warmth: Double = 0.0       // -1.0 ... +1.0
    public var autoEnhanced: Bool = false

    public init() {}

    public var isDefault: Bool {
        abs(brightness) < 0.001
            && abs(contrast - 1.0) < 0.001
            && abs(saturation - 1.0) < 0.001
            && abs(sharpness) < 0.001
            && abs(exposure) < 0.001
            && abs(warmth) < 0.001
            && !autoEnhanced
    }
}

public struct ImageTextWatermark: Equatable, Sendable {
    public var isEnabled: Bool = false
    public var text: String = ""
    public var fontFamily: PreviewFontFamily = .helveticaNeue
    public var fontSize: Double = 36
    public var colorHex: String = "FFFFFF"
    public var opacity: Double = 0.90
    public var hasShadow: Bool = true
    public var hasBackdropPill: Bool = false
    public var position: ImageWatermarkPosition = .bottomRight

    public init() {}

    public var hasVisibleText: Bool {
        isEnabled && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct ImageColorSample: Identifiable, Equatable, Sendable {
    public let id: String
    public let hex: String
    public let red: Double
    public let green: Double
    public let blue: Double

    public var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

public struct ImageMetadataInfo: Equatable, Sendable {
    public var width: Int = 0
    public var height: Int = 0
    public var fileSizeBytes: Int64 = 0
    public var dpiWidth: Int = 72
    public var dpiHeight: Int = 72
    public var colorModel: String = "RGB"
    public var profileName: String = "sRGB"
    public var bitDepth: Int = 8
    public var hasAlpha: Bool = false
    public var frameCount: Int = 1
    public var cameraMake: String? = nil
    public var cameraModel: String? = nil
    public var lensModel: String? = nil
    public var iso: String? = nil
    public var aperture: String? = nil
    public var shutterSpeed: String? = nil
    public var focalLength: String? = nil
    public var dateTaken: String? = nil
    public var software: String? = nil
    public var gpsCoordinates: String? = nil
    public var hasPrivateEXIF: Bool = false
    public var dominantColors: [ImageColorSample] = []

    public init() {}

    public var megapixelsText: String {
        guard width > 0, height > 0 else { return "0 MP" }
        let mp = Double(width * height) / 1_000_000.0
        return String(format: "%.2f MP", mp)
    }

    public var aspectRatioText: String {
        guard width > 0, height > 0 else { return "—" }
        let g = gcd(width, height)
        let rw = width / max(1, g)
        let rh = height / max(1, g)
        if rw <= 32 && rh <= 32 {
            return "\(rw):\(rh)"
        }
        return String(format: "%.2f:1", Double(width) / Double(height))
    }

    private func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 {
            let t = x % y
            x = y
            y = t
        }
        return max(1, x)
    }
}

private struct SendableCGImage: @unchecked Sendable {
    let cgImage: CGImage
}

private struct ImageEditorHistorySnapshot {
    let baseImage: CGImage
    let adjustments: ImageAdjustments
    let filter: ImageCreativeFilter
    let watermark: ImageTextWatermark
    let stripMetadataOnSave: Bool
}

// MARK: - Motor de Procesamiento Nativo (CoreImage + CoreGraphics + Vision + ImageIO)

private enum ImageProcessingEngine {
    private final class CIContextHolder: @unchecked Sendable {
        static let shared = CIContext(options: [.useSoftwareRenderer: false])
    }

    static var sharedCIContext: CIContext {
        CIContextHolder.shared
    }

    struct LoadedImagePayload: @unchecked Sendable {
        let uprightImage: CGImage
        let metadata: ImageMetadataInfo
    }

    static func loadImage(from url: URL) throws -> LoadedImagePayload {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let rawCGImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(domain: "ImagePreviewEditor", code: 100, userInfo: [
                NSLocalizedDescriptionKey: isES
                    ? "No se pudo abrir la imagen «\(url.lastPathComponent)»."
                    : "Could not open image \"\(url.lastPathComponent)\"."
            ])
        }

        let props = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
        let exifOrientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.int32Value ?? 1

        let uprightImage: CGImage
        if exifOrientation != 1 {
            let oriented = CIImage(cgImage: rawCGImage).oriented(forExifOrientation: exifOrientation)
            let targetCS = resolvedRGBColorSpace(from: rawCGImage)
            uprightImage = sharedCIContext.createCGImage(
                oriented,
                from: oriented.extent,
                format: .RGBA8,
                colorSpace: targetCS
            ) ?? rawCGImage
        } else {
            uprightImage = rawCGImage
        }

        var info = parseMetadata(props: props, url: url, cgImage: uprightImage, frameCount: CGImageSourceGetCount(source))
        info.dominantColors = extractDominantColors(from: uprightImage, count: 6)
        return LoadedImagePayload(uprightImage: uprightImage, metadata: info)
    }

    static func parseMetadata(
        props: [CFString: Any],
        url: URL,
        cgImage: CGImage,
        frameCount: Int
    ) -> ImageMetadataInfo {
        var info = ImageMetadataInfo()
        info.width = cgImage.width
        info.height = cgImage.height
        info.frameCount = max(1, frameCount)

        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize {
            info.fileSizeBytes = Int64(size)
        }

        if let dpiW = (props[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue, dpiW > 0 {
            info.dpiWidth = Int(dpiW.rounded())
        }
        if let dpiH = (props[kCGImagePropertyDPIHeight] as? NSNumber)?.doubleValue, dpiH > 0 {
            info.dpiHeight = Int(dpiH.rounded())
        }

        if let model = props[kCGImagePropertyColorModel] as? String, !model.isEmpty {
            info.colorModel = model
        }
        if let profile = props[kCGImagePropertyProfileName] as? String, !profile.isEmpty {
            info.profileName = profile
        } else if let csName = cgImage.colorSpace?.name as String?, !csName.isEmpty {
            info.profileName = csName.replacingOccurrences(of: "kCGColorSpace", with: "")
        }

        if let depth = (props[kCGImagePropertyDepth] as? NSNumber)?.intValue, depth > 0 {
            info.bitDepth = depth
        } else {
            info.bitDepth = cgImage.bitsPerComponent
        }

        let alpha = cgImage.alphaInfo
        info.hasAlpha = (props[kCGImagePropertyHasAlpha] as? Bool)
            ?? (alpha != .none && alpha != .noneSkipFirst && alpha != .noneSkipLast)

        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            info.cameraMake = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            info.cameraModel = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            info.software = (tiff[kCGImagePropertyTIFFSoftware] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if info.dateTaken == nil {
                info.dateTaken = tiff[kCGImagePropertyTIFFDateTime] as? String
            }
        }

        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            info.lensModel = (exif[kCGImagePropertyExifLensModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let fNum = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue {
                info.aperture = String(format: "f/%.1f", fNum)
            }
            if let exp = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue, exp > 0 {
                if exp < 1.0 {
                    info.shutterSpeed = "1/\(Int((1.0 / exp).rounded())) s"
                } else {
                    info.shutterSpeed = String(format: "%.1f s", exp)
                }
            }
            if let isos = exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber], let firstISO = isos.first {
                info.iso = "ISO \(firstISO.intValue)"
            }
            if let focal = (exif[kCGImagePropertyExifFocalLength] as? NSNumber)?.doubleValue {
                info.focalLength = String(format: "%.0f mm", focal)
            }
            if let origDate = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
                info.dateTaken = origDate
            }
        }

        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
           let lat = (gps[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue,
           let lon = (gps[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue {
            let latRef = (gps[kCGImagePropertyGPSLatitudeRef] as? String) ?? "N"
            let lonRef = (gps[kCGImagePropertyGPSLongitudeRef] as? String) ?? "E"
            info.gpsCoordinates = String(format: "%.5f° %@, %.5f° %@", abs(lat), latRef, abs(lon), lonRef)
        }

        info.hasPrivateEXIF = info.gpsCoordinates != nil
            || info.cameraMake != nil
            || info.cameraModel != nil
            || info.lensModel != nil
            || info.software != nil
            || info.dateTaken != nil

        return info
    }

    static func resolvedRGBColorSpace(from cgImage: CGImage) -> CGColorSpace {
        if let cs = cgImage.colorSpace, cs.model == .rgb {
            return cs
        }
        return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }

    static func applyPipeline(
        baseImage: CGImage,
        adjustments: ImageAdjustments,
        filter: ImageCreativeFilter
    ) -> CGImage {
        if adjustments.isDefault && filter == .none {
            return baseImage
        }

        var current = CIImage(cgImage: baseImage)
        let originalExtent = current.extent

        if adjustments.autoEnhanced {
            let autoFilters = current.autoAdjustmentFilters(options: [.redEye: false])
            for autoFilter in autoFilters {
                autoFilter.setValue(current, forKey: kCIInputImageKey)
                if let output = autoFilter.outputImage {
                    current = output
                }
            }
        }

        if abs(adjustments.exposure) > 0.001, let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(current, forKey: kCIInputImageKey)
            f.setValue(adjustments.exposure, forKey: kCIInputEVKey)
            if let out = f.outputImage { current = out }
        }

        if abs(adjustments.brightness) > 0.001
            || abs(adjustments.contrast - 1.0) > 0.001
            || abs(adjustments.saturation - 1.0) > 0.001,
           let f = CIFilter(name: "CIColorControls") {
            f.setValue(current, forKey: kCIInputImageKey)
            f.setValue(adjustments.brightness, forKey: kCIInputBrightnessKey)
            f.setValue(adjustments.contrast, forKey: kCIInputContrastKey)
            f.setValue(adjustments.saturation, forKey: kCIInputSaturationKey)
            if let out = f.outputImage { current = out }
        }

        if abs(adjustments.warmth) > 0.001, let f = CIFilter(name: "CITemperatureAndTint") {
            f.setValue(current, forKey: kCIInputImageKey)
            f.setValue(CIVector(x: 6500.0 + adjustments.warmth * 2200.0, y: 0), forKey: "inputNeutral")
            f.setValue(CIVector(x: 6500.0, y: 0), forKey: "inputTargetNeutral")
            if let out = f.outputImage { current = out }
        }

        if adjustments.sharpness > 0.001, let f = CIFilter(name: "CISharpenLuminance") {
            f.setValue(current, forKey: kCIInputImageKey)
            f.setValue(adjustments.sharpness, forKey: kCIInputSharpnessKey)
            if let out = f.outputImage { current = out }
        }

        switch filter {
        case .none:
            break
        case .mono:
            if let f = CIFilter(name: "CIPhotoEffectMono") {
                f.setValue(current, forKey: kCIInputImageKey)
                if let out = f.outputImage { current = out }
            }
        case .sepia:
            if let f = CIFilter(name: "CISepiaTone") {
                f.setValue(current, forKey: kCIInputImageKey)
                f.setValue(0.85, forKey: kCIInputIntensityKey)
                if let out = f.outputImage { current = out }
            }
        case .noir:
            if let f = CIFilter(name: "CIPhotoEffectNoir") {
                f.setValue(current, forKey: kCIInputImageKey)
                if let out = f.outputImage { current = out }
            }
        case .invert:
            if let f = CIFilter(name: "CIColorInvert") {
                f.setValue(current, forKey: kCIInputImageKey)
                if let out = f.outputImage { current = out }
            }
        case .vignette:
            if let f = CIFilter(name: "CIVignette") {
                f.setValue(current, forKey: kCIInputImageKey)
                f.setValue(1.65, forKey: kCIInputIntensityKey)
                f.setValue(2.0, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { current = out }
            }
        case .blur:
            if let f = CIFilter(name: "CIGaussianBlur") {
                let blurRadius = max(3.5, min(originalExtent.width, originalExtent.height) * 0.008)
                f.setValue(current.clampedToExtent(), forKey: kCIInputImageKey)
                f.setValue(blurRadius, forKey: kCIInputRadiusKey)
                if let out = f.outputImage {
                    current = out.cropped(to: originalExtent)
                }
            }
        }

        let targetCS = resolvedRGBColorSpace(from: baseImage)
        return sharedCIContext.createCGImage(
            current,
            from: originalExtent,
            format: .RGBA8,
            colorSpace: targetCS
        ) ?? baseImage
    }

    @MainActor
    static func renderWatermark(
        onto cgImage: CGImage,
        watermark: ImageTextWatermark
    ) -> CGImage {
        let trimmed = watermark.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard watermark.isEnabled, !trimmed.isEmpty else {
            return cgImage
        }

        let width = cgImage.width
        let height = cgImage.height
        let colorSpace = resolvedRGBColorSpace(from: cgImage)
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cgImage
        }

        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let scaleFactor = max(0.55, CGFloat(max(width, height)) / 1000.0)
        let effectiveFontSize = max(10, CGFloat(watermark.fontSize) * scaleFactor)
        let font = watermark.fontFamily.nsFont(size: effectiveFontSize, weight: .semibold)
        let baseColor = OfficeColorCodec.nsColor(fromHex: watermark.colorHex) ?? .white
        let textColor = baseColor.withAlphaComponent(max(0.1, min(1.0, watermark.opacity)))

        let paragraph = NSMutableParagraphStyle()
        switch watermark.position {
        case .topLeft, .middleLeft, .bottomLeft:
            paragraph.alignment = .left
        case .topCenter, .center, .bottomCenter, .tiledDiagonal:
            paragraph.alignment = .center
        case .topRight, .middleRight, .bottomRight:
            paragraph.alignment = .right
        }

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraph
        ]

        if watermark.hasShadow {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.65 * watermark.opacity)
            shadow.shadowBlurRadius = max(3.0, effectiveFontSize * 0.14)
            shadow.shadowOffset = NSSize(width: 0, height: -max(1.0, effectiveFontSize * 0.05))
            attrs[.shadow] = shadow
        }

        let attrString = NSAttributedString(string: trimmed, attributes: attrs)
        let margin = max(14.0, CGFloat(min(width, height)) * 0.04)
        let maxTextWidth = max(40.0, CGFloat(width) - margin * 2.0)
        let rawBounds = attrString.boundingRect(
            with: NSSize(width: maxTextWidth, height: CGFloat(height) - margin * 2.0),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let textW = ceil(rawBounds.width) + 6
        let textH = ceil(rawBounds.height) + 4

        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext

        if watermark.position == .tiledDiagonal {
            let stepX = max(textW + effectiveFontSize * 2.2, CGFloat(width) * 0.28)
            let stepY = max(textH + effectiveFontSize * 2.4, CGFloat(height) * 0.24)
            let diag = hypot(CGFloat(width), CGFloat(height))
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(width) / 2.0, y: CGFloat(height) / 2.0)
            ctx.rotate(by: CGFloat(-28.0 * .pi / 180.0))
            var y = -diag * 0.75
            while y < diag * 0.75 {
                var x = -diag * 0.75
                while x < diag * 0.75 {
                    let rect = CGRect(x: x, y: y, width: textW, height: textH)
                    attrString.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
                    x += stepX
                }
                y += stepY
            }
            ctx.restoreGState()
        } else {
            let originX: CGFloat
            switch watermark.position {
            case .topLeft, .middleLeft, .bottomLeft:
                originX = margin
            case .topCenter, .center, .bottomCenter, .tiledDiagonal:
                originX = (CGFloat(width) - textW) / 2.0
            case .topRight, .middleRight, .bottomRight:
                originX = CGFloat(width) - margin - textW
            }

            let originY: CGFloat
            switch watermark.position {
            case .bottomLeft, .bottomCenter, .bottomRight:
                originY = margin
            case .middleLeft, .center, .middleRight, .tiledDiagonal:
                originY = (CGFloat(height) - textH) / 2.0
            case .topLeft, .topCenter, .topRight:
                originY = CGFloat(height) - margin - textH
            }

            let textRect = CGRect(x: originX, y: originY, width: textW, height: textH)

            if watermark.hasBackdropPill {
                let padX = max(10.0, effectiveFontSize * 0.35)
                let padY = max(5.0, effectiveFontSize * 0.18)
                let pillRect = textRect.insetBy(dx: -padX, dy: -padY)
                let pillColor = (watermark.colorHex.uppercased() == "18181B" ? NSColor.white : NSColor.black)
                    .withAlphaComponent(0.45 * watermark.opacity)
                pillColor.setFill()
                NSBezierPath(
                    roundedRect: pillRect,
                    xRadius: min(14.0, pillRect.height * 0.35),
                    yRadius: min(14.0, pillRect.height * 0.35)
                ).fill()
            }

            attrString.draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }

        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage() ?? cgImage
    }

    static func rotate(_ cgImage: CGImage, rotation: QuickActionImageRotation) -> CGImage {
        let origW = cgImage.width
        let origH = cgImage.height
        let newW = (rotation == .rotate180) ? origW : origH
        let newH = (rotation == .rotate180) ? origH : origW

        let colorSpace = resolvedRGBColorSpace(from: cgImage)
        guard let ctx = CGContext(
            data: nil,
            width: newW,
            height: newH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cgImage
        }

        ctx.interpolationQuality = .high
        ctx.translateBy(x: CGFloat(newW) / 2.0, y: CGFloat(newH) / 2.0)
        switch rotation {
        case .right90:
            ctx.rotate(by: -.pi / 2.0)
        case .left90:
            ctx.rotate(by: .pi / 2.0)
        case .rotate180:
            ctx.rotate(by: .pi)
        }
        ctx.draw(
            cgImage,
            in: CGRect(
                x: -CGFloat(origW) / 2.0,
                y: -CGFloat(origH) / 2.0,
                width: CGFloat(origW),
                height: CGFloat(origH)
            )
        )
        return ctx.makeImage() ?? cgImage
    }

    static func flip(_ cgImage: CGImage, horizontal: Bool) -> CGImage {
        let width = cgImage.width
        let height = cgImage.height
        let colorSpace = resolvedRGBColorSpace(from: cgImage)
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cgImage
        }

        ctx.interpolationQuality = .high
        if horizontal {
            ctx.translateBy(x: CGFloat(width), y: 0)
            ctx.scaleBy(x: -1, y: 1)
        } else {
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage() ?? cgImage
    }

    static func crop(_ cgImage: CGImage, preset: ImageCropPreset) -> CGImage {
        let w = CGFloat(cgImage.width)
        let h = CGFloat(cgImage.height)
        guard w > 4, h > 4 else { return cgImage }

        let cropRect: CGRect
        switch preset {
        case .trim10Percent:
            let insetX = floor(w * 0.10)
            let insetY = floor(h * 0.10)
            cropRect = CGRect(
                x: insetX,
                y: insetY,
                width: max(2, w - insetX * 2),
                height: max(2, h - insetY * 2)
            )
        case .square1x1:
            cropRect = centeredAspectRect(width: w, height: h, targetAspect: 1.0)
        case .wide16x9:
            cropRect = centeredAspectRect(width: w, height: h, targetAspect: 16.0 / 9.0)
        case .classic4x3:
            cropRect = centeredAspectRect(width: w, height: h, targetAspect: 4.0 / 3.0)
        case .photo3x2:
            cropRect = centeredAspectRect(width: w, height: h, targetAspect: 3.0 / 2.0)
        }

        return cgImage.cropping(to: cropRect.integral) ?? cgImage
    }

    private static func centeredAspectRect(width w: CGFloat, height h: CGFloat, targetAspect: CGFloat) -> CGRect {
        let currentAspect = w / h
        if currentAspect > targetAspect {
            let newW = floor(h * targetAspect)
            let x = floor((w - newW) / 2.0)
            return CGRect(x: x, y: 0, width: max(2, newW), height: h)
        } else {
            let newH = floor(w / targetAspect)
            let y = floor((h - newH) / 2.0)
            return CGRect(x: 0, y: y, width: w, height: max(2, newH))
        }
    }

    static func resize(_ cgImage: CGImage, width targetWidth: Int, height targetHeight: Int) -> CGImage {
        let clampedW = max(1, min(16_384, targetWidth))
        let clampedH = max(1, min(16_384, targetHeight))
        let colorSpace = resolvedRGBColorSpace(from: cgImage)
        guard let ctx = CGContext(
            data: nil,
            width: clampedW,
            height: clampedH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cgImage
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: clampedW, height: clampedH))
        return ctx.makeImage() ?? cgImage
    }

    static func encode(
        _ cgImage: CGImage,
        format: ImageExportFormat,
        quality: Double = 0.92,
        dpi: Int = 72,
        stripMetadata: Bool = false
    ) throws -> Data {
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            format.utType.identifier as CFString,
            1,
            nil
        ) else {
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(domain: "ImagePreviewEditor", code: 101, userInfo: [
                NSLocalizedDescriptionKey: isES
                    ? "No se pudo codificar la imagen en formato \(format.displayTitle)."
                    : "Could not encode image as \(format.displayTitle)."
            ])
        }

        var props: [CFString: Any] = [
            kCGImagePropertyOrientation: 1
        ]
        if !stripMetadata {
            let resolvedDPI = max(1, dpi)
            props[kCGImagePropertyDPIWidth] = resolvedDPI
            props[kCGImagePropertyDPIHeight] = resolvedDPI
        }
        if format.supportsLossyQuality {
            props[kCGImageDestinationLossyCompressionQuality] = max(0.1, min(1.0, quality))
        }

        CGImageDestinationAddImage(destination, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(domain: "ImagePreviewEditor", code: 102, userInfo: [
                NSLocalizedDescriptionKey: isES
                    ? "No se pudo finalizar el archivo de imagen."
                    : "Could not finalize image file."
            ])
        }
        return mutableData as Data
    }

    static func removeBackground(from sendable: SendableCGImage) throws -> SendableCGImage {
        let sourceImage = sendable.cgImage
        let ciImage = CIImage(cgImage: sourceImage)
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])

        guard let observation = request.results?.first,
              !observation.allInstances.isEmpty else {
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(domain: "ImagePreviewEditor", code: 103, userInfo: [
                NSLocalizedDescriptionKey: isES
                    ? "No se detectó un sujeto principal para separar del fondo."
                    : "No main subject was detected to separate from the background."
            ])
        }

        let pixelBuffer = try observation.generateMaskedImage(
            ofInstances: observation.allInstances,
            from: handler,
            croppedToInstancesExtent: false
        )
        let maskedCI = CIImage(cvPixelBuffer: pixelBuffer)
        let targetCS = resolvedRGBColorSpace(from: sourceImage)
        guard let outputCG = sharedCIContext.createCGImage(
            maskedCI,
            from: maskedCI.extent,
            format: .RGBA8,
            colorSpace: targetCS
        ) else {
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(domain: "ImagePreviewEditor", code: 104, userInfo: [
                NSLocalizedDescriptionKey: isES
                    ? "No se pudo generar la máscara transparente."
                    : "Could not generate transparent foreground mask."
            ])
        }
        return SendableCGImage(cgImage: outputCG)
    }

    static func recognizeText(from sendable: SendableCGImage) throws -> String {
        let handler = VNImageRequestHandler(cgImage: sendable.cgImage, options: [:])
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try handler.perform([request])

        let lines = (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first?.string
        }
        return lines.joined(separator: "\n")
    }

    static func extractDominantColors(from cgImage: CGImage, count: Int = 6) -> [ImageColorSample] {
        let sampleSize = 24
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: sampleSize,
            height: sampleSize,
            bitsPerComponent: 8,
            bytesPerRow: sampleSize * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return []
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        var buckets: [Int: (rSum: Int, gSum: Int, bSum: Int, count: Int)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = Int(pixels[i + 3])
            guard a > 40 else { continue }
            let r = Int(pixels[i])
            let g = Int(pixels[i + 1])
            let b = Int(pixels[i + 2])
            let key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
            var entry = buckets[key] ?? (0, 0, 0, 0)
            entry.rSum += r
            entry.gSum += g
            entry.bSum += b
            entry.count += 1
            buckets[key] = entry
        }

        let sorted = buckets.values.sorted { $0.count > $1.count }
        var samples: [ImageColorSample] = []
        for entry in sorted {
            let r = max(0, min(255, entry.rSum / max(1, entry.count)))
            let g = max(0, min(255, entry.gSum / max(1, entry.count)))
            let b = max(0, min(255, entry.bSum / max(1, entry.count)))
            let tooClose = samples.contains { existing in
                let dr = existing.red * 255.0 - Double(r)
                let dg = existing.green * 255.0 - Double(g)
                let db = existing.blue * 255.0 - Double(b)
                return (dr * dr + dg * dg + db * db) < 1200.0
            }
            if tooClose { continue }
            let hex = String(format: "%02X%02X%02X", r, g, b)
            samples.append(
                ImageColorSample(
                    id: hex,
                    hex: hex,
                    red: Double(r) / 255.0,
                    green: Double(g) / 255.0,
                    blue: Double(b) / 255.0
                )
            )
            if samples.count >= count { break }
        }
        return samples
    }
}

// MARK: - Accesorio de NSSavePanel para «Guardar como…» (Formato PNG/JPEG/TIFF/HEIC + Calidad + EXIF)

@MainActor
private final class ImageSavePanelAccessoryController: NSObject {
    weak var savePanel: NSSavePanel?
    var selectedFormat: ImageExportFormat
    var quality: Double = 0.92
    var stripMetadata: Bool

    private let formatPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let qualitySlider = NSSlider(value: 92, minValue: 20, maxValue: 100, target: nil, action: nil)
    private let qualityValueLabel = NSTextField(labelWithString: "92%")
    private let stripCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)

    init(initialFormat: ImageExportFormat, initialStripMetadata: Bool) {
        self.selectedFormat = initialFormat
        self.stripMetadata = initialStripMetadata
        super.init()
    }

    func makeAccessoryView() -> NSView {
        let loc = LocalizationManager.shared
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 86))

        let formatLabel = NSTextField(labelWithString: loc.text(es: "Formato:", en: "Format:"))
        formatLabel.font = .systemFont(ofSize: 12, weight: .medium)
        formatLabel.frame = NSRect(x: 16, y: 54, width: 72, height: 20)

        formatPopup.removeAllItems()
        for fmt in ImageExportFormat.allCases {
            formatPopup.addItem(withTitle: fmt.displayTitle)
        }
        if let idx = ImageExportFormat.allCases.firstIndex(of: selectedFormat) {
            formatPopup.selectItem(at: idx)
        }
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged)
        formatPopup.frame = NSRect(x: 92, y: 50, width: 150, height: 26)

        let qualityLabel = NSTextField(labelWithString: loc.text(es: "Calidad:", en: "Quality:"))
        qualityLabel.font = .systemFont(ofSize: 12, weight: .medium)
        qualityLabel.frame = NSRect(x: 252, y: 54, width: 54, height: 20)

        qualitySlider.target = self
        qualitySlider.action = #selector(qualityChanged)
        qualitySlider.frame = NSRect(x: 306, y: 53, width: 66, height: 20)

        qualityValueLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        qualityValueLabel.frame = NSRect(x: 374, y: 54, width: 38, height: 18)

        stripCheckbox.title = loc.text(
            es: "Limpiar metadatos privados (EXIF / GPS)",
            en: "Strip private metadata (EXIF / GPS)"
        )
        stripCheckbox.font = .systemFont(ofSize: 12)
        stripCheckbox.state = stripMetadata ? .on : .off
        stripCheckbox.target = self
        stripCheckbox.action = #selector(stripChanged)
        stripCheckbox.frame = NSRect(x: 16, y: 16, width: 380, height: 22)

        container.addSubview(formatLabel)
        container.addSubview(formatPopup)
        container.addSubview(qualityLabel)
        container.addSubview(qualitySlider)
        container.addSubview(qualityValueLabel)
        container.addSubview(stripCheckbox)

        syncQualityControls()
        return container
    }

    @objc private func formatChanged() {
        let idx = formatPopup.indexOfSelectedItem
        guard ImageExportFormat.allCases.indices.contains(idx) else { return }
        selectedFormat = ImageExportFormat.allCases[idx]
        syncQualityControls()
        if let panel = savePanel {
            panel.allowedContentTypes = [selectedFormat.utType]
            let currentName = panel.nameFieldStringValue
            let stem = (currentName as NSString).deletingPathExtension
            let safeStem = stem.isEmpty ? "image" : stem
            panel.nameFieldStringValue = "\(safeStem).\(selectedFormat.fileExtension)"
        }
    }

    @objc private func qualityChanged() {
        let pct = Int(qualitySlider.doubleValue.rounded())
        quality = Double(pct) / 100.0
        qualityValueLabel.stringValue = "\(pct)%"
    }

    @objc private func stripChanged() {
        stripMetadata = (stripCheckbox.state == .on)
    }

    private func syncQualityControls() {
        let enabled = selectedFormat.supportsLossyQuality
        qualitySlider.isEnabled = enabled
        qualityValueLabel.textColor = enabled ? .labelColor : .tertiaryLabelColor
    }
}

// MARK: - Monitor Local de Atajos de Teclado para el Editor de Imágenes

private struct ImagePreviewKeyMonitorView: NSViewRepresentable {
    let onKeyEvent: @MainActor (NSEvent) -> Bool

    func makeNSView(context: Context) -> KeyMonitorHostNSView {
        let view = KeyMonitorHostNSView()
        view.onKeyEvent = onKeyEvent
        return view
    }

    func updateNSView(_ nsView: KeyMonitorHostNSView, context: Context) {
        nsView.onKeyEvent = onKeyEvent
    }

    static func dismantleNSView(_ nsView: KeyMonitorHostNSView, coordinator: ()) {
        nsView.tearDownMonitor()
    }

    @MainActor
    final class KeyMonitorHostNSView: NSView {
        var onKeyEvent: (@MainActor (NSEvent) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                installMonitorIfNeeded()
            } else {
                tearDownMonitor()
            }
        }

        private func installMonitorIfNeeded() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard let hostWindow = self.window,
                          hostWindow.isKeyWindow,
                          hostWindow.attachedSheet == nil,
                          event.window === hostWindow || event.window == nil else {
                        return false
                    }
                    return self.onKeyEvent?(event) ?? false
                }
                return handled ? nil : event
            }
        }

        func tearDownMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}

// MARK: - Fondo de Cuadrícula de Transparencia (Checkerboard)

private struct ImageCheckerboardCanvas: View {
    let tileSize: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let light = Color(white: 0.90)
            let dark = Color(white: 0.76)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(light))

            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            var darkPath = Path()
            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    darkPath.addRect(
                        CGRect(
                            x: CGFloat(c) * tileSize,
                            y: CGFloat(r) * tileSize,
                            width: tileSize,
                            height: tileSize
                        )
                    )
                }
            }
            context.fill(darkPath, with: .color(dark))
        }
    }
}

// MARK: - Visor y Editor Nativo de Imágenes (Vista Rápida Unificada)

/// Visor y editor no destructivo nativo para imágenes rasterizadas (`png`, `jpg`, `jpeg`, `gif`, `webp`, `heic`, `tiff`, `bmp`).
/// Utiliza `PreviewUnifiedToolbar` para homologar Guardar (`⌘S`), Guardar como… (`⇧⌘S`), Copiar, Zoom (`25%–400%`),
/// Tipografía Office (para marcas de agua / textos superpuestos) y barra de estado inferior.
public struct ImagePreviewEditorView: View {
    public let fileURL: URL
    public var onRequestConvertSheet: ((URL) -> Void)?
    public var onFileSaved: ((URL) -> Void)?
    public var onCopyOriginalFileWithMode: ((URL, ClipboardManager.MediaCopyMode) -> Void)?

    // Imagen original, buffer no destructivo actual y resultado renderizado
    @ViewState private var originalImage: CGImage? = nil
    @ViewState private var baseImage: CGImage? = nil
    @ViewState private var renderedImage: CGImage? = nil
    @ViewState private var metadata: ImageMetadataInfo = ImageMetadataInfo()
    @ViewState private var isLoading: Bool = true
    @ViewState private var loadError: String? = nil

    // Ediciones no destructivas
    @ViewState private var adjustments: ImageAdjustments = ImageAdjustments()
    @ViewState private var creativeFilter: ImageCreativeFilter = .none
    @ViewState private var watermark: ImageTextWatermark = ImageTextWatermark()
    @ViewState private var stripMetadataOnSave: Bool = false
    @ViewState private var hasUnsavedChanges: Bool = false

    // Historial Undo / Redo
    @ViewState private var undoStack: [ImageEditorHistorySnapshot] = []
    @ViewState private var redoStack: [ImageEditorHistorySnapshot] = []

    // Navegación / Zoom / Lienzo
    @ViewState private var isFitToWindow: Bool = true
    @ViewState private var zoomPercent: Int = 100
    @ViewState private var lastFitPercent: Int = 100
    @ViewState private var pinchBaseZoom: Int? = nil
    @ViewState private var isComparingOriginal: Bool = false
    @ViewState private var backdropMode: ImageBackdropMode = .checkerboard
    @ViewState private var showSecondaryRibbon: Bool = true

    // Popovers interactivos
    @ViewState private var showAdjustmentsPopover: Bool = false
    @ViewState private var showResizePopover: Bool = false
    @ViewState private var showInspectorPopover: Bool = false
    @ViewState private var showOCRPopover: Bool = false
    @ViewState private var ocrExtractedText: String = ""
    @ViewState private var isRunningOCR: Bool = false

    // Campos del popover Redimensionar
    @ViewState private var resizeWidthInput: String = ""
    @ViewState private var resizeHeightInput: String = ""
    @ViewState private var resizeLockAspect: Bool = true
    @ViewState private var isSyncingResizeFields: Bool = false

    // Estado asíncrono y mensajes en barra de estado
    @ViewState private var isProcessingAction: Bool = false
    @ViewState private var statusMessage: String? = nil
    @ViewState private var statusIsError: Bool = false
    @ViewState private var statusResetTask: Task<Void, Never>? = nil
    @ViewState private var renderTask: Task<Void, Never>? = nil

    private let maxUndoDepth: Int = 24
    private static let zoomPresets: [Int] = [25, 50, 75, 100, 125, 150, 200, 300, 400]
    private static let watermarkFontSizes: [Double] = [12, 16, 20, 24, 28, 36, 48, 64, 72, 96, 120]

    private var loc: LocalizationManager { LocalizationManager.shared }
    private var accent: Color { PreviewRibbonPalette.imageAccent }

    public init(
        fileURL: URL,
        onRequestConvertSheet: ((URL) -> Void)? = nil,
        onFileSaved: ((URL) -> Void)? = nil,
        onCopyOriginalFileWithMode: ((URL, ClipboardManager.MediaCopyMode) -> Void)? = nil
    ) {
        self.fileURL = fileURL
        self.onRequestConvertSheet = onRequestConvertSheet
        self.onFileSaved = onFileSaved
        self.onCopyOriginalFileWithMode = onCopyOriginalFileWithMode
    }

    private var displayedCGImage: CGImage? {
        if isComparingOriginal {
            return originalImage
        }
        return renderedImage ?? baseImage ?? originalImage
    }

    private var currentZoomDisplayPercent: Int {
        isFitToWindow ? lastFitPercent : zoomPercent
    }

    private var formatBadgeText: String {
        let ext = fileURL.pathExtension.uppercased()
        return ext.isEmpty ? "IMG" : ext
    }

    private var canWriteDirectlyToOriginal: Bool {
        let ext = fileURL.pathExtension.lowercased()
        return ["png", "jpg", "jpeg", "tiff", "tif", "heic", "heif"].contains(ext)
    }

    private var footerStatsText: String {
        guard let active = displayedCGImage else {
            return loc.text(es: "Cargando imagen…", en: "Loading image…")
        }
        var parts: [String] = [
            "\(active.width) × \(active.height) px"
        ]
        if metadata.fileSizeBytes > 0 {
            let formattedBytes = ByteCountFormatter.string(fromByteCount: metadata.fileSizeBytes, countStyle: .file)
            parts.append(formattedBytes)
        }
        parts.append(metadata.profileName)
        parts.append("\(metadata.dpiWidth) DPI")
        if metadata.frameCount > 1 {
            parts.append(loc.text(es: "\(metadata.frameCount) fotogramas", en: "\(metadata.frameCount) frames"))
        }
        if stripMetadataOnSave {
            parts.append(loc.text(es: "EXIF limpio", en: "EXIF stripped"))
        }
        return parts.joined(separator: "  ·  ")
    }

    // MARK: - Body

    public var body: some View {
        VStack(spacing: 0) {
            unifiedRibbon

            ZStack {
                canvasBackdropFill

                if isLoading {
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.regular)
                        Text(loc.text(es: "Cargando imagen…", en: "Loading image…"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let loadError {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 32))
                            .foregroundStyle(.orange)
                        Text(loadError)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let cgImage = displayedCGImage {
                    imageCanvas(cgImage: cgImage)
                }

                if isComparingOriginal && originalImage != nil {
                    VStack {
                        HStack {
                            Label(
                                loc.text(es: "Viendo original sin cambios", en: "Viewing unmodified original"),
                                systemImage: "eye.fill"
                            )
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(Color.black.opacity(0.72)))
                            .padding(12)
                            Spacer()
                        }
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                if isProcessingAction {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(loc.text(es: "Procesando imagen…", en: "Processing image…"))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.regularMaterial, in: Capsule(style: .continuous))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PreviewStatusFooterBar(
                statsText: footerStatsText,
                statusMessage: statusMessage,
                isError: statusIsError,
                badgeText: formatBadgeText,
                badgeColor: accent,
                zoomPercent: currentZoomDisplayPercent,
                onZoomOut: zoomOut,
                onZoomIn: zoomIn,
                onSelectZoom: selectZoomPercent,
                onZoomFit: zoomToFit
            ) {
                if hasUnsavedChanges {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(PreviewRibbonPalette.dirtyIndicatorColor)
                            .frame(width: 6, height: 6)
                        Text(loc.text(es: "Sin guardar", en: "Unsaved"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(PreviewRibbonPalette.dirtyIndicatorColor)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(PreviewRibbonPalette.dirtyIndicatorColor.opacity(0.12))
                    )
                }
            }
        }
        .background(
            ImagePreviewKeyMonitorView { event in
                handleKeyEvent(event)
            }
            .frame(width: 0, height: 0)
        )
        .task(id: fileURL) {
            await loadImageFromDisk()
        }
        .onDisappear {
            renderTask?.cancel()
            statusResetTask?.cancel()
        }
    }

    // MARK: - Cinta Unificada (Row 1 + Row 2 Colapsable)

    private var unifiedRibbon: some View {
        let disabled = isLoading || displayedCGImage == nil || isProcessingAction

        return PreviewRibbonContainer(
            accentColor: accent,
            isSecondaryExpanded: $showSecondaryRibbon,
            secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
        ) {
            // 1. Guardar (⌘S) y Guardar como… (⇧⌘S)
            PreviewSaveActionGroup(
                isDirty: hasUnsavedChanges,
                isSaveDisabled: disabled || (!hasUnsavedChanges && canWriteDirectlyToOriginal),
                isSaveAsDisabled: disabled,
                prominentOnlyWhenDirty: false,
                saveHelp: canWriteDirectlyToOriginal
                    ? loc.text(es: "Guardar cambios en el archivo original (⌘S)", en: "Save changes to original file (⌘S)")
                    : loc.text(es: "Guardar como una copia editable (⌘S)", en: "Save as an editable copy (⌘S)"),
                accentColor: accent,
                onSave: saveInPlaceOrPrompt,
                onSaveAs: saveAsPanel
            )

            PreviewRibbonDivider()

            // 2. Deshacer / Rehacer
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                PreviewRibbonIconButton(
                    "arrow.uturn.backward",
                    accentColor: accent,
                    help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
                    disabled: disabled || undoStack.isEmpty
                ) {
                    performUndo()
                }

                PreviewRibbonIconButton(
                    "arrow.uturn.forward",
                    accentColor: accent,
                    help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
                    disabled: disabled || redoStack.isEmpty
                ) {
                    performRedo()
                }
            }

            PreviewRibbonDivider()

            // 3. Menú Unificado de Copiado
            PreviewCopyActionMenu(disabled: disabled) {
                Button {
                    copyRenderedImageToClipboard()
                } label: {
                    Label(
                        hasUnsavedChanges
                            ? loc.text(es: "Copiar imagen editada (⌘C)", en: "Copy Edited Image (⌘C)")
                            : loc.text(es: "Copiar imagen (⌘C)", en: "Copy Image (⌘C)"),
                        systemImage: "photo"
                    )
                }

                Button {
                    copyImageAndFile()
                } label: {
                    Label(
                        loc.text(es: "Copiar imagen y archivo", en: "Copy Image & File"),
                        systemImage: "doc.on.doc"
                    )
                }

                Button {
                    if let onCopyOriginalFileWithMode {
                        onCopyOriginalFileWithMode(fileURL, .fileOnly)
                    } else {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([fileURL.standardizedFileURL as NSURL])
                    }
                    showStatus(loc.text(es: "Archivo copiado", en: "File copied"))
                } label: {
                    Label(
                        loc.text(es: "Copiar solo archivo", en: "Copy File Only"),
                        systemImage: "doc"
                    )
                }

                Divider()

                Button {
                    copyBase64DataURI()
                } label: {
                    Label(
                        loc.text(es: "Copiar Base64 Data URI", en: "Copy Base64 Data URI"),
                        systemImage: "chevron.left.forwardslash.chevron.right"
                    )
                }

                Button {
                    copyDimensionsAndInfo()
                } label: {
                    Label(
                        loc.text(es: "Copiar dimensiones e info", en: "Copy Dimensions & Info"),
                        systemImage: "info.circle"
                    )
                }

                Button {
                    copyFilePath()
                } label: {
                    Label(
                        loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"),
                        systemImage: "link"
                    )
                }
            }

            PreviewRibbonDivider()

            // 4. Zoom (25%–400%, Fit, 1:1)
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                PreviewZoomControls(
                    zoomPercent: currentZoomDisplayPercent,
                    presets: Self.zoomPresets,
                    minZoom: 25,
                    maxZoom: 400,
                    onZoomOut: zoomOut,
                    onZoomIn: zoomIn,
                    onSelectZoom: selectZoomPercent,
                    onFit: zoomToFit
                )

                PreviewRibbonPillButton(
                    "1:1",
                    variant: (!isFitToWindow && zoomPercent == 100) ? .active : .standard,
                    accentColor: accent,
                    help: loc.text(es: "Tamaño real 100% (⌘1)", en: "Actual Size 100% (⌘1)"),
                    disabled: disabled
                ) {
                    selectZoomPercent(100)
                }
            }

            PreviewRibbonDivider()

            // 5. Controles de Vista (Comparar original, Cuadrícula de transparencia, Inspector)
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                PreviewRibbonToggleButton(
                    "eye",
                    title: loc.text(es: "Original", en: "Compare"),
                    isOn: $isComparingOriginal,
                    accentColor: accent,
                    help: loc.text(es: "Alternar vista entre la imagen original y la editada", en: "Toggle between original and edited image"),
                    disabled: disabled || !hasUnsavedChanges
                )

                PreviewRibbonIconButton(
                    "checkerboard.rectangle",
                    active: backdropMode == .checkerboard,
                    accentColor: accent,
                    help: loc.text(es: "Alternar fondo de cuadrícula de transparencia", en: "Toggle transparency checkerboard background"),
                    disabled: disabled
                ) {
                    toggleCheckerboardBackdrop()
                }

                PreviewRibbonIconButton(
                    "info.circle",
                    active: showInspectorPopover,
                    accentColor: accent,
                    help: loc.text(es: "Inspector de colores, EXIF y resolución", en: "Color, EXIF & Resolution Inspector"),
                    disabled: disabled
                ) {
                    showInspectorPopover.toggle()
                }
                .popover(isPresented: $showInspectorPopover, arrowEdge: .bottom) {
                    inspectorPopoverContent
                }
            }

            PreviewRibbonDivider()

            // 6. Menú «Herramientas» categorizado
            PreviewMoreToolsMenu(disabled: disabled) {
                Section(loc.text(es: "Inteligencia y Privacidad", en: "Vision & Privacy")) {
                    Button {
                        runRemoveBackground()
                    } label: {
                        Label(
                            loc.text(es: "Eliminar fondo (IA Vision)", en: "Remove Background (Vision AI)"),
                            systemImage: "person.and.background.dotted"
                        )
                    }

                    Button {
                        runOCRExtraction()
                    } label: {
                        Label(
                            loc.text(es: "Extraer texto (OCR)", en: "Extract Text (OCR)"),
                            systemImage: "text.viewfinder"
                        )
                    }

                    Button {
                        markMetadataStripped()
                    } label: {
                        Label(
                            stripMetadataOnSave
                                ? loc.text(es: "✓ Metadatos EXIF/GPS limpiados", en: "✓ EXIF/GPS Metadata Stripped")
                                : loc.text(es: "Limpiar metadatos EXIF/GPS", en: "Strip EXIF/GPS Metadata"),
                            systemImage: "shield.lefthalf.filled"
                        )
                    }
                }

                Section(loc.text(es: "Filtros Creativos", en: "Creative Filters")) {
                    Button {
                        toggleAutoEnhance()
                    } label: {
                        Label(
                            adjustments.autoEnhanced
                                ? loc.text(es: "✓ Mejora automática", en: "✓ Auto-Enhance")
                                : loc.text(es: "Mejora automática", en: "Auto-Enhance"),
                            systemImage: "wand.and.stars"
                        )
                    }

                    ForEach(ImageCreativeFilter.allCases) { filterOption in
                        Button {
                            selectCreativeFilter(filterOption)
                        } label: {
                            HStack {
                                Label(filterOption.localizedTitle(using: loc), systemImage: filterOption.symbolName)
                                if creativeFilter == filterOption {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(loc.text(es: "Fondo del Lienzo", en: "Canvas Backdrop")) {
                    ForEach(ImageBackdropMode.allCases) { mode in
                        Button {
                            backdropMode = mode
                        } label: {
                            HStack {
                                Text(mode.localizedTitle(using: loc))
                                if backdropMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(loc.text(es: "Exportar e Imprimir", en: "Export & Print")) {
                    if let onRequestConvertSheet {
                        Button {
                            onRequestConvertSheet(fileURL)
                        } label: {
                            Label(
                                loc.text(es: "Convertir y comprimir…", en: "Convert & Compress…"),
                                systemImage: "photo.badge.arrow.down"
                            )
                        }
                    }

                    Button {
                        exportAsSinglePagePDF()
                    } label: {
                        Label(
                            loc.text(es: "Exportar como PDF…", en: "Export as PDF…"),
                            systemImage: "doc.richtext"
                        )
                    }

                    Button {
                        printCurrentImage()
                    } label: {
                        Label(
                            loc.text(es: "Imprimir… (⌘P)", en: "Print… (⌘P)"),
                            systemImage: "printer"
                        )
                    }
                }

                Divider()

                Button(role: .destructive) {
                    resetAllEdits()
                } label: {
                    Label(
                        loc.text(es: "Restablecer imagen original", en: "Reset to Original"),
                        systemImage: "arrow.counterclockwise"
                    )
                }
                .disabled(!hasUnsavedChanges)
            }
        } secondary: {
            // FILA 2 — Slot 1 (SIEMPRE PRIMERO A LA IZQUIERDA): Tipografía unificada estilo Office
            PreviewFontControls(
                selectedFamily: watermark.fontFamily,
                fontSize: watermark.fontSize,
                availableSizes: Self.watermarkFontSizes,
                minSize: 12,
                maxSize: 120,
                disabled: disabled,
                accentColor: accent,
                onSelectFamily: { family in
                    pushUndoSnapshot()
                    watermark.fontFamily = family
                    if !watermark.isEnabled && !watermark.text.isEmpty { watermark.isEnabled = true }
                    markDirtyAndRender()
                },
                onSelectSize: { size in
                    pushUndoSnapshot()
                    watermark.fontSize = size
                    if !watermark.isEnabled && !watermark.text.isEmpty { watermark.isEnabled = true }
                    markDirtyAndRender()
                }
            )

            PreviewRibbonDivider()

            // Slot 2: Texto / Marca de Agua + Color + Posición
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                PreviewRibbonToggleButton(
                    "textformat.abc",
                    title: loc.text(es: "Texto", en: "Watermark"),
                    isOn: watermark.isEnabled,
                    accentColor: accent,
                    help: loc.text(es: "Añadir o alternar texto superpuesto / marca de agua", en: "Add or toggle text overlay / watermark"),
                    disabled: disabled
                ) {
                    pushUndoSnapshot()
                    watermark.isEnabled.toggle()
                    if watermark.isEnabled && watermark.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        watermark.text = loc.text(es: "Marca de agua", en: "Watermark")
                    }
                    markDirtyAndRender()
                }

                HStack(spacing: 4) {
                    TextField(
                        loc.text(es: "Texto / marca de agua…", en: "Overlay / watermark text…"),
                        text: Binding(
                            get: { watermark.text },
                            set: { newValue in
                                let wasEmpty = watermark.text.isEmpty
                                watermark.text = newValue
                                if wasEmpty && !newValue.isEmpty && !watermark.isEnabled {
                                    pushUndoSnapshot()
                                    watermark.isEnabled = true
                                }
                                if watermark.isEnabled {
                                    markDirtyAndRender()
                                }
                            }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .frame(width: 124)
                }
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .fill(PreviewRibbonPalette.controlFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .strokeBorder(
                            watermark.hasVisibleText ? accent.opacity(0.45) : PreviewRibbonPalette.controlStroke,
                            lineWidth: 0.75
                        )
                )
                .disabled(disabled)

                PreviewRibbonColorPicker(
                    systemName: "textformat",
                    selectedHex: watermark.colorHex,
                    swatches: PreviewColorSwatch.textPalette,
                    help: loc.text(es: "Color del texto / marca de agua", en: "Overlay / watermark text color"),
                    disabled: disabled,
                    onSelect: { swatch in
                        pushUndoSnapshot()
                        watermark.colorHex = swatch.hex
                        if !watermark.isEnabled && !watermark.text.isEmpty { watermark.isEnabled = true }
                        markDirtyAndRender()
                    },
                    onSelectCustomColor: { _, hex in
                        pushUndoSnapshot()
                        watermark.colorHex = hex
                        if !watermark.isEnabled && !watermark.text.isEmpty { watermark.isEnabled = true }
                        markDirtyAndRender()
                    }
                )

                PreviewRibbonMenu(
                    watermark.position.localizedTitle(using: loc),
                    systemName: "square.grid.3x3",
                    active: watermark.hasVisibleText,
                    accentColor: accent,
                    help: loc.text(es: "Posición y estilo de la marca de agua", en: "Watermark position & style"),
                    disabled: disabled
                ) {
                    Section(loc.text(es: "Posición", en: "Position")) {
                        ForEach(ImageWatermarkPosition.allCases) { pos in
                            Button {
                                pushUndoSnapshot()
                                watermark.position = pos
                                if !watermark.isEnabled && !watermark.text.isEmpty { watermark.isEnabled = true }
                                markDirtyAndRender()
                            } label: {
                                HStack {
                                    Text(pos.localizedTitle(using: loc))
                                    if watermark.position == pos {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    Section(loc.text(es: "Estilo", en: "Style")) {
                        Button {
                            pushUndoSnapshot()
                            watermark.hasShadow.toggle()
                            markDirtyAndRender()
                        } label: {
                            Label(
                                watermark.hasShadow
                                    ? loc.text(es: "✓ Sombra de contraste", en: "✓ Drop Shadow")
                                    : loc.text(es: "Sombra de contraste", en: "Drop Shadow"),
                                systemImage: "shadow"
                            )
                        }

                        Button {
                            pushUndoSnapshot()
                            watermark.hasBackdropPill.toggle()
                            markDirtyAndRender()
                        } label: {
                            Label(
                                watermark.hasBackdropPill
                                    ? loc.text(es: "✓ Fondo semitransparente", en: "✓ Pill Backdrop")
                                    : loc.text(es: "Fondo semitransparente", en: "Pill Backdrop"),
                                systemImage: "capsule.fill"
                            )
                        }

                        Menu(loc.text(es: "Opacidad (\(Int((watermark.opacity * 100).rounded()))%)", en: "Opacity (\(Int((watermark.opacity * 100).rounded()))%)")) {
                            ForEach([30, 50, 75, 90, 100], id: \.self) { pct in
                                Button("\(pct)%") {
                                    pushUndoSnapshot()
                                    watermark.opacity = Double(pct) / 100.0
                                    markDirtyAndRender()
                                }
                            }
                        }
                    }
                }
            }

            PreviewRibbonDivider()

            // Transformaciones: Rotar, Voltear, Recortar y Redimensionar
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                PreviewRibbonIconButton(
                    "rotate.left",
                    accentColor: accent,
                    help: loc.text(es: "Rotar 90° a la izquierda (⌘L)", en: "Rotate 90° Left (⌘L)"),
                    disabled: disabled
                ) {
                    applyRotate(.left90)
                }

                PreviewRibbonIconButton(
                    "rotate.right",
                    accentColor: accent,
                    help: loc.text(es: "Rotar 90° a la derecha (⌘R)", en: "Rotate 90° Right (⌘R)"),
                    disabled: disabled
                ) {
                    applyRotate(.right90)
                }

                PreviewRibbonIconButton(
                    "arrow.triangle.2.circlepath",
                    accentColor: accent,
                    help: loc.text(es: "Rotar 180°", en: "Rotate 180°"),
                    disabled: disabled
                ) {
                    applyRotate(.rotate180)
                }

                PreviewRibbonIconButton(
                    "arrow.left.and.right.righttriangle.left.righttriangle.right",
                    accentColor: accent,
                    help: loc.text(es: "Voltear horizontalmente", en: "Flip Horizontal"),
                    disabled: disabled
                ) {
                    applyFlip(horizontal: true)
                }

                PreviewRibbonIconButton(
                    "arrow.up.and.down.righttriangle.up.righttriangle.down",
                    accentColor: accent,
                    help: loc.text(es: "Voltear verticalmente", en: "Flip Vertical"),
                    disabled: disabled
                ) {
                    applyFlip(horizontal: false)
                }

                PreviewRibbonMenu(
                    loc.text(es: "Recortar", en: "Crop"),
                    systemName: "crop",
                    accentColor: accent,
                    help: loc.text(es: "Recortar según relación de aspecto o márgenes", en: "Crop by aspect ratio or trim margin"),
                    disabled: disabled
                ) {
                    ForEach(ImageCropPreset.allCases) { preset in
                        Button {
                            applyCrop(preset)
                        } label: {
                            Label(preset.localizedTitle(using: loc), systemImage: preset.symbolName)
                        }
                    }
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Tamaño", en: "Resize"),
                    systemName: "arrow.up.left.and.down.right.magnifyingglass",
                    variant: showResizePopover ? .active : .standard,
                    accentColor: accent,
                    help: loc.text(es: "Redimensionar escala (50%, 75%, 150% o píxeles personalizados)", en: "Resize / Scale (50%, 75%, 150% or custom px)"),
                    disabled: disabled
                ) {
                    prepareResizeInputs()
                    showResizePopover.toggle()
                }
                .popover(isPresented: $showResizePopover, arrowEdge: .bottom) {
                    resizePopoverContent
                }
            }

            PreviewRibbonDivider()

            // Ajustes CoreImage (Brillo, Contraste, Saturación, Nitidez, Exposición, Calidez)
            PreviewRibbonPillButton(
                loc.text(es: "Ajustes", en: "Adjust"),
                systemName: "slider.horizontal.3",
                variant: (showAdjustmentsPopover || !adjustments.isDefault) ? .active : .standard,
                accentColor: accent,
                badgeDot: adjustments.isDefault ? nil : PreviewRibbonPalette.dirtyIndicatorColor,
                help: loc.text(es: "Brillo, Contraste, Saturación, Nitidez, Exposición y Calidez", en: "Brightness, Contrast, Saturation, Sharpness, Exposure & Warmth"),
                disabled: disabled
            ) {
                showAdjustmentsPopover.toggle()
            }
            .popover(isPresented: $showAdjustmentsPopover, arrowEdge: .bottom) {
                adjustmentsPopoverContent
            }

            PreviewRibbonToggleButton(
                "wand.and.stars",
                title: loc.text(es: "Auto", en: "Auto"),
                isOn: adjustments.autoEnhanced,
                accentColor: accent,
                help: loc.text(es: "Mejora automática inteligente (CoreImage)", en: "Auto-Enhance (CoreImage)"),
                disabled: disabled
            ) {
                toggleAutoEnhance()
            }

            PreviewRibbonMenu(
                creativeFilter == .none ? loc.text(es: "Filtros", en: "Filters") : creativeFilter.localizedTitle(using: loc),
                systemName: "camera.filters",
                active: creativeFilter != .none,
                accentColor: accent,
                help: loc.text(es: "Filtros creativos (Mono, Sepia, Noir, Invertir, Viñeta, Desenfoque)", en: "Creative Filters (Mono, Sepia, Noir, Invert, Vignette, Blur)"),
                disabled: disabled
            ) {
                ForEach(ImageCreativeFilter.allCases) { filterOption in
                    Button {
                        selectCreativeFilter(filterOption)
                    } label: {
                        HStack {
                            Label(filterOption.localizedTitle(using: loc), systemImage: filterOption.symbolName)
                            if creativeFilter == filterOption {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            PreviewRibbonDivider()

            // Acciones inteligentes (Vision & Privacidad)
            PreviewRibbonPillButton(
                loc.text(es: "Sin fondo", en: "Remove BG"),
                systemName: "person.and.background.dotted",
                accentColor: accent,
                help: loc.text(es: "Eliminar fondo usando Apple Vision (no destructivo hasta Guardar)", en: "Remove background using Apple Vision (non-destructive until Save)"),
                disabled: disabled
            ) {
                runRemoveBackground()
            }

            PreviewRibbonPillButton(
                "OCR",
                systemName: "text.viewfinder",
                variant: showOCRPopover ? .active : .standard,
                accentColor: accent,
                help: loc.text(es: "Extraer y copiar texto de la imagen (Vision OCR)", en: "Extract & copy text from image (Vision OCR)"),
                disabled: disabled
            ) {
                runOCRExtraction()
            }
            .popover(isPresented: $showOCRPopover, arrowEdge: .bottom) {
                ocrPopoverContent
            }

            PreviewRibbonToggleButton(
                "shield.lefthalf.filled",
                title: loc.text(es: "EXIF", en: "EXIF"),
                isOn: stripMetadataOnSave,
                accentColor: accent,
                help: loc.text(es: "Limpiar metadatos EXIF/GPS al guardar", en: "Strip EXIF/GPS metadata on save"),
                disabled: disabled
            ) {
                markMetadataStripped()
            }

            if let onRequestConvertSheet {
                PreviewRibbonPillButton(
                    loc.text(es: "Convertir…", en: "Convert…"),
                    systemName: "photo.badge.arrow.down",
                    accentColor: accent,
                    help: loc.text(es: "Convertir formato, DPI y peso máximo", en: "Convert format, DPI & max file size"),
                    disabled: disabled
                ) {
                    onRequestConvertSheet(fileURL)
                }
            }
        }
    }

    // MARK: - Lienzo Zoomable y Desplazable

    private var canvasBackdropFill: some View {
        Group {
            switch backdropMode {
            case .checkerboard:
                Color(nsColor: .underPageBackgroundColor)
            case .dark:
                Color(red: 0.11, green: 0.11, blue: 0.12)
            case .light:
                Color(red: 0.96, green: 0.96, blue: 0.97)
            case .system:
                Color(nsColor: .underPageBackgroundColor)
            }
        }
    }

    private func imageCanvas(cgImage: CGImage) -> some View {
        let pixelW = max(1, CGFloat(cgImage.width))
        let pixelH = max(1, CGFloat(cgImage.height))
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: pixelW, height: pixelH))

        return GeometryReader { geo in
            let availW = max(80, geo.size.width - 36)
            let availH = max(80, geo.size.height - 36)
            let fitScale = min(availW / pixelW, availH / pixelH)
            let computedFitPercent = max(10, min(400, Int((fitScale * 100.0).rounded())))
            let activeScale: CGFloat = isFitToWindow ? fitScale : (CGFloat(zoomPercent) / 100.0)
            let displayW = max(16, pixelW * activeScale)
            let displayH = max(16, pixelH * activeScale)

            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                ZStack {
                    if backdropMode == .checkerboard {
                        ImageCheckerboardCanvas()
                            .frame(width: displayW, height: displayH)
                    }

                    Image(nsImage: nsImage)
                        .resizable()
                        .interpolation(activeScale >= 2.0 ? .none : .high)
                        .frame(width: displayW, height: displayH)
                }
                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 4)
                .padding(18)
                .frame(
                    minWidth: geo.size.width,
                    minHeight: geo.size.height,
                    alignment: .center
                )
            }
            .onTapGesture(count: 2) {
                if isFitToWindow {
                    isFitToWindow = false
                    zoomPercent = 100
                } else {
                    isFitToWindow = true
                }
            }
            .gesture(
                MagnifyGesture()
                    .onChanged { value in
                        let base = pinchBaseZoom ?? currentZoomDisplayPercent
                        if pinchBaseZoom == nil {
                            pinchBaseZoom = base
                        }
                        let scaled = Int((Double(base) * value.magnification).rounded())
                        isFitToWindow = false
                        zoomPercent = max(25, min(400, scaled))
                    }
                    .onEnded { _ in
                        pinchBaseZoom = nil
                    }
            )
            .onAppear {
                if lastFitPercent != computedFitPercent {
                    lastFitPercent = computedFitPercent
                }
            }
            .onChange(of: computedFitPercent) { _, newValue in
                if lastFitPercent != newValue {
                    lastFitPercent = newValue
                }
            }
        }
    }

    // MARK: - Popover: Ajustes CoreImage

    private var adjustmentsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    loc.text(es: "Ajustes de Imagen", en: "Image Adjustments"),
                    systemImage: "slider.horizontal.3"
                )
                .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button(loc.text(es: "Restablecer", en: "Reset")) {
                    pushUndoSnapshot()
                    adjustments = ImageAdjustments()
                    markDirtyAndRender()
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11.5, weight: .medium))
                .disabled(adjustments.isDefault)
            }

            Divider()

            adjustmentSliderRow(
                title: loc.text(es: "Brillo", en: "Brightness"),
                valueText: String(format: "%+.0f%%", adjustments.brightness * 200.0),
                value: Binding(
                    get: { adjustments.brightness },
                    set: {
                        adjustments.brightness = $0
                        markDirtyAndRender(debounced: true)
                    }
                ),
                range: -0.5...0.5,
                onEditingStart: { pushUndoSnapshot() }
            )

            adjustmentSliderRow(
                title: loc.text(es: "Contraste", en: "Contrast"),
                valueText: String(format: "%.0f%%", adjustments.contrast * 100.0),
                value: Binding(
                    get: { adjustments.contrast },
                    set: {
                        adjustments.contrast = $0
                        markDirtyAndRender(debounced: true)
                    }
                ),
                range: 0.5...2.0,
                onEditingStart: { pushUndoSnapshot() }
            )

            adjustmentSliderRow(
                title: loc.text(es: "Saturación", en: "Saturation"),
                valueText: String(format: "%.0f%%", adjustments.saturation * 100.0),
                value: Binding(
                    get: { adjustments.saturation },
                    set: {
                        adjustments.saturation = $0
                        markDirtyAndRender(debounced: true)
                    }
                ),
                range: 0.0...2.0,
                onEditingStart: { pushUndoSnapshot() }
            )

            adjustmentSliderRow(
                title: loc.text(es: "Nitidez", en: "Sharpness"),
                valueText: String(format: "%.0f%%", adjustments.sharpness * 50.0),
                value: Binding(
                    get: { adjustments.sharpness },
                    set: {
                        adjustments.sharpness = $0
                        markDirtyAndRender(debounced: true)
                    }
                ),
                range: 0.0...2.0,
                onEditingStart: { pushUndoSnapshot() }
            )

            adjustmentSliderRow(
                title: loc.text(es: "Exposición", en: "Exposure"),
                valueText: String(format: "%+.2f EV", adjustments.exposure),
                value: Binding(
                    get: { adjustments.exposure },
                    set: {
                        adjustments.exposure = $0
                        markDirtyAndRender(debounced: true)
                    }
                ),
                range: -2.0...2.0,
                onEditingStart: { pushUndoSnapshot() }
            )

            adjustmentSliderRow(
                title: loc.text(es: "Calidez / Temp.", en: "Warmth / Temp"),
                valueText: String(format: "%+.0f%%", adjustments.warmth * 100.0),
                value: Binding(
                    get: { adjustments.warmth },
                    set: {
                        adjustments.warmth = $0
                        markDirtyAndRender(debounced: true)
                    }
                ),
                range: -1.0...1.0,
                onEditingStart: { pushUndoSnapshot() }
            )
        }
        .padding(14)
        .frame(width: 290)
    }

    private func adjustmentSliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        onEditingStart: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                Spacer()
                Text(valueText)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, onEditingChanged: { editing in
                if editing {
                    onEditingStart()
                }
            })
            .controlSize(.small)
            .tint(accent)
        }
    }

    // MARK: - Popover: Redimensionar / Escalar

    private var resizePopoverContent: some View {
        let currentW = baseImage?.width ?? metadata.width
        let currentH = baseImage?.height ?? metadata.height

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    loc.text(es: "Redimensionar imagen", en: "Resize / Scale Image"),
                    systemImage: "arrow.up.left.and.down.right.magnifyingglass"
                )
                .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text("\(currentW)×\(currentH) px")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // Presets rápidos de escala
            HStack(spacing: 6) {
                ForEach([50, 75, 150], id: \.self) { pct in
                    Button("\(pct)%") {
                        applyResizePercent(pct)
                        showResizePopover = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Divider()

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc.text(es: "Ancho (px)", en: "Width (px)"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("1920", text: $resizeWidthInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 96)
                        .onChange(of: resizeWidthInput) { _, newValue in
                            guard !isSyncingResizeFields, resizeLockAspect,
                                  let w = Int(newValue), w > 0, currentW > 0 else { return }
                            isSyncingResizeFields = true
                            let ratio = Double(currentH) / Double(currentW)
                            resizeHeightInput = "\(max(1, Int((Double(w) * ratio).rounded())))"
                            isSyncingResizeFields = false
                        }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(loc.text(es: "Alto (px)", en: "Height (px)"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("1080", text: $resizeHeightInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 96)
                        .onChange(of: resizeHeightInput) { _, newValue in
                            guard !isSyncingResizeFields, resizeLockAspect,
                                  let h = Int(newValue), h > 0, currentH > 0 else { return }
                            isSyncingResizeFields = true
                            let ratio = Double(currentW) / Double(currentH)
                            resizeWidthInput = "\(max(1, Int((Double(h) * ratio).rounded())))"
                            isSyncingResizeFields = false
                        }
                }
            }

            Toggle(
                loc.text(es: "Mantener proporción", en: "Lock aspect ratio"),
                isOn: $resizeLockAspect
            )
            .font(.system(size: 11.5))

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    showResizePopover = false
                }
                .controlSize(.small)

                Button(loc.text(es: "Aplicar", en: "Apply")) {
                    if let w = Int(resizeWidthInput), let h = Int(resizeHeightInput), w > 0, h > 0 {
                        applyResizeDimensions(width: w, height: h)
                        showResizePopover = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled((Int(resizeWidthInput) ?? 0) <= 0 || (Int(resizeHeightInput) ?? 0) <= 0)
            }
        }
        .padding(14)
        .frame(width: 256)
    }

    // MARK: - Popover: Inspector de Colores, EXIF y Resolución

    private var inspectorPopoverContent: some View {
        let currentW = displayedCGImage?.width ?? metadata.width
        let currentH = displayedCGImage?.height ?? metadata.height

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(
                        loc.text(es: "Inspector de Imagen", en: "Image Inspector"),
                        systemImage: "info.circle.fill"
                    )
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(accent)
                    Spacer()
                    Button(loc.text(es: "Copiar todo", en: "Copy All")) {
                        copyDimensionsAndInfo()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11, weight: .medium))
                }

                Divider()

                inspectorSection(loc.text(es: "Resolución y Color", en: "Resolution & Color")) {
                    inspectorRow(loc.text(es: "Dimensiones", en: "Dimensions"), "\(currentW) × \(currentH) px (\(metadata.megapixelsText))")
                    inspectorRow(loc.text(es: "Relación", en: "Aspect Ratio"), metadata.aspectRatioText)
                    inspectorRow(loc.text(es: "Resolución", en: "DPI"), "\(metadata.dpiWidth) × \(metadata.dpiHeight) DPI")
                    inspectorRow(loc.text(es: "Espacio de color", en: "Color Space"), "\(metadata.colorModel) · \(metadata.profileName)")
                    inspectorRow(loc.text(es: "Profundidad", en: "Bit Depth"), "\(metadata.bitDepth)-bit · " + (metadata.hasAlpha ? loc.text(es: "Con transparencia", en: "Alpha channel") : loc.text(es: "Opaca", en: "Opaque")))
                    if metadata.fileSizeBytes > 0 {
                        inspectorRow(
                            loc.text(es: "Tamaño en disco", en: "File Size"),
                            ByteCountFormatter.string(fromByteCount: metadata.fileSizeBytes, countStyle: .file)
                        )
                    }
                }

                if !metadata.dominantColors.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text(loc.text(es: "Paleta dominante (clic para copiar Hex)", en: "Dominant Palette (click to copy Hex)"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(metadata.dominantColors) { sample in
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString("#\(sample.hex)", forType: .string)
                                    showStatus(loc.text(es: "Color #\(sample.hex) copiado", en: "Copied #\(sample.hex)"))
                                } label: {
                                    VStack(spacing: 3) {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(sample.color)
                                            .frame(width: 34, height: 24)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                                            )
                                        Text("#\(sample.hex)")
                                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .help(loc.text(es: "Copiar #\(sample.hex)", en: "Copy #\(sample.hex)"))
                            }
                        }
                    }
                }

                if metadata.hasPrivateEXIF {
                    Divider()
                    inspectorSection(loc.text(es: "Metadatos EXIF / Cámara", en: "EXIF & Camera Metadata")) {
                        if let make = metadata.cameraMake, let model = metadata.cameraModel {
                            inspectorRow(loc.text(es: "Cámara", en: "Camera"), "\(make) \(model)")
                        } else if let model = metadata.cameraModel ?? metadata.cameraMake {
                            inspectorRow(loc.text(es: "Cámara", en: "Camera"), model)
                        }
                        if let lens = metadata.lensModel {
                            inspectorRow(loc.text(es: "Lente", en: "Lens"), lens)
                        }
                        let exposureSummary = [metadata.focalLength, metadata.aperture, metadata.shutterSpeed, metadata.iso]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                        if !exposureSummary.isEmpty {
                            inspectorRow(loc.text(es: "Exposición", en: "Exposure"), exposureSummary)
                        }
                        if let date = metadata.dateTaken {
                            inspectorRow(loc.text(es: "Fecha", en: "Date Taken"), date)
                        }
                        if let gps = metadata.gpsCoordinates {
                            inspectorRow("GPS", gps)
                        }
                        if let sw = metadata.software {
                            inspectorRow("Software", sw)
                        }
                    }
                }
            }
            .padding(14)
        }
        .frame(minWidth: 310, maxWidth: 310, maxHeight: 420)
    }

    private func inspectorSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func inspectorRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    // MARK: - Popover: Extracción de Texto (Vision OCR)

    private var ocrPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    loc.text(es: "Texto detectado (OCR)", en: "Extracted Text (OCR)"),
                    systemImage: "text.viewfinder"
                )
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(accent)

                Spacer()

                if !ocrExtractedText.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(ocrExtractedText, forType: .string)
                        showStatus(loc.text(es: "Texto OCR copiado", en: "OCR text copied"))
                    } label: {
                        Label(loc.text(es: "Copiar", en: "Copy"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.small)
                }
            }

            Divider()

            if isRunningOCR {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(loc.text(es: "Reconociendo texto en la imagen…", en: "Recognizing text in image…"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            } else if ocrExtractedText.isEmpty {
                Text(loc.text(
                    es: "No se detectó texto legible en esta imagen.",
                    en: "No readable text was detected in this image."
                ))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .center)
            } else {
                ScrollView {
                    Text(ocrExtractedText)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(maxHeight: 240)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )

                Text(
                    loc.text(
                        es: "\(ocrExtractedText.count) caracteres detectados",
                        en: "\(ocrExtractedText.count) characters detected"
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    // MARK: - Carga Inicial y Pipeline de Renderizado No Destructivo

    private func loadImageFromDisk() async {
        renderTask?.cancel()
        isLoading = true
        loadError = nil
        undoStack = []
        redoStack = []
        adjustments = ImageAdjustments()
        creativeFilter = .none
        watermark = ImageTextWatermark()
        stripMetadataOnSave = false
        hasUnsavedChanges = false
        isComparingOriginal = false
        isFitToWindow = true
        zoomPercent = 100
        ocrExtractedText = ""

        let targetURL = fileURL
        let result = await Task.detached(priority: .userInitiated) { () -> Result<ImageProcessingEngine.LoadedImagePayload, Error> in
            do {
                let payload = try ImageProcessingEngine.loadImage(from: targetURL)
                return .success(payload)
            } catch {
                return .failure(error)
            }
        }.value

        switch result {
        case .success(let payload):
            originalImage = payload.uprightImage
            baseImage = payload.uprightImage
            renderedImage = payload.uprightImage
            metadata = payload.metadata
            backdropMode = payload.metadata.hasAlpha ? .checkerboard : .system
            loadError = nil
        case .failure(let error):
            originalImage = nil
            baseImage = nil
            renderedImage = nil
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func markDirtyAndRender(debounced: Bool = false) {
        hasUnsavedChanges = true
        isComparingOriginal = false
        scheduleRender(debounced: debounced)
    }

    private func scheduleRender(debounced: Bool = false) {
        renderTask?.cancel()
        guard let currentBase = baseImage else { return }
        let sendableBase = SendableCGImage(cgImage: currentBase)
        let currentAdjustments = adjustments
        let currentFilter = creativeFilter
        let currentWatermark = watermark

        renderTask = Task { @MainActor in
            if debounced {
                try? await Task.sleep(for: .milliseconds(45))
                if Task.isCancelled { return }
            }

            let filteredSendable = await Task.detached(priority: .userInitiated) { () -> SendableCGImage in
                let processed = ImageProcessingEngine.applyPipeline(
                    baseImage: sendableBase.cgImage,
                    adjustments: currentAdjustments,
                    filter: currentFilter
                )
                return SendableCGImage(cgImage: processed)
            }.value

            if Task.isCancelled { return }

            let finalCG = currentWatermark.hasVisibleText
                ? ImageProcessingEngine.renderWatermark(onto: filteredSendable.cgImage, watermark: currentWatermark)
                : filteredSendable.cgImage

            renderedImage = finalCG
        }
    }

    private func buildSynchronousFinalImage() -> CGImage? {
        guard let currentBase = baseImage else { return originalImage }
        let processed = ImageProcessingEngine.applyPipeline(
            baseImage: currentBase,
            adjustments: adjustments,
            filter: creativeFilter
        )
        return watermark.hasVisibleText
            ? ImageProcessingEngine.renderWatermark(onto: processed, watermark: watermark)
            : processed
    }

    // MARK: - Historial Undo / Redo / Reset

    private func pushUndoSnapshot() {
        guard let currentBase = baseImage else { return }
        let snap = ImageEditorHistorySnapshot(
            baseImage: currentBase,
            adjustments: adjustments,
            filter: creativeFilter,
            watermark: watermark,
            stripMetadataOnSave: stripMetadataOnSave
        )
        undoStack.append(snap)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst(undoStack.count - maxUndoDepth)
        }
        redoStack.removeAll()
    }

    private func performUndo() {
        guard let previous = undoStack.popLast(), let currentBase = baseImage else { return }
        let currentSnap = ImageEditorHistorySnapshot(
            baseImage: currentBase,
            adjustments: adjustments,
            filter: creativeFilter,
            watermark: watermark,
            stripMetadataOnSave: stripMetadataOnSave
        )
        redoStack.append(currentSnap)

        baseImage = previous.baseImage
        adjustments = previous.adjustments
        creativeFilter = previous.filter
        watermark = previous.watermark
        stripMetadataOnSave = previous.stripMetadataOnSave
        isComparingOriginal = false
        hasUnsavedChanges = !undoStack.isEmpty
        scheduleRender()
        showStatus(loc.text(es: "Acción deshecha", en: "Undone"))
    }

    private func performRedo() {
        guard let next = redoStack.popLast(), let currentBase = baseImage else { return }
        let currentSnap = ImageEditorHistorySnapshot(
            baseImage: currentBase,
            adjustments: adjustments,
            filter: creativeFilter,
            watermark: watermark,
            stripMetadataOnSave: stripMetadataOnSave
        )
        undoStack.append(currentSnap)

        baseImage = next.baseImage
        adjustments = next.adjustments
        creativeFilter = next.filter
        watermark = next.watermark
        stripMetadataOnSave = next.stripMetadataOnSave
        isComparingOriginal = false
        hasUnsavedChanges = true
        scheduleRender()
        showStatus(loc.text(es: "Acción rehecha", en: "Redone"))
    }

    private func resetAllEdits() {
        guard let orig = originalImage else { return }
        pushUndoSnapshot()
        baseImage = orig
        adjustments = ImageAdjustments()
        creativeFilter = .none
        watermark = ImageTextWatermark()
        stripMetadataOnSave = false
        isComparingOriginal = false
        hasUnsavedChanges = false
        scheduleRender()
        showStatus(loc.text(es: "Imagen restablecida al original", en: "Reset to original"))
    }

    // MARK: - Transformaciones, Recorte, Redimensionado y Filtros

    private func applyRotate(_ rotation: QuickActionImageRotation) {
        guard let currentBase = baseImage else { return }
        pushUndoSnapshot()
        baseImage = ImageProcessingEngine.rotate(currentBase, rotation: rotation)
        markDirtyAndRender()
        let msg: String = {
            switch rotation {
            case .left90: return loc.text(es: "Rotada 90° izquierda", en: "Rotated 90° left")
            case .right90: return loc.text(es: "Rotada 90° derecha", en: "Rotated 90° right")
            case .rotate180: return loc.text(es: "Rotada 180°", en: "Rotated 180°")
            }
        }()
        showStatus(msg)
    }

    private func applyFlip(horizontal: Bool) {
        guard let currentBase = baseImage else { return }
        pushUndoSnapshot()
        baseImage = ImageProcessingEngine.flip(currentBase, horizontal: horizontal)
        markDirtyAndRender()
        showStatus(
            horizontal
                ? loc.text(es: "Volteada horizontalmente", en: "Flipped horizontally")
                : loc.text(es: "Volteada verticalmente", en: "Flipped vertically")
        )
    }

    private func applyCrop(_ preset: ImageCropPreset) {
        guard let currentBase = baseImage else { return }
        pushUndoSnapshot()
        baseImage = ImageProcessingEngine.crop(currentBase, preset: preset)
        markDirtyAndRender()
        showStatus(loc.text(es: "Recortada (\(preset.localizedTitle(using: loc)))", en: "Cropped (\(preset.localizedTitle(using: loc)))"))
    }

    private func prepareResizeInputs() {
        let w = baseImage?.width ?? metadata.width
        let h = baseImage?.height ?? metadata.height
        isSyncingResizeFields = true
        resizeWidthInput = "\(w)"
        resizeHeightInput = "\(h)"
        isSyncingResizeFields = false
    }

    private func applyResizePercent(_ percent: Int) {
        guard let currentBase = baseImage else { return }
        let factor = Double(percent) / 100.0
        let newW = max(1, Int((Double(currentBase.width) * factor).rounded()))
        let newH = max(1, Int((Double(currentBase.height) * factor).rounded()))
        applyResizeDimensions(width: newW, height: newH)
    }

    private func applyResizeDimensions(width: Int, height: Int) {
        guard let currentBase = baseImage else { return }
        pushUndoSnapshot()
        baseImage = ImageProcessingEngine.resize(currentBase, width: width, height: height)
        markDirtyAndRender()
        showStatus(loc.text(es: "Redimensionada a \(width)×\(height) px", en: "Resized to \(width)×\(height) px"))
    }

    private func toggleAutoEnhance() {
        pushUndoSnapshot()
        adjustments.autoEnhanced.toggle()
        markDirtyAndRender()
        showStatus(
            adjustments.autoEnhanced
                ? loc.text(es: "Mejora automática activada", en: "Auto-Enhance enabled")
                : loc.text(es: "Mejora automática desactivada", en: "Auto-Enhance disabled")
        )
    }

    private func selectCreativeFilter(_ filter: ImageCreativeFilter) {
        guard creativeFilter != filter else { return }
        pushUndoSnapshot()
        creativeFilter = filter
        markDirtyAndRender()
        showStatus(loc.text(es: "Filtro: \(filter.localizedTitle(using: loc))", en: "Filter: \(filter.localizedTitle(using: loc))"))
    }

    private func markMetadataStripped() {
        pushUndoSnapshot()
        stripMetadataOnSave.toggle()
        hasUnsavedChanges = true
        showStatus(
            stripMetadataOnSave
                ? loc.text(es: "Metadatos EXIF/GPS se limpiarán al guardar", en: "EXIF/GPS metadata will be stripped on save")
                : loc.text(es: "Conservación de metadatos restaurada", en: "Metadata preservation restored")
        )
    }

    // MARK: - Vision IA: Eliminar Fondo y OCR

    private func runRemoveBackground() {
        guard !isProcessingAction, let currentBase = baseImage else { return }
        isProcessingAction = true
        let sendable = SendableCGImage(cgImage: currentBase)

        Task { @MainActor in
            defer { isProcessingAction = false }
            let result = await Task.detached(priority: .userInitiated) { () -> Result<SendableCGImage, Error> in
                do {
                    let output = try ImageProcessingEngine.removeBackground(from: sendable)
                    return .success(output)
                } catch {
                    return .failure(error)
                }
            }.value

            switch result {
            case .success(let masked):
                pushUndoSnapshot()
                baseImage = masked.cgImage
                metadata.hasAlpha = true
                backdropMode = .checkerboard
                markDirtyAndRender()
                showStatus(loc.text(es: "Fondo eliminado (guardá en PNG para conservar transparencia)", en: "Background removed (save as PNG to keep transparency)"))
            case .failure(let error):
                showStatus(error.localizedDescription, isError: true)
            }
        }
    }

    private func runOCRExtraction() {
        guard let currentImage = buildSynchronousFinalImage() else { return }
        showOCRPopover = true
        isRunningOCR = true
        ocrExtractedText = ""
        let sendable = SendableCGImage(cgImage: currentImage)

        Task { @MainActor in
            defer { isRunningOCR = false }
            let result = await Task.detached(priority: .userInitiated) { () -> Result<String, Error> in
                do {
                    let text = try ImageProcessingEngine.recognizeText(from: sendable)
                    return .success(text)
                } catch {
                    return .failure(error)
                }
            }.value

            switch result {
            case .success(let text):
                ocrExtractedText = text
                if !text.isEmpty {
                    showStatus(loc.text(es: "Texto extraído (\(text.count) caracteres)", en: "Extracted text (\(text.count) chars)"))
                }
            case .failure(let error):
                showStatus(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Guardado (⌘S), Guardar como… (⇧⌘S), Exportar PDF e Imprimir (⌘P)

    private func saveInPlaceOrPrompt() {
        guard canWriteDirectlyToOriginal else {
            saveAsPanel()
            return
        }
        guard let finalImage = buildSynchronousFinalImage() else { return }
        let format = ImageExportFormat.from(url: fileURL)
        do {
            let data = try ImageProcessingEngine.encode(
                finalImage,
                format: format,
                quality: 0.92,
                dpi: metadata.dpiWidth,
                stripMetadata: stripMetadataOnSave
            )
            try data.write(to: fileURL, options: .atomic)
            originalImage = finalImage
            baseImage = finalImage
            renderedImage = finalImage
            adjustments = ImageAdjustments()
            creativeFilter = .none
            watermark = ImageTextWatermark()
            undoStack.removeAll()
            redoStack.removeAll()
            hasUnsavedChanges = false
            metadata.width = finalImage.width
            metadata.height = finalImage.height
            metadata.fileSizeBytes = Int64(data.count)
            metadata.dominantColors = ImageProcessingEngine.extractDominantColors(from: finalImage, count: 6)
            if stripMetadataOnSave {
                metadata.hasPrivateEXIF = false
                metadata.gpsCoordinates = nil
                metadata.cameraMake = nil
                metadata.cameraModel = nil
                metadata.lensModel = nil
                metadata.software = nil
            }
            onFileSaved?(fileURL)
            showStatus(loc.text(es: "Imagen guardada", en: "Image saved"))
        } catch {
            showStatus(error.localizedDescription, isError: true)
        }
    }

    private func saveAsPanel() {
        guard let finalImage = buildSynchronousFinalImage() else { return }
        let defaultFormat: ImageExportFormat = metadata.hasAlpha ? .png : ImageExportFormat.from(url: fileURL)
        let accessory = ImageSavePanelAccessoryController(
            initialFormat: defaultFormat,
            initialStripMetadata: stripMetadataOnSave
        )

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.directoryURL = fileURL.deletingLastPathComponent()
        panel.allowedContentTypes = [defaultFormat.utType]
        let stem = fileURL.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem)_edited.\(defaultFormat.fileExtension)"
        panel.title = loc.text(es: "Guardar imagen como…", en: "Save Image As…")
        accessory.savePanel = panel
        panel.accessoryView = accessory.makeAccessoryView()

        let response = panel.runModal()
        guard response == .OK, let destinationURL = panel.url else { return }

        do {
            let data = try ImageProcessingEngine.encode(
                finalImage,
                format: accessory.selectedFormat,
                quality: accessory.quality,
                dpi: metadata.dpiWidth,
                stripMetadata: accessory.stripMetadata
            )
            try data.write(to: destinationURL, options: .atomic)
            if destinationURL.standardizedFileURL == fileURL.standardizedFileURL {
                originalImage = finalImage
                baseImage = finalImage
                renderedImage = finalImage
                adjustments = ImageAdjustments()
                creativeFilter = .none
                watermark = ImageTextWatermark()
                undoStack.removeAll()
                redoStack.removeAll()
                hasUnsavedChanges = false
                metadata.width = finalImage.width
                metadata.height = finalImage.height
                metadata.fileSizeBytes = Int64(data.count)
            }
            onFileSaved?(destinationURL)
            showStatus(loc.text(es: "Guardada como \(destinationURL.lastPathComponent)", en: "Saved as \(destinationURL.lastPathComponent)"))
        } catch {
            showStatus(error.localizedDescription, isError: true)
        }
    }

    private func exportAsSinglePagePDF() {
        guard let finalImage = buildSynchronousFinalImage() else { return }
        let nsImage = NSImage(cgImage: finalImage, size: NSSize(width: finalImage.width, height: finalImage.height))
        guard let page = PDFPage(image: nsImage) else {
            showStatus(loc.text(es: "No se pudo generar la página PDF", en: "Could not create PDF page"), isError: true)
            return
        }

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.pdf]
        panel.directoryURL = fileURL.deletingLastPathComponent()
        panel.nameFieldStringValue = "\(fileURL.deletingPathExtension().lastPathComponent).pdf"
        panel.title = loc.text(es: "Exportar imagen como PDF", en: "Export Image as PDF")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        let pdfDoc = PDFDocument()
        pdfDoc.insert(page, at: 0)
        if pdfDoc.write(to: destURL) {
            onFileSaved?(destURL)
            showStatus(loc.text(es: "PDF exportado: \(destURL.lastPathComponent)", en: "Exported PDF: \(destURL.lastPathComponent)"))
        } else {
            showStatus(loc.text(es: "No se pudo escribir el PDF", en: "Could not write PDF file"), isError: true)
        }
    }

    private func printCurrentImage() {
        guard let finalImage = buildSynchronousFinalImage() else { return }
        let nsImage = NSImage(cgImage: finalImage, size: NSSize(width: finalImage.width, height: finalImage.height))
        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .fit
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = true

        let printable = printInfo.imageablePageBounds.size
        let targetSize = (printable.width > 0 && printable.height > 0) ? printable : NSSize(width: 540, height: 720)
        let imageView = NSImageView(frame: NSRect(origin: .zero, size: targetSize))
        imageView.image = nsImage
        imageView.imageScaling = .scaleProportionallyDown

        let op = NSPrintOperation(view: imageView, printInfo: printInfo)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        if let window = NSApp.keyWindow {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }

    // MARK: - Acciones de Copiado

    private func copyRenderedImageToClipboard() {
        guard let finalImage = buildSynchronousFinalImage() else { return }
        do {
            let pngData = try ImageProcessingEngine.encode(finalImage, format: .png, quality: 1.0, dpi: metadata.dpiWidth)
            let tiffData = try? ImageProcessingEngine.encode(finalImage, format: .tiff, quality: 1.0, dpi: metadata.dpiWidth)
            let item = NSPasteboardItem()
            item.setData(pngData, forType: .png)
            if let tiffData {
                item.setData(tiffData, forType: .tiff)
            }
            if !hasUnsavedChanges {
                item.setString(fileURL.standardizedFileURL.absoluteString, forType: .fileURL)
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([item])
            showStatus(
                hasUnsavedChanges
                    ? loc.text(es: "Imagen editada copiada", en: "Edited image copied")
                    : loc.text(es: "Imagen copiada", en: "Image copied")
            )
        } catch {
            showStatus(error.localizedDescription, isError: true)
        }
    }

    private func copyImageAndFile() {
        if !hasUnsavedChanges, let onCopyOriginalFileWithMode {
            onCopyOriginalFileWithMode(fileURL, .imageAndFile)
            showStatus(loc.text(es: "Imagen y archivo copiados", en: "Image & file copied"))
        } else {
            copyRenderedImageToClipboard()
        }
    }

    private func copyBase64DataURI() {
        guard let finalImage = buildSynchronousFinalImage() else { return }
        do {
            let pngData = try ImageProcessingEngine.encode(finalImage, format: .png, quality: 1.0, dpi: metadata.dpiWidth)
            let dataURI = "data:image/png;base64,\(pngData.base64EncodedString())"
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(dataURI, forType: .string)
            showStatus(loc.text(es: "Base64 Data URI copiado", en: "Base64 Data URI copied"))
        } catch {
            showStatus(error.localizedDescription, isError: true)
        }
    }

    private func copyDimensionsAndInfo() {
        let w = displayedCGImage?.width ?? metadata.width
        let h = displayedCGImage?.height ?? metadata.height
        let sizeStr = metadata.fileSizeBytes > 0
            ? ByteCountFormatter.string(fromByteCount: metadata.fileSizeBytes, countStyle: .file)
            : "—"
        var lines: [String] = [
            "\(fileURL.lastPathComponent)",
            "\(w) × \(h) px (\(metadata.megapixelsText), \(metadata.aspectRatioText))",
            "\(sizeStr) · \(metadata.profileName) · \(metadata.dpiWidth) DPI"
        ]
        if let camera = [metadata.cameraMake, metadata.cameraModel].compactMap({ $0 }).joined(separator: " ").nilIfEmpty {
            lines.append("Camera: \(camera)")
        }
        if let gps = metadata.gpsCoordinates {
            lines.append("GPS: \(gps)")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        showStatus(loc.text(es: "Información de imagen copiada", en: "Image info copied"))
    }

    private func copyFilePath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(fileURL.path, forType: .string)
        showStatus(loc.text(es: "Ruta copiada", en: "File path copied"))
    }

    // MARK: - Zoom y Lienzo

    private func zoomIn() {
        let current = currentZoomDisplayPercent
        isFitToWindow = false
        if let next = Self.zoomPresets.first(where: { $0 > current }) {
            zoomPercent = next
        } else {
            zoomPercent = min(400, current + 25)
        }
    }

    private func zoomOut() {
        let current = currentZoomDisplayPercent
        isFitToWindow = false
        if let prev = Self.zoomPresets.last(where: { $0 < current }) {
            zoomPercent = prev
        } else {
            zoomPercent = max(25, current - 25)
        }
    }

    private func selectZoomPercent(_ value: Int) {
        isFitToWindow = false
        zoomPercent = max(25, min(400, value))
    }

    private func zoomToFit() {
        isFitToWindow = true
    }

    private func toggleCheckerboardBackdrop() {
        backdropMode = (backdropMode == .checkerboard) ? .dark : .checkerboard
    }

    // MARK: - Atajos de Teclado Internos

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.shift, .command, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        let responder = NSApp.keyWindow?.firstResponder
        let isEditingTextField = (responder is NSTextView) || (responder is NSText)

        if flags == .command {
            switch key {
            case "s":
                saveInPlaceOrPrompt()
                return true
            case "p":
                printCurrentImage()
                return true
            case "+", "=":
                zoomIn()
                return true
            case "-":
                zoomOut()
                return true
            case "0":
                zoomToFit()
                return true
            case "1":
                selectZoomPercent(100)
                return true
            case "c":
                guard !isEditingTextField else { return false }
                copyRenderedImageToClipboard()
                return true
            case "z":
                guard !isEditingTextField else { return false }
                performUndo()
                return true
            case "r":
                guard !isEditingTextField else { return false }
                applyRotate(.right90)
                return true
            case "l":
                guard !isEditingTextField else { return false }
                applyRotate(.left90)
                return true
            default:
                break
            }
        } else if flags == [.command, .shift] {
            switch key {
            case "s":
                saveAsPanel()
                return true
            case "z":
                guard !isEditingTextField else { return false }
                performRedo()
                return true
            default:
                break
            }
        }

        return false
    }

    // MARK: - Feedback Transitorio

    private func showStatus(_ message: String, isError: Bool = false) {
        statusResetTask?.cancel()
        statusMessage = message
        statusIsError = isError
        statusResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(isError ? 4.0 : 2.6))
            if !Task.isCancelled {
                statusMessage = nil
                statusIsError = false
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
