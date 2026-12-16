import Foundation

// MARK: - Tipos Compartidos de Hoja de Cálculo (CSV y Excel)

public enum CSVDelimiterOption: String, CaseIterable, Identifiable, Sendable {
    case auto
    case comma
    case semicolon
    case tab
    case pipe

    public var id: String { rawValue }

    public var character: Character? {
        switch self {
        case .auto: return nil
        case .comma: return ","
        case .semicolon: return ";"
        case .tab: return "\t"
        case .pipe: return "|"
        }
    }

    public var displaySymbol: String {
        switch self {
        case .auto: return "Auto"
        case .comma: return ","
        case .semicolon: return ";"
        case .tab: return "Tab"
        case .pipe: return "|"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .auto: return loc.text(es: "Auto", en: "Auto")
        case .comma: return loc.text(es: "Coma (,)", en: "Comma (,)")
        case .semicolon: return loc.text(es: "Punto y coma (;)", en: "Semicolon (;)")
        case .tab: return loc.text(es: "Tabulación", en: "Tab")
        case .pipe: return loc.text(es: "Barra (|)", en: "Pipe (|)")
        }
    }
}

public enum SpreadsheetCellAlignment: String, Codable, Sendable, Equatable, Hashable {
    case leading
    case center
    case trailing
}

public enum SpreadsheetVerticalAlignment: String, Codable, Sendable, Equatable, Hashable {
    case top
    case middle
    case bottom
}

public enum SpreadsheetBorderStyle: String, Codable, Sendable, Equatable, Hashable {
    case none
    case thin
    case dotted
    case dashed
    case medium
    case double

    public var ooxmlValue: String? {
        switch self {
        case .none: return nil
        case .thin: return "thin"
        case .dotted: return "dotted"
        case .dashed: return "dashed"
        case .medium: return "medium"
        case .double: return "double"
        }
    }

    public static func fromOOXML(_ raw: String?) -> SpreadsheetBorderStyle {
        guard let v = raw?.lowercased(), !v.isEmpty, v != "none" else { return .none }
        switch v {
        case "double": return .double
        case "dotted", "hair": return .dotted
        case "dashed", "dashdot", "dashdotdot", "slantdashdot": return .dashed
        case "medium", "thick", "mediumdashed", "mediumdashdot", "mediumdashdotdot": return .medium
        default: return .thin
        }
    }
}

public struct SpreadsheetCellBorders: Codable, Sendable, Equatable, Hashable {
    public var top: SpreadsheetBorderStyle
    public var bottom: SpreadsheetBorderStyle
    public var left: SpreadsheetBorderStyle
    public var right: SpreadsheetBorderStyle
    public var colorHex: String?

    public init(
        top: SpreadsheetBorderStyle = .none,
        bottom: SpreadsheetBorderStyle = .none,
        left: SpreadsheetBorderStyle = .none,
        right: SpreadsheetBorderStyle = .none,
        colorHex: String? = nil
    ) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
        self.colorHex = colorHex
    }

    public var isEmpty: Bool {
        top == .none && bottom == .none && left == .none && right == .none
    }
}

public enum SpreadsheetBorderPreset: String, CaseIterable, Identifiable, Sendable {
    case allBorders
    case outsideBox
    case bottom
    case thickBottom
    case topAndDoubleBottom
    case clear

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .allBorders: return loc.text(es: "Todos los bordes", en: "All Borders")
        case .outsideBox: return loc.text(es: "Borde exterior", en: "Outside Borders")
        case .bottom: return loc.text(es: "Borde inferior", en: "Bottom Border")
        case .thickBottom: return loc.text(es: "Borde inferior grueso", en: "Thick Bottom Border")
        case .topAndDoubleBottom: return loc.text(es: "Superior e inferior doble (Contabilidad)", en: "Top & Double Bottom (Accounting)")
        case .clear: return loc.text(es: "Sin bordes", en: "No Border")
        }
    }
}

public struct SpreadsheetCellRange: Codable, Sendable, Equatable, Hashable {
    public var startRow: Int
    public var startCol: Int
    public var endRow: Int
    public var endCol: Int

    public init(startRow: Int, startCol: Int, endRow: Int, endCol: Int) {
        self.startRow = min(startRow, endRow)
        self.startCol = min(startCol, endCol)
        self.endRow = max(startRow, endRow)
        self.endCol = max(startCol, endCol)
    }

    public var rowSpan: Int { max(1, endRow - startRow + 1) }
    public var colSpan: Int { max(1, endCol - startCol + 1) }
    public var origin: SpreadsheetCellCoord { SpreadsheetCellCoord(row: startRow, col: startCol) }

    public func contains(row: Int, col: Int) -> Bool {
        row >= startRow && row <= endRow && col >= startCol && col <= endCol
    }

    public func isOrigin(row: Int, col: Int) -> Bool {
        row == startRow && col == startCol
    }

    public func overlaps(_ other: SpreadsheetCellRange) -> Bool {
        startRow <= other.endRow && endRow >= other.startRow &&
        startCol <= other.endCol && endCol >= other.startCol
    }

    public var excelRef: String {
        let a = "\(SpreadsheetTableData.excelColumnName(for: max(0, startCol)))\(startRow + 1)"
        let b = "\(SpreadsheetTableData.excelColumnName(for: max(0, endCol)))\(endRow + 1)"
        return "\(a):\(b)"
    }

    public init?(excelRef: String) {
        let parts = excelRef.split(separator: ":").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2,
              let a = Self.parseCoord(parts[0]),
              let b = Self.parseCoord(parts[1]) else {
            return nil
        }
        self.init(startRow: a.row, startCol: a.col, endRow: b.row, endCol: b.col)
    }

    private static func parseCoord(_ ref: String) -> SpreadsheetCellCoord? {
        var letters = ""
        var digits = ""
        for ch in ref {
            if ch.isLetter { letters.append(ch) }
            else if ch.isNumber { digits.append(ch) }
        }
        guard let col = SpreadsheetTableData.excelColumnIndex(from: letters),
              let rowOne = Int(digits), rowOne >= 1 else {
            return nil
        }
        return SpreadsheetCellCoord(row: rowOne - 1, col: col)
    }
}

public enum SpreadsheetConditionalRuleKind: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case positiveNegative
    case highlightDuplicates
    case top10Percent
    case heatScale

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .positiveNegative:
            return loc.text(es: "Positivos verde / Negativos rojo", en: "Positive Green / Negative Red")
        case .highlightDuplicates:
            return loc.text(es: "Resaltar valores duplicados", en: "Highlight Duplicate Values")
        case .top10Percent:
            return loc.text(es: "Top 10% más altos", en: "Top 10% Highest Values")
        case .heatScale:
            return loc.text(es: "Escala de calor (Rojo → Verde)", en: "Color Heat Scale (Red → Green)")
        }
    }
}

public struct SpreadsheetConditionalRule: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public var kind: SpreadsheetConditionalRuleKind
    public var columnIndex: Int?
    public var range: SpreadsheetCellRange?

    public init(
        id: UUID = UUID(),
        kind: SpreadsheetConditionalRuleKind,
        columnIndex: Int? = nil,
        range: SpreadsheetCellRange? = nil
    ) {
        self.id = id
        self.kind = kind
        self.columnIndex = columnIndex
        self.range = range
    }
}

public enum SpreadsheetNumberFormat: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case general
    case currency
    case accounting
    case percent
    case integer
    case twoDecimals
    case thousands
    case date
    case longDate
    case time
    case scientific
    case text

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .general: return loc.text(es: "General", en: "General")
        case .currency: return loc.text(es: "Moneda ($)", en: "Currency ($)")
        case .accounting: return loc.text(es: "Contabilidad ($ (1,234.56))", en: "Accounting ($ (1,234.56))")
        case .percent: return loc.text(es: "Porcentaje (%)", en: "Percent (%)")
        case .integer: return loc.text(es: "Entero (0)", en: "Integer (0)")
        case .twoDecimals: return loc.text(es: "2 Decimales (0.00)", en: "2 Decimals (0.00)")
        case .thousands: return loc.text(es: "Número / Miles (1,234.56)", en: "Number / Thousands (1,234.56)")
        case .date: return loc.text(es: "Fecha corta (AAAA-MM-DD)", en: "Short Date (YYYY-MM-DD)")
        case .longDate: return loc.text(es: "Fecha larga (10 jul 2026)", en: "Long Date (Jul 10, 2026)")
        case .time: return loc.text(es: "Hora (HH:mm:ss)", en: "Time (HH:mm:ss)")
        case .scientific: return loc.text(es: "Científica (0.00E+00)", en: "Scientific (0.00E+00)")
        case .text: return loc.text(es: "Texto sin formato (@)", en: "Plain Text (@)")
        }
    }

    /// Código OOXML `numFmtId` estándar aproximado para persistencia en `.xlsx`.
    public var ooxmlNumFmtId: Int {
        switch self {
        case .general: return 0
        case .integer: return 1
        case .twoDecimals: return 2
        case .thousands: return 4
        case .percent: return 10
        case .scientific: return 11
        case .date: return 14
        case .longDate: return 15
        case .time: return 21
        case .currency: return 7
        case .accounting: return 44
        case .text: return 49
        }
    }

    public static func fromOOXMLNumFmtId(_ id: Int) -> SpreadsheetNumberFormat? {
        switch id {
        case 1: return .integer
        case 2: return .twoDecimals
        case 3, 4: return .thousands
        case 9, 10: return .percent
        case 11: return .scientific
        case 14, 16, 17, 22: return .date
        case 15: return .longDate
        case 18, 19, 20, 21: return .time
        case 5, 6, 7, 8: return .currency
        case 41, 42, 43, 44: return .accounting
        case 49: return .text
        default: return nil
        }
    }

    /// Interpreta un `formatCode` personalizado de `xl/styles.xml` (fechas, monedas, porcentajes, decimales).
    public static func fromOOXMLFormatCode(_ rawCode: String) -> SpreadsheetNumberFormat? {
        if rawCode.trimmingCharacters(in: .whitespacesAndNewlines) == "@" {
            return .text
        }
        // Tomar primera sección (valores positivos) ignorando literales entre comillas y corchetes de color/locale
        let firstSection = rawCode.split(separator: ";").first.map(String.init) ?? rawCode
        var cleaned = ""
        var inQuotes = false
        var inBrackets = false
        var escaped = false
        var sawCurrencyBracket = false
        var bracketBuf = ""

        for ch in firstSection {
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" {
                escaped = true
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                continue
            }
            if inQuotes { continue }
            if ch == "[" {
                inBrackets = true
                bracketBuf = ""
                continue
            }
            if ch == "]" {
                inBrackets = false
                if bracketBuf.hasPrefix("$") && bracketBuf.count > 1 && !bracketBuf.hasPrefix("$-") {
                    sawCurrencyBracket = true
                }
                continue
            }
            if inBrackets {
                bracketBuf.append(ch)
                continue
            }
            cleaned.append(ch)
        }

        let lower = cleaned.lowercased()
        if lower.contains("%") { return .percent }
        if lower.contains("e+") || lower.contains("e-") { return .scientific }
        if sawCurrencyBracket || lower.contains("$") || lower.contains("€") || lower.contains("£") || lower.contains("¥") {
            if rawCode.contains("_(") || rawCode.contains("* ") {
                return .accounting
            }
            return .currency
        }
        // Detectar hora pura (`h:mm`, `hh:mm:ss`) sin tokens de fecha
        let hasDateToken = lower.contains("yy")
            || lower.contains("dd")
            || (lower.contains("d") && (lower.contains("m") || lower.contains("y")))
            || (lower.contains("m") && lower.contains("y"))
        let hasTimeToken = lower.contains("h") && (lower.contains(":") || lower.contains("s"))
        if hasDateToken {
            if lower.contains("mmm") { return .longDate }
            return .date
        }
        if hasTimeToken {
            return .time
        }
        if lower.contains("#,##0") || lower.contains("#,###") {
            return .thousands
        }
        if lower.contains("0.00") {
            return .twoDecimals
        }
        if lower.trimmingCharacters(in: .whitespaces) == "0" {
            return .integer
        }
        return nil
    }

    /// Convierte un número serial de fecha de Excel (sistema 1900 o 1904) a cadena ISO legible (`YYYY-MM-DD` o `YYYY-MM-DD HH:mm`).
    public static func dateString(fromExcelSerial serial: Double, use1904DateSystem: Bool = false) -> String? {
        guard serial.isFinite, serial >= 1.0, serial <= 2_958_465.0 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let epochComponents = use1904DateSystem
            ? DateComponents(year: 1904, month: 1, day: 1)
            : DateComponents(year: 1899, month: 12, day: 30)
        guard let epoch = cal.date(from: epochComponents) else { return nil }

        // Ajuste por bug histórico de Excel de 1900 (serial < 60 tiene un día extra respecto a 1899-12-30)
        let wholeDays = Int(floor(serial)) + ((!use1904DateSystem && serial < 60) ? 1 : 0)
        let fraction = serial - floor(serial)
        guard let date = cal.date(byAdding: .day, value: wholeDays, to: epoch) else { return nil }
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }

        if fraction > 0.0005 {
            let totalMinutes = Int((fraction * 24.0 * 60.0).rounded())
            let hh = (totalMinutes / 60) % 24
            let mm = totalMinutes % 60
            return String(format: "%04d-%02d-%02d %02d:%02d", y, m, d, hh, mm)
        }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func longDateString(fromExcelSerial serial: Double, use1904DateSystem: Bool = false) -> String? {
        guard let iso = dateString(fromExcelSerial: serial, use1904DateSystem: use1904DateSystem) else { return nil }
        return longDateString(fromISO: iso)
    }

    public static func longDateString(fromISO iso: String) -> String? {
        let datePart = iso.split(separator: " ").first.map(String.init) ?? iso
        let segs = datePart.split(separator: "-")
        guard segs.count == 3, let y = Int(segs[0]), let m = Int(segs[1]), let d = Int(segs[2]),
              m >= 1, m <= 12, d >= 1, d <= 31 else {
            return nil
        }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(months[m - 1]) \(d), \(y)"
    }

    public static func timeString(fromExcelSerial serial: Double) -> String? {
        guard serial.isFinite, serial >= 0 else { return nil }
        let fraction = serial - floor(serial)
        let totalSeconds = Int((fraction * 86400.0).rounded()) % 86400
        let hh = totalSeconds / 3600
        let mm = (totalSeconds % 3600) / 60
        let ss = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", hh, mm, ss)
    }

    /// Convierte una fecha textual (`YYYY-MM-DD` o `YYYY-MM-DD HH:mm`) de vuelta a número serial de Excel.
    public static func excelSerial(fromDateString raw: String, use1904DateSystem: Bool = false) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: " ")
        let datePart = String(parts[0])
        let dateSegments = datePart.split(separator: "-")
        guard dateSegments.count == 3,
              let year = Int(dateSegments[0]),
              let month = Int(dateSegments[1]),
              let day = Int(dateSegments[2]),
              year >= 1900, year <= 9999,
              month >= 1, month <= 12,
              day >= 1, day <= 31 else {
            return nil
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let epochComponents = use1904DateSystem
            ? DateComponents(year: 1904, month: 1, day: 1)
            : DateComponents(year: 1899, month: 12, day: 30)
        guard let epoch = cal.date(from: epochComponents),
              let target = cal.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }

        let days = cal.dateComponents([.day], from: epoch, to: target).day ?? 0
        guard days >= 0 else { return nil }
        var serial = Double(days)
        if !use1904DateSystem && serial <= 60 {
            serial -= 1.0
        }

        if parts.count >= 2 {
            let timeSegments = parts[1].split(separator: ":")
            if timeSegments.count >= 2,
               let hh = Int(timeSegments[0]),
               let mm = Int(timeSegments[1]),
               hh >= 0, hh < 24, mm >= 0, mm < 60 {
                let ss = timeSegments.count >= 3 ? (Int(timeSegments[2]) ?? 0) : 0
                serial += (Double(hh) * 3600.0 + Double(mm) * 60.0 + Double(ss)) / 86400.0
            }
        }
        return serial
    }

    /// Aumenta o disminuye la cantidad de decimales visibles en una celda numérica (`delta: +1` o `-1`).
    public static func adjustDecimals(raw: String, delta: Int) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("=") else { return raw }
        let isPercent = trimmed.hasSuffix("%")
        let hasDollar = trimmed.contains("$")
        let hasComma = trimmed.contains(",")
        let isAccountingNeg = trimmed.contains("(") && trimmed.contains(")")

        guard let num = CSVDocumentEngine.parseFlexibleNumber(trimmed) else { return raw }

        // Detectar dígitos decimales actuales
        var stripped = trimmed
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
            .trimmingCharacters(in: .whitespaces)
        if hasComma && stripped.contains(".") {
            stripped = stripped.replacingOccurrences(of: ",", with: "")
        }
        let currentDecimals: Int
        if let dotIdx = stripped.lastIndex(of: ".") {
            let frac = stripped[stripped.index(after: dotIdx)...]
            currentDecimals = frac.filter(\.isNumber).count
        } else {
            currentDecimals = 0
        }
        let nextDecimals = max(0, min(8, currentDecimals + delta))

        let fmt = NumberFormatter()
        fmt.locale = Locale(identifier: "en_US")
        fmt.numberStyle = .decimal
        fmt.usesGroupingSeparator = hasComma || hasDollar
        fmt.minimumFractionDigits = nextDecimals
        fmt.maximumFractionDigits = nextDecimals

        let absFormatted = fmt.string(from: NSNumber(value: abs(num))) ?? String(format: "%.\(nextDecimals)f", abs(num))
        if isPercent {
            let sign = num < 0 ? "-" : ""
            return "\(sign)\(absFormatted)%"
        }
        if hasDollar {
            if num < 0 {
                return isAccountingNeg ? "$ (\(absFormatted))" : "-$\(absFormatted)"
            }
            return "$\(absFormatted)"
        }
        return num < 0 ? "-\(absFormatted)" : absFormatted
    }

    /// Formatea un valor textual numérico según el formato elegido; conserva texto no numérico intacto.
    public func formatValue(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("=") else { return raw }

        if self == .text {
            return raw
        }

        if self == .date {
            if let serial = Double(trimmed), let formatted = Self.dateString(fromExcelSerial: serial) {
                return formatted
            }
            return raw
        }

        if self == .longDate {
            if let serial = Double(trimmed), let formatted = Self.longDateString(fromExcelSerial: serial) {
                return formatted
            }
            if let formatted = Self.longDateString(fromISO: trimmed) {
                return formatted
            }
            return raw
        }

        if self == .time {
            if let serial = Double(trimmed), let formatted = Self.timeString(fromExcelSerial: serial) {
                return formatted
            }
            return raw
        }

        let wasPercent = trimmed.hasSuffix("%")
        guard var num = CSVDocumentEngine.parseFlexibleNumber(trimmed) else { return raw }

        switch self {
        case .general:
            if wasPercent { num /= 100.0 }
            if num.rounded() == num && abs(num) < 1e15 {
                return String(format: "%.0f", num)
            }
            let fmt = NumberFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.numberStyle = .decimal
            fmt.usesGroupingSeparator = false
            fmt.maximumFractionDigits = 6
            return fmt.string(from: NSNumber(value: num)) ?? String(num)

        case .currency:
            if wasPercent { num /= 100.0 }
            let fmt = NumberFormatter()
            fmt.locale = Locale(identifier: "en_US")
            fmt.numberStyle = .currency
            fmt.currencySymbol = "$"
            fmt.minimumFractionDigits = 2
            fmt.maximumFractionDigits = 2
            return fmt.string(from: NSNumber(value: num)) ?? String(format: "$%.2f", num)

        case .accounting:
            if wasPercent { num /= 100.0 }
            let fmt = NumberFormatter()
            fmt.locale = Locale(identifier: "en_US")
            fmt.numberStyle = .decimal
            fmt.usesGroupingSeparator = true
            fmt.minimumFractionDigits = 2
            fmt.maximumFractionDigits = 2
            let body = fmt.string(from: NSNumber(value: abs(num))) ?? String(format: "%.2f", abs(num))
            if abs(num) < 0.000001 {
                return "$ -"
            }
            return num < 0 ? "$ (\(body))" : "$ \(body)"

        case .percent:
            let pctValue = wasPercent ? num : (abs(num) <= 1.0 && num != 0 ? num * 100.0 : num)
            let fmt = NumberFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.numberStyle = .decimal
            fmt.usesGroupingSeparator = false
            fmt.minimumFractionDigits = pctValue.rounded() == pctValue ? 0 : 1
            fmt.maximumFractionDigits = 2
            let body = fmt.string(from: NSNumber(value: pctValue)) ?? String(format: "%.1f", pctValue)
            return "\(body)%"

        case .integer:
            if wasPercent { num /= 100.0 }
            return String(format: "%.0f", num.rounded())

        case .twoDecimals:
            if wasPercent { num /= 100.0 }
            return String(format: "%.2f", num)

        case .thousands:
            if wasPercent { num /= 100.0 }
            let fmt = NumberFormatter()
            fmt.locale = Locale(identifier: "en_US")
            fmt.numberStyle = .decimal
            fmt.usesGroupingSeparator = true
            fmt.minimumFractionDigits = num.rounded() == num ? 0 : 2
            fmt.maximumFractionDigits = 2
            return fmt.string(from: NSNumber(value: num)) ?? String(format: "%.2f", num)

        case .scientific:
            if wasPercent { num /= 100.0 }
            let fmt = NumberFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.numberStyle = .scientific
            fmt.positiveFormat = "0.00E+00"
            fmt.negativeFormat = "-0.00E+00"
            return fmt.string(from: NSNumber(value: num)) ?? String(format: "%.2E", num)

        case .date, .longDate, .time, .text:
            return raw
        }
    }
}

public struct SpreadsheetCellStyle: Codable, Sendable, Equatable, Hashable {
    public var isBold: Bool
    public var isItalic: Bool
    public var isUnderline: Bool
    public var alignment: SpreadsheetCellAlignment
    public var textColorHex: String?
    public var fillColorHex: String?
    public var fontFamily: String?
    public var fontSize: Double?
    public var numberFormat: SpreadsheetNumberFormat?
    public var wrapText: Bool
    public var hasBorders: Bool
    public var isStrikethrough: Bool
    public var verticalAlignment: SpreadsheetVerticalAlignment
    public var borders: SpreadsheetCellBorders?

    public init(
        isBold: Bool = false,
        isItalic: Bool = false,
        isUnderline: Bool = false,
        alignment: SpreadsheetCellAlignment = .leading,
        textColorHex: String? = nil,
        fillColorHex: String? = nil,
        fontFamily: String? = nil,
        fontSize: Double? = nil,
        numberFormat: SpreadsheetNumberFormat? = nil,
        wrapText: Bool = false,
        hasBorders: Bool = false,
        isStrikethrough: Bool = false,
        verticalAlignment: SpreadsheetVerticalAlignment = .middle,
        borders: SpreadsheetCellBorders? = nil
    ) {
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderline = isUnderline
        self.alignment = alignment
        self.textColorHex = textColorHex
        self.fillColorHex = fillColorHex
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.numberFormat = numberFormat
        self.wrapText = wrapText
        let normalizedBorders = (borders?.isEmpty == true) ? nil : borders
        self.borders = normalizedBorders
        self.hasBorders = hasBorders || (normalizedBorders != nil)
        self.isStrikethrough = isStrikethrough
        self.verticalAlignment = verticalAlignment
    }

    public var isDefault: Bool {
        !isBold
            && !isItalic
            && !isUnderline
            && !isStrikethrough
            && !wrapText
            && !hasBorders
            && (borders == nil || borders?.isEmpty == true)
            && alignment == .leading
            && verticalAlignment == .middle
            && textColorHex == nil
            && fillColorHex == nil
            && fontFamily == nil
            && fontSize == nil
            && (numberFormat == nil || numberFormat == .general)
    }
}

public struct SpreadsheetCellCoord: Hashable, Codable, Sendable {
    public var row: Int
    public var col: Int

    public init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }
}

/// Rectángulo de selección expresado en índices visibles de la grilla (soporta filtros sin incluir filas ocultas).
public struct SpreadsheetDisplayRect: Equatable, Sendable {
    public var minDisplayRow: Int
    public var maxDisplayRow: Int
    public var minCol: Int
    public var maxCol: Int

    public init(anchorRow: Int, anchorCol: Int, endRow: Int, endCol: Int) {
        self.minDisplayRow = min(anchorRow, endRow)
        self.maxDisplayRow = max(anchorRow, endRow)
        self.minCol = min(anchorCol, endCol)
        self.maxCol = max(anchorCol, endCol)
    }

    public var rowCount: Int { max(0, maxDisplayRow - minDisplayRow + 1) }
    public var colCount: Int { max(0, maxCol - minCol + 1) }
    public var cellCount: Int { rowCount * colCount }

    public func contains(displayRow: Int, col: Int) -> Bool {
        displayRow >= minDisplayRow && displayRow <= maxDisplayRow &&
        col >= minCol && col <= maxCol
    }

    /// Materializa las coordenadas de datos (`SpreadsheetCellCoord`) respetando `visibleRowIndices` (tope seguro 50k).
    public func materializeCoords(
        visibleRowIndices: [Int],
        maxCells: Int = 50_000
    ) -> Set<SpreadsheetCellCoord> {
        guard !visibleRowIndices.isEmpty, minCol >= 0, maxCol >= minCol else { return [] }
        let startR = max(0, min(minDisplayRow, visibleRowIndices.count - 1))
        let endR = max(startR, min(maxDisplayRow, visibleRowIndices.count - 1))
        let cols = max(1, colCount)
        let allowedRows = max(1, min(endR - startR + 1, maxCells / cols))
        var result = Set<SpreadsheetCellCoord>()
        result.reserveCapacity(allowedRows * cols)
        for dRow in startR..<(startR + allowedRows) {
            let dataRow = visibleRowIndices[dRow]
            for c in minCol...maxCol {
                result.insert(SpreadsheetCellCoord(row: dataRow, col: c))
            }
        }
        return result
    }

    /// Etiqueta de rango estilo Excel/Sheets (ej. `"D3"` o `"D3:G14"`).
    public func referenceLabel(visibleRowIndices: [Int]) -> String {
        guard !visibleRowIndices.isEmpty else { return "A1" }
        let r1 = visibleRowIndices[max(0, min(minDisplayRow, visibleRowIndices.count - 1))]
        let r2 = visibleRowIndices[max(0, min(maxDisplayRow, visibleRowIndices.count - 1))]
        let startRef = "\(SpreadsheetTableData.excelColumnName(for: max(0, minCol)))\(r1 + 1)"
        if minDisplayRow == maxDisplayRow && minCol == maxCol {
            return startRef
        }
        let endRef = "\(SpreadsheetTableData.excelColumnName(for: max(0, maxCol)))\(r2 + 1)"
        return "\(startRef):\(endRef)"
    }
}

public enum SpreadsheetSortDirection: Sendable, Equatable {
    case ascending
    case descending
}

public struct SpreadsheetSelectionStats: Sendable, Equatable {
    public let totalSelected: Int
    public let nonEmptyCount: Int
    public let numericCount: Int
    public let sum: Double
    public let average: Double
    public let min: Double
    public let max: Double

    public static let empty = SpreadsheetSelectionStats(
        totalSelected: 0, nonEmptyCount: 0, numericCount: 0,
        sum: 0, average: 0, min: 0, max: 0
    )
}

public struct SpreadsheetAdvancedStats: Sendable, Equatable {
    public let totalSelected: Int
    public let nonEmptyCount: Int
    public let numericCount: Int
    public let uniqueCount: Int
    public let sum: Double
    public let average: Double
    public let min: Double
    public let max: Double
    public let median: Double
    public let stdDev: Double

    public static let empty = SpreadsheetAdvancedStats(
        totalSelected: 0, nonEmptyCount: 0, numericCount: 0, uniqueCount: 0,
        sum: 0, average: 0, min: 0, max: 0, median: 0, stdDev: 0
    )
}

public struct SpreadsheetConditionalOverlay: Sendable, Equatable {
    public let fillHex: String
    public let textHex: String?

    public init(fillHex: String, textHex: String? = nil) {
        self.fillHex = fillHex
        self.textHex = textHex
    }
}

/// Imagen embebida dentro de una hoja Excel (`xl/drawings/drawing*.xml`, `oneCellAnchor` o `twoCellAnchor`).
public struct SpreadsheetEmbeddedImage: Identifiable, Sendable, Equatable {
    public let id: String
    public let imageData: Data
    public let fromCol: Int
    public let fromRow: Int
    /// Desplazamiento desde el borde izquierdo/superior de la celda origen en píxeles lógicos (96 dpi = EMU / 9525).
    public let fromColOffsetPx: Double
    public let fromRowOffsetPx: Double
    /// Para `twoCellAnchor`: celda y desplazamiento de esquina inferior derecha.
    public let toCol: Int?
    public let toRow: Int?
    public let toColOffsetPx: Double?
    public let toRowOffsetPx: Double?
    /// Para `oneCellAnchor`: dimensiones explícitas en píxeles lógicos (`cx / 9525`, `cy / 9525`).
    public let extentWidthPx: Double?
    public let extentHeightPx: Double?

    public init(
        id: String = UUID().uuidString,
        imageData: Data,
        fromCol: Int,
        fromRow: Int,
        fromColOffsetPx: Double = 0,
        fromRowOffsetPx: Double = 0,
        toCol: Int? = nil,
        toRow: Int? = nil,
        toColOffsetPx: Double? = nil,
        toRowOffsetPx: Double? = nil,
        extentWidthPx: Double? = nil,
        extentHeightPx: Double? = nil
    ) {
        self.id = id
        self.imageData = imageData
        self.fromCol = fromCol
        self.fromRow = fromRow
        self.fromColOffsetPx = fromColOffsetPx
        self.fromRowOffsetPx = fromRowOffsetPx
        self.toCol = toCol
        self.toRow = toRow
        self.toColOffsetPx = toColOffsetPx
        self.toRowOffsetPx = toRowOffsetPx
        self.extentWidthPx = extentWidthPx
        self.extentHeightPx = extentHeightPx
    }
}

/// Representación tabular en memoria compartida por CSV y cada hoja de un libro Excel.
public struct SpreadsheetTableData: Sendable, Equatable {
    public var sheetName: String
    /// Todas las filas de datos (en CSV con encabezado activo, fila 0 corresponde a encabezados cuando `firstRowIsHeader == true`).
    public var rows: [[String]]
    /// Fórmulas opcionales por celda (ej. `"=SUM(B2:B10)"` en Excel).
    public var formulas: [SpreadsheetCellCoord: String]
    /// Estilos visuales por celda (negrita, cursiva, colores, alineación).
    public var styles: [SpreadsheetCellCoord: SpreadsheetCellStyle]
    /// Cantidad total de columnas normalizada.
    public var columnCount: Int
    /// Anchos de columna originales en puntos leídos desde `<cols>` en `.xlsx`.
    public var columnWidths: [Int: Double]
    /// Alturas de fila originales en puntos leídas desde `<row ht="..."/>` en `.xlsx`.
    public var rowHeights: [Int: Double]
    /// Índices originales `s="..."` de cada celda en `xl/styles.xml` para preservar estilos intactos al guardar.
    public var originalStyleIndices: [SpreadsheetCellCoord: Int]
    /// Instantánea de los estilos tal como se cargaron del `.xlsx` para detectar qué celdas modificó el usuario.
    public var originalStylesSnapshot: [SpreadsheetCellCoord: SpreadsheetCellStyle]
    /// Valores crudos originales (ej. seriales de fecha Excel `"46213"`) para round-trip fiel al guardar.
    public var originalRawValues: [SpreadsheetCellCoord: String]
    /// Indica si el libro usa el sistema de fechas 1904 de Excel Mac.
    public var use1904DateSystem: Bool
    /// Rangos de celdas combinadas (`<mergeCells>` en `.xlsx`).
    public var mergedRanges: [SpreadsheetCellRange]
    /// Cantidad de filas superiores inmovilizadas (Freeze Panes).
    public var frozenRows: Int
    /// Cantidad de columnas izquierdas inmovilizadas (Freeze Panes).
    public var frozenColumns: Int
    /// Hipervínculos asociados a celdas (`https://...`, `mailto:...`, etc.).
    public var hyperlinks: [SpreadsheetCellCoord: String]
    /// Notas o comentarios adjuntos a celdas.
    public var notes: [SpreadsheetCellCoord: String]
    /// Hoja protegida / bloqueada contra edición accidental.
    public var isProtected: Bool
    /// Reglas de formato condicional activas en la hoja.
    public var conditionalRules: [SpreadsheetConditionalRule]
    /// Color opcional de la pestaña de hoja (RGB hex 6 dígitos).
    public var tabColorHex: String?
    /// Visibilidad de líneas de grilla de la hoja (`<sheetView showGridLines="0"/>` en `.xlsx`).
    public var showGridlines: Bool
    /// Altura por defecto de filas en píxeles lógicos (`<sheetFormatPr defaultRowHeight="..."/>` en `.xlsx`).
    public var defaultRowHeight: Double?
    /// Imágenes embebidas ancladas a celdas de la hoja (ej. fotos de productos, logos, firmas en `.xlsx`).
    public var embeddedImages: [SpreadsheetEmbeddedImage]

    public init(
        sheetName: String = "Sheet1",
        rows: [[String]] = [],
        formulas: [SpreadsheetCellCoord: String] = [:],
        styles: [SpreadsheetCellCoord: SpreadsheetCellStyle] = [:],
        columnWidths: [Int: Double] = [:],
        rowHeights: [Int: Double] = [:],
        originalStyleIndices: [SpreadsheetCellCoord: Int] = [:],
        originalStylesSnapshot: [SpreadsheetCellCoord: SpreadsheetCellStyle] = [:],
        originalRawValues: [SpreadsheetCellCoord: String] = [:],
        use1904DateSystem: Bool = false,
        mergedRanges: [SpreadsheetCellRange] = [],
        frozenRows: Int = 0,
        frozenColumns: Int = 0,
        hyperlinks: [SpreadsheetCellCoord: String] = [:],
        notes: [SpreadsheetCellCoord: String] = [:],
        isProtected: Bool = false,
        conditionalRules: [SpreadsheetConditionalRule] = [],
        tabColorHex: String? = nil,
        showGridlines: Bool = true,
        defaultRowHeight: Double? = nil,
        embeddedImages: [SpreadsheetEmbeddedImage] = []
    ) {
        self.sheetName = sheetName
        let maxCols = max(1, rows.map(\.count).max() ?? 1)
        self.columnCount = maxCols
        self.rows = rows.map { row in
            if row.count < maxCols {
                return row + Array(repeating: "", count: maxCols - row.count)
            }
            return row
        }
        self.formulas = formulas
        self.styles = styles
        self.columnWidths = columnWidths
        self.rowHeights = rowHeights
        self.originalStyleIndices = originalStyleIndices
        self.originalStylesSnapshot = originalStylesSnapshot
        self.originalRawValues = originalRawValues
        self.use1904DateSystem = use1904DateSystem
        self.mergedRanges = mergedRanges
        self.frozenRows = max(0, frozenRows)
        self.frozenColumns = max(0, frozenColumns)
        self.hyperlinks = hyperlinks
        self.notes = notes
        self.isProtected = isProtected
        self.conditionalRules = conditionalRules
        self.tabColorHex = tabColorHex
        self.showGridlines = showGridlines
        self.defaultRowHeight = defaultRowHeight
        self.embeddedImages = embeddedImages
    }

    public mutating func normalizeDimensions() {
        let maxCols = max(1, columnCount, rows.map(\.count).max() ?? 1)
        columnCount = maxCols
        for i in rows.indices {
            if rows[i].count < maxCols {
                rows[i].append(contentsOf: Array(repeating: "", count: maxCols - rows[i].count))
            }
        }
    }

    /// Garantiza que la tabla tenga al menos `row + 1` filas y `col + 1` columnas, rellenando intermedias con `""`.
    public mutating func ensureBounds(row: Int, col: Int) {
        guard row >= 0, col >= 0 else { return }
        if col >= columnCount {
            columnCount = col + 1
            normalizeDimensions()
        }
        while rows.count <= row {
            rows.append(Array(repeating: "", count: max(1, columnCount)))
        }
    }

    public func value(at row: Int, col: Int) -> String {
        guard row >= 0, row < rows.count, col >= 0, col < rows[row].count else { return "" }
        return rows[row][col]
    }

    public mutating func setValue(_ newValue: String, at row: Int, col: Int) {
        guard row >= 0, col >= 0 else { return }
        ensureBounds(row: row, col: col)
        rows[row][col] = newValue
        let coord = SpreadsheetCellCoord(row: row, col: col)
        if newValue.hasPrefix("=") {
            formulas[coord] = newValue
            originalRawValues.removeValue(forKey: coord)
            if let evaluated = evaluateSimpleFormula(newValue) {
                rows[row][col] = evaluated
            }
        } else {
            formulas.removeValue(forKey: coord)
        }
    }

    /// Devuelve una copia limpia recortando filas y columnas finales completamente vacías y sin estilo ni fórmula.
    public func trimmedForExport() -> SpreadsheetTableData {
        var maxUsedRow = -1
        var maxUsedCol = -1

        for (rIdx, row) in rows.enumerated() {
            for (cIdx, val) in row.enumerated() {
                if !val.isEmpty {
                    maxUsedRow = max(maxUsedRow, rIdx)
                    maxUsedCol = max(maxUsedCol, cIdx)
                }
            }
        }
        for (coord, formula) in formulas where !formula.isEmpty {
            maxUsedRow = max(maxUsedRow, coord.row)
            maxUsedCol = max(maxUsedCol, coord.col)
        }
        for (coord, style) in styles where !style.isDefault {
            maxUsedRow = max(maxUsedRow, coord.row)
            maxUsedCol = max(maxUsedCol, coord.col)
        }
        for (coord, url) in hyperlinks where !url.isEmpty {
            maxUsedRow = max(maxUsedRow, coord.row)
            maxUsedCol = max(maxUsedCol, coord.col)
        }
        for (coord, note) in notes where !note.isEmpty {
            maxUsedRow = max(maxUsedRow, coord.row)
            maxUsedCol = max(maxUsedCol, coord.col)
        }
        for range in mergedRanges {
            maxUsedRow = max(maxUsedRow, range.endRow)
            maxUsedCol = max(maxUsedCol, range.endCol)
        }

        let targetRows = max(1, maxUsedRow + 1)
        let targetCols = max(1, maxUsedCol + 1)

        var trimmedRows: [[String]] = []
        trimmedRows.reserveCapacity(targetRows)
        for r in 0..<targetRows {
            if r < rows.count {
                let row = rows[r]
                if row.count >= targetCols {
                    trimmedRows.append(Array(row.prefix(targetCols)))
                } else {
                    trimmedRows.append(row + Array(repeating: "", count: targetCols - row.count))
                }
            } else {
                trimmedRows.append(Array(repeating: "", count: targetCols))
            }
        }

        let filteredMerges = mergedRanges.compactMap { range -> SpreadsheetCellRange? in
            guard range.startRow < targetRows, range.startCol < targetCols else { return nil }
            let clipped = SpreadsheetCellRange(
                startRow: range.startRow,
                startCol: range.startCol,
                endRow: min(range.endRow, targetRows - 1),
                endCol: min(range.endCol, targetCols - 1)
            )
            return (clipped.rowSpan > 1 || clipped.colSpan > 1) ? clipped : nil
        }

        return SpreadsheetTableData(
            sheetName: sheetName,
            rows: trimmedRows,
            formulas: formulas.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            styles: styles.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            columnWidths: columnWidths.filter { $0.key < targetCols },
            rowHeights: rowHeights.filter { $0.key < targetRows },
            originalStyleIndices: originalStyleIndices.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            originalStylesSnapshot: originalStylesSnapshot.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            originalRawValues: originalRawValues.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            use1904DateSystem: use1904DateSystem,
            mergedRanges: filteredMerges,
            frozenRows: frozenRows,
            frozenColumns: frozenColumns,
            hyperlinks: hyperlinks.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            notes: notes.filter { $0.key.row < targetRows && $0.key.col < targetCols },
            isProtected: isProtected,
            conditionalRules: conditionalRules,
            tabColorHex: tabColorHex
        )
    }

    /// Filas limpias para guardar/exportar CSV/TSV/Markdown/JSON sin filas ni columnas vacías al final.
    public func trimmedRowsForCSV() -> [[String]] {
        var maxUsedRow = -1
        var maxUsedCol = -1
        for (rIdx, row) in rows.enumerated() {
            for (cIdx, val) in row.enumerated() where !val.isEmpty {
                maxUsedRow = max(maxUsedRow, rIdx)
                maxUsedCol = max(maxUsedCol, cIdx)
            }
        }
        let targetRows = max(1, maxUsedRow + 1)
        let targetCols = max(1, maxUsedCol + 1)
        var out: [[String]] = []
        out.reserveCapacity(targetRows)
        for r in 0..<targetRows {
            let row = r < rows.count ? rows[r] : []
            if row.count >= targetCols {
                out.append(Array(row.prefix(targetCols)))
            } else {
                out.append(row + Array(repeating: "", count: targetCols - row.count))
            }
        }
        return out
    }

    private static func remapCoordDict<T>(
        _ dict: [SpreadsheetCellCoord: T],
        transform: (SpreadsheetCellCoord) -> SpreadsheetCellCoord?
    ) -> [SpreadsheetCellCoord: T] {
        guard !dict.isEmpty else { return [:] }
        var next: [SpreadsheetCellCoord: T] = [:]
        next.reserveCapacity(dict.count)
        for (coord, val) in dict {
            if let mapped = transform(coord) {
                next[mapped] = val
            }
        }
        return next
    }

    private mutating func remapAllCoordMaps(_ transform: (SpreadsheetCellCoord) -> SpreadsheetCellCoord?) {
        styles = Self.remapCoordDict(styles, transform: transform)
        formulas = Self.remapCoordDict(formulas, transform: transform)
        originalStyleIndices = Self.remapCoordDict(originalStyleIndices, transform: transform)
        originalStylesSnapshot = Self.remapCoordDict(originalStylesSnapshot, transform: transform)
        originalRawValues = Self.remapCoordDict(originalRawValues, transform: transform)
        hyperlinks = Self.remapCoordDict(hyperlinks, transform: transform)
        notes = Self.remapCoordDict(notes, transform: transform)
    }

    /// Inserta una fila en `index` re-indexando automáticamente `styles`, `formulas` y metadatos de las filas inferiores.
    public mutating func insertRow(at index: Int, values: [String]? = nil) {
        let clamped = max(0, min(index, rows.count))
        let cols = max(1, columnCount)
        var newRow = values ?? Array(repeating: "", count: cols)
        if newRow.count < cols {
            newRow.append(contentsOf: Array(repeating: "", count: cols - newRow.count))
        } else if newRow.count > cols {
            columnCount = newRow.count
            normalizeDimensions()
        }
        rows.insert(newRow, at: clamped)

        remapAllCoordMaps { coord in
            SpreadsheetCellCoord(row: coord.row >= clamped ? coord.row + 1 : coord.row, col: coord.col)
        }
        if !mergedRanges.isEmpty {
            mergedRanges = mergedRanges.map { r in
                SpreadsheetCellRange(
                    startRow: r.startRow >= clamped ? r.startRow + 1 : r.startRow,
                    startCol: r.startCol,
                    endRow: r.endRow >= clamped ? r.endRow + 1 : r.endRow,
                    endCol: r.endCol
                )
            }
        }
        if !rowHeights.isEmpty {
            var nextHeights: [Int: Double] = [:]
            for (r, h) in rowHeights {
                nextHeights[r >= clamped ? r + 1 : r] = h
            }
            rowHeights = nextHeights
        }
    }

    /// Duplica la fila `index` justo debajo, copiando valores, estilos y fórmulas y re-indexando el resto.
    public mutating func duplicateRow(at index: Int) {
        guard index >= 0, index < rows.count else { return }
        let copiedRow = rows[index]
        let rowStyles = styles.filter { $0.key.row == index }
        let rowFormulas = formulas.filter { $0.key.row == index }
        let rowOrigIdx = originalStyleIndices.filter { $0.key.row == index }
        let rowOrigSnap = originalStylesSnapshot.filter { $0.key.row == index }
        let rowOrigRaw = originalRawValues.filter { $0.key.row == index }
        let rowLinks = hyperlinks.filter { $0.key.row == index }
        let rowNotes = notes.filter { $0.key.row == index }
        let rowH = rowHeights[index]
        let insertIdx = index + 1
        insertRow(at: insertIdx, values: copiedRow)
        for (coord, style) in rowStyles {
            styles[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = style
        }
        for (coord, formula) in rowFormulas {
            formulas[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = formula
        }
        for (coord, sIdx) in rowOrigIdx {
            originalStyleIndices[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = sIdx
        }
        for (coord, snap) in rowOrigSnap {
            originalStylesSnapshot[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = snap
        }
        for (coord, raw) in rowOrigRaw {
            originalRawValues[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = raw
        }
        for (coord, link) in rowLinks {
            hyperlinks[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = link
        }
        for (coord, note) in rowNotes {
            notes[SpreadsheetCellCoord(row: insertIdx, col: coord.col)] = note
        }
        if let rowH {
            rowHeights[insertIdx] = rowH
        }
    }

    /// Elimina la fila `index` eliminando sus estilos/fórmulas y desplazando las filas inferiores.
    public mutating func deleteRow(at index: Int) {
        guard rows.count > 1, index >= 0, index < rows.count else { return }
        rows.remove(at: index)

        remapAllCoordMaps { coord in
            if coord.row == index { return nil }
            return SpreadsheetCellCoord(row: coord.row > index ? coord.row - 1 : coord.row, col: coord.col)
        }
        if !mergedRanges.isEmpty {
            mergedRanges = mergedRanges.compactMap { r in
                if r.startRow == index && r.endRow == index { return nil }
                let ns = r.startRow > index ? r.startRow - 1 : r.startRow
                let ne = r.endRow >= index ? r.endRow - 1 : r.endRow
                guard ns <= ne else { return nil }
                let mapped = SpreadsheetCellRange(startRow: ns, startCol: r.startCol, endRow: ne, endCol: r.endCol)
                return (mapped.rowSpan > 1 || mapped.colSpan > 1) ? mapped : nil
            }
        }
        if !rowHeights.isEmpty {
            var nextHeights: [Int: Double] = [:]
            for (r, h) in rowHeights where r != index {
                nextHeights[r > index ? r - 1 : r] = h
            }
            rowHeights = nextHeights
        }
    }

    /// Inserta una columna en `index` re-indexando automáticamente `styles` y `formulas` de las columnas a la derecha.
    public mutating func insertColumn(at index: Int, headerTitle: String? = nil, firstRowIsHeader: Bool = false) {
        let clamped = max(0, min(index, columnCount))
        columnCount += 1
        for r in rows.indices {
            if rows[r].count < columnCount - 1 {
                rows[r].append(contentsOf: Array(repeating: "", count: (columnCount - 1) - rows[r].count))
            }
            rows[r].insert("", at: min(clamped, rows[r].count))
        }
        if firstRowIsHeader, let headerTitle, !rows.isEmpty, clamped < rows[0].count {
            rows[0][clamped] = headerTitle
        }

        remapAllCoordMaps { coord in
            SpreadsheetCellCoord(row: coord.row, col: coord.col >= clamped ? coord.col + 1 : coord.col)
        }
        if !mergedRanges.isEmpty {
            mergedRanges = mergedRanges.map { r in
                SpreadsheetCellRange(
                    startRow: r.startRow,
                    startCol: r.startCol >= clamped ? r.startCol + 1 : r.startCol,
                    endRow: r.endRow,
                    endCol: r.endCol >= clamped ? r.endCol + 1 : r.endCol
                )
            }
        }
        if !columnWidths.isEmpty {
            var nextWidths: [Int: Double] = [:]
            for (c, w) in columnWidths {
                nextWidths[c >= clamped ? c + 1 : c] = w
            }
            columnWidths = nextWidths
        }
    }

    /// Elimina la columna `index` descartando sus estilos/fórmulas y desplazando columnas a la derecha.
    public mutating func deleteColumn(at index: Int) {
        guard columnCount > 1, index >= 0, index < columnCount else { return }
        for r in rows.indices {
            if index < rows[r].count {
                rows[r].remove(at: index)
            }
        }
        columnCount = max(1, columnCount - 1)

        remapAllCoordMaps { coord in
            if coord.col == index { return nil }
            return SpreadsheetCellCoord(row: coord.row, col: coord.col > index ? coord.col - 1 : coord.col)
        }
        if !mergedRanges.isEmpty {
            mergedRanges = mergedRanges.compactMap { r in
                if r.startCol == index && r.endCol == index { return nil }
                let ns = r.startCol > index ? r.startCol - 1 : r.startCol
                let ne = r.endCol >= index ? r.endCol - 1 : r.endCol
                guard ns <= ne else { return nil }
                let mapped = SpreadsheetCellRange(startRow: r.startRow, startCol: ns, endRow: r.endRow, endCol: ne)
                return (mapped.rowSpan > 1 || mapped.colSpan > 1) ? mapped : nil
            }
        }
        if !columnWidths.isEmpty {
            var nextWidths: [Int: Double] = [:]
            for (c, w) in columnWidths where c != index {
                nextWidths[c > index ? c - 1 : c] = w
            }
            columnWidths = nextWidths
        }
    }

    /// Ordena las filas a partir de `startRow` por la columna `colIdx` y re-indexa `styles` y `formulas` con cada fila.
    public mutating func sortRows(byColumn colIdx: Int, direction: SpreadsheetSortDirection, startRow: Int) {
        let clampedStart = max(0, min(startRow, rows.count))
        guard rows.count > clampedStart + 1 else { return }

        let indexedData: [(oldRow: Int, values: [String])] = (clampedStart..<rows.count).map { r in
            (oldRow: r, values: rows[r])
        }

        let sortedData = indexedData.sorted { a, b in
            let va = colIdx < a.values.count ? a.values[colIdx] : ""
            let vb = colIdx < b.values.count ? b.values[colIdx] : ""
            let cmp = CSVDocumentEngine.compareCellValues(va, vb)
            if cmp == .orderedSame {
                return a.oldRow < b.oldRow
            }
            return direction == .ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }

        var oldToNewRow: [Int: Int] = [:]
        oldToNewRow.reserveCapacity(rows.count)
        for r in 0..<clampedStart {
            oldToNewRow[r] = r
        }
        for (offset, item) in sortedData.enumerated() {
            let newRow = clampedStart + offset
            oldToNewRow[item.oldRow] = newRow
            rows[newRow] = item.values
        }

        remapAllCoordMaps { coord in
            let mappedRow = oldToNewRow[coord.row] ?? coord.row
            return SpreadsheetCellCoord(row: mappedRow, col: coord.col)
        }
        if !rowHeights.isEmpty {
            var nextHeights: [Int: Double] = [:]
            for (r, h) in rowHeights {
                nextHeights[oldToNewRow[r] ?? r] = h
            }
            rowHeights = nextHeights
        }
    }

    /// Recorta espacios sobrantes al inicio y final de todas las celdas. Devuelve cantidad de celdas modificadas.
    @discardableResult
    public mutating func trimAllWhitespace() -> Int {
        var changed = 0
        for r in rows.indices {
            for c in rows[r].indices {
                let original = rows[r][c]
                let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed != original {
                    rows[r][c] = trimmed
                    changed += 1
                }
            }
        }
        return changed
    }

    /// Elimina filas duplicadas conservando la primera aparición y re-indexa `styles` y `formulas`.
    @discardableResult
    public mutating func removeDuplicateRows(startRow: Int) -> Int {
        let clampedStart = max(0, min(startRow, rows.count))
        guard rows.count > clampedStart + 1 else { return 0 }

        var seen = Set<[String]>()
        var keptOldIndices: [Int] = Array(0..<clampedStart)
        keptOldIndices.reserveCapacity(rows.count)

        for r in clampedStart..<rows.count {
            let normalized = rows[r].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if seen.insert(normalized).inserted {
                keptOldIndices.append(r)
            }
        }

        let removedCount = rows.count - keptOldIndices.count
        guard removedCount > 0 else { return 0 }

        var oldToNewRow: [Int: Int] = [:]
        oldToNewRow.reserveCapacity(keptOldIndices.count)
        var newRows: [[String]] = []
        newRows.reserveCapacity(keptOldIndices.count)
        for (newIdx, oldIdx) in keptOldIndices.enumerated() {
            oldToNewRow[oldIdx] = newIdx
            newRows.append(rows[oldIdx])
        }
        rows = newRows

        remapAllCoordMaps { coord in
            guard let mapped = oldToNewRow[coord.row] else { return nil }
            return SpreadsheetCellCoord(row: mapped, col: coord.col)
        }
        if !rowHeights.isEmpty {
            var nextHeights: [Int: Double] = [:]
            for (r, h) in rowHeights {
                if let mapped = oldToNewRow[r] {
                    nextHeights[mapped] = h
                }
            }
            rowHeights = nextHeights
        }

        return removedCount
    }

    /// Rellena celdas vacías (en el rango seleccionado o en toda la tabla desde `startRow`) con `fillValue`.
    @discardableResult
    public mutating func fillEmptyCells(
        with fillValue: String,
        in selectedCoords: Set<SpreadsheetCellCoord>?,
        startRow: Int
    ) -> Int {
        var filled = 0
        if let coords = selectedCoords, coords.count > 1 {
            for coord in coords {
                guard coord.row >= 0, coord.col >= 0 else { continue }
                if value(at: coord.row, col: coord.col).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    setValue(fillValue, at: coord.row, col: coord.col)
                    filled += 1
                }
            }
            return filled
        }

        let clampedStart = max(0, min(startRow, rows.count))
        for r in clampedStart..<rows.count {
            for c in 0..<min(columnCount, rows[r].count) {
                if rows[r][c].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    setValue(fillValue, at: r, col: c)
                    filled += 1
                }
            }
        }
        return filled
    }

    /// Transpone la tabla intercambiando filas por columnas y re-indexando estilos y fórmulas.
    public mutating func transpose() {
        let oldRows = rows.count
        let oldCols = max(1, columnCount)
        guard oldRows > 0 else { return }

        var transposed = Array(repeating: Array(repeating: "", count: oldRows), count: oldCols)
        for r in 0..<oldRows {
            for c in 0..<min(oldCols, rows[r].count) {
                transposed[c][r] = rows[r][c]
            }
        }
        rows = transposed
        columnCount = max(1, oldRows)

        remapAllCoordMaps { coord in
            SpreadsheetCellCoord(row: coord.col, col: coord.row)
        }
        mergedRanges = mergedRanges.map { r in
            SpreadsheetCellRange(startRow: r.startCol, startCol: r.startRow, endRow: r.endCol, endCol: r.endRow)
        }
        columnWidths = [:]
        rowHeights = [:]
    }

    // MARK: - Combinación de Celdas, Bordes, Series, Texto a Columnas y Formato Condicional

    public func mergedRange(containing row: Int, col: Int) -> SpreadsheetCellRange? {
        mergedRanges.first { $0.contains(row: row, col: col) }
    }

    /// Combina un rango de celdas conservando el primer valor no vacío en la celda de origen.
    @discardableResult
    public mutating func mergeCells(in range: SpreadsheetCellRange) -> Bool {
        guard range.rowSpan > 1 || range.colSpan > 1 else { return false }
        ensureBounds(row: range.endRow, col: range.endCol)
        mergedRanges.removeAll { $0.overlaps(range) }
        var firstNonEmpty = value(at: range.startRow, col: range.startCol)
        if firstNonEmpty.isEmpty {
            outer: for r in range.startRow...range.endRow {
                for c in range.startCol...range.endCol {
                    let v = value(at: r, col: c)
                    if !v.isEmpty {
                        firstNonEmpty = v
                        break outer
                    }
                }
            }
        }
        setValue(firstNonEmpty, at: range.startRow, col: range.startCol)
        for r in range.startRow...range.endRow {
            for c in range.startCol...range.endCol {
                if r == range.startRow && c == range.startCol { continue }
                rows[r][c] = ""
                formulas.removeValue(forKey: SpreadsheetCellCoord(row: r, col: c))
            }
        }
        mergedRanges.append(range)
        return true
    }

    /// Descombina cualquier rango combinado que se solape con `range`.
    @discardableResult
    public mutating func unmergeCells(overlapping range: SpreadsheetCellRange) -> Int {
        let before = mergedRanges.count
        mergedRanges.removeAll { $0.overlaps(range) }
        return before - mergedRanges.count
    }

    /// Aplica un preset de bordes sobre un conjunto de coordenadas seleccionadas.
    public mutating func applyBorderPreset(
        _ preset: SpreadsheetBorderPreset,
        to coords: Set<SpreadsheetCellCoord>,
        colorHex: String = "1F2937"
    ) {
        guard !coords.isEmpty else { return }
        let minR = coords.map(\.row).min() ?? 0
        let maxR = coords.map(\.row).max() ?? 0
        let minC = coords.map(\.col).min() ?? 0
        let maxC = coords.map(\.col).max() ?? 0

        for coord in coords {
            ensureBounds(row: coord.row, col: coord.col)
            var style = styles[coord] ?? SpreadsheetCellStyle()
            switch preset {
            case .allBorders:
                style.borders = SpreadsheetCellBorders(top: .thin, bottom: .thin, left: .thin, right: .thin, colorHex: colorHex)
                style.hasBorders = true
            case .outsideBox:
                var b = style.borders ?? SpreadsheetCellBorders(colorHex: colorHex)
                if coord.row == minR { b.top = .thin }
                if coord.row == maxR { b.bottom = .thin }
                if coord.col == minC { b.left = .thin }
                if coord.col == maxC { b.right = .thin }
                b.colorHex = colorHex
                style.borders = b.isEmpty ? nil : b
                style.hasBorders = (style.borders != nil)
            case .bottom:
                var b = style.borders ?? SpreadsheetCellBorders(colorHex: colorHex)
                b.bottom = .thin
                b.colorHex = colorHex
                style.borders = b
                style.hasBorders = true
            case .thickBottom:
                var b = style.borders ?? SpreadsheetCellBorders(colorHex: colorHex)
                b.bottom = .medium
                b.colorHex = colorHex
                style.borders = b
                style.hasBorders = true
            case .topAndDoubleBottom:
                var b = style.borders ?? SpreadsheetCellBorders(colorHex: colorHex)
                b.top = .thin
                b.bottom = .double
                b.colorHex = colorHex
                style.borders = b
                style.hasBorders = true
            case .clear:
                style.borders = nil
                style.hasBorders = false
            }
            if style.isDefault {
                styles.removeValue(forKey: coord)
            } else {
                styles[coord] = style
            }
        }
    }

    /// Divide los valores de una columna en múltiples columnas a la derecha usando `delimiter`. Devuelve columnas insertadas.
    @discardableResult
    public mutating func splitColumnToColumns(colIdx: Int, delimiter: String, startRow: Int = 0) -> Int {
        guard colIdx >= 0, colIdx < columnCount, !delimiter.isEmpty else { return 0 }
        let clampedStart = max(0, min(startRow, rows.count))
        var maxParts = 1
        var splitResults: [Int: [String]] = [:]

        for r in clampedStart..<rows.count {
            let val = colIdx < rows[r].count ? rows[r][colIdx] : ""
            guard !val.isEmpty else { continue }
            let parts = val.components(separatedBy: delimiter).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count > 1 {
                splitResults[r] = parts
                maxParts = max(maxParts, parts.count)
            }
        }
        guard maxParts > 1 else { return 0 }

        let extraCols = maxParts - 1
        for offset in 0..<extraCols {
            insertColumn(at: colIdx + 1 + offset)
        }
        if clampedStart > 0 && !rows.isEmpty {
            let baseHeader = colIdx < rows[0].count ? rows[0][colIdx] : Self.excelColumnName(for: colIdx)
            for offset in 1..<maxParts {
                if rows[0][colIdx + offset].isEmpty {
                    rows[0][colIdx + offset] = "\(baseHeader)_\(offset + 1)"
                }
            }
        }
        for (r, parts) in splitResults {
            for (idx, part) in parts.enumerated() {
                setValue(part, at: r, col: colIdx + idx)
            }
        }
        return extraCols
    }

    /// Relleno hacia abajo / serie automática (`⌘D`):
    /// Si las 2 primeras filas de una columna en la selección son numéricas, continúa la progresión aritmética; si no, copia hacia abajo.
    @discardableResult
    public mutating func seriesFillDown(in coords: Set<SpreadsheetCellCoord>) -> Int {
        guard !coords.isEmpty else { return 0 }
        let byCol = Dictionary(grouping: coords, by: \.col)
        var changed = 0

        for (col, colCoords) in byCol {
            let sortedRows = colCoords.map(\.row).sorted()
            guard sortedRows.count >= 2 else { continue }
            let firstRow = sortedRows[0]
            let firstVal = value(at: firstRow, col: col)
            let secondRow = sortedRows[1]
            let secondVal = value(at: secondRow, col: col)

            if sortedRows.count >= 3,
               let n1 = CSVDocumentEngine.parseFlexibleNumber(firstVal),
               let n2 = CSVDocumentEngine.parseFlexibleNumber(secondVal),
               !secondVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let step = n2 - n1
                for idx in 2..<sortedRows.count {
                    let targetRow = sortedRows[idx]
                    let nextNum = n1 + step * Double(idx)
                    let text = (nextNum.rounded() == nextNum && abs(nextNum) < 1e15)
                        ? String(format: "%.0f", nextNum)
                        : String(format: "%.2f", nextNum)
                    setValue(text, at: targetRow, col: col)
                    changed += 1
                }
            } else {
                let firstStyle = styles[SpreadsheetCellCoord(row: firstRow, col: col)]
                for idx in 1..<sortedRows.count {
                    let targetRow = sortedRows[idx]
                    setValue(firstVal, at: targetRow, col: col)
                    if let firstStyle {
                        styles[SpreadsheetCellCoord(row: targetRow, col: col)] = firstStyle
                    }
                    changed += 1
                }
            }
        }
        return changed
    }

    /// Devuelve el conjunto de coordenadas con valores duplicados (no vacíos, insensible a mayúsculas/espacios) dentro de `coords`.
    public func duplicateCoords(in coords: [SpreadsheetCellCoord]) -> Set<SpreadsheetCellCoord> {
        var buckets: [String: [SpreadsheetCellCoord]] = [:]
        for coord in coords {
            let norm = value(at: coord.row, col: coord.col)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !norm.isEmpty else { continue }
            buckets[norm, default: []].append(coord)
        }
        var dupes = Set<SpreadsheetCellCoord>()
        for (_, list) in buckets where list.count > 1 {
            for c in list { dupes.insert(c) }
        }
        return dupes
    }

    /// Evalúa las reglas de formato condicional activas y produce colores de relleno/texto dinámicos sin destruir el estilo base.
    public func evaluateConditionalOverlays(startRow: Int = 0) -> [SpreadsheetCellCoord: SpreadsheetConditionalOverlay] {
        guard !conditionalRules.isEmpty else { return [:] }
        var overlays: [SpreadsheetCellCoord: SpreadsheetConditionalOverlay] = [:]

        for rule in conditionalRules {
            let targetCoords: [SpreadsheetCellCoord]
            if let range = rule.range {
                var list: [SpreadsheetCellCoord] = []
                let maxR = min(rows.count - 1, range.endRow)
                let maxC = min(columnCount - 1, range.endCol)
                if range.startRow <= maxR && range.startCol <= maxC {
                    for r in range.startRow...maxR {
                        for c in range.startCol...maxC {
                            list.append(SpreadsheetCellCoord(row: r, col: c))
                        }
                    }
                }
                targetCoords = list
            } else if let col = rule.columnIndex, col >= 0, col < columnCount {
                let firstR = max(0, min(startRow, rows.count))
                targetCoords = (firstR..<rows.count).map { SpreadsheetCellCoord(row: $0, col: col) }
            } else {
                var list: [SpreadsheetCellCoord] = []
                let firstR = max(0, min(startRow, rows.count))
                for r in firstR..<rows.count {
                    for c in 0..<columnCount {
                        list.append(SpreadsheetCellCoord(row: r, col: c))
                    }
                }
                targetCoords = list
            }

            switch rule.kind {
            case .positiveNegative:
                for coord in targetCoords {
                    guard let num = CSVDocumentEngine.parseFlexibleNumber(value(at: coord.row, col: coord.col)) else { continue }
                    if num > 0 {
                        overlays[coord] = SpreadsheetConditionalOverlay(fillHex: "DCFCE7", textHex: "166534")
                    } else if num < 0 {
                        overlays[coord] = SpreadsheetConditionalOverlay(fillHex: "FEE2E2", textHex: "991B1B")
                    }
                }

            case .highlightDuplicates:
                for coord in duplicateCoords(in: targetCoords) {
                    overlays[coord] = SpreadsheetConditionalOverlay(fillHex: "FEF3C7", textHex: "92400E")
                }

            case .top10Percent:
                var pairs: [(SpreadsheetCellCoord, Double)] = []
                for coord in targetCoords {
                    if let num = CSVDocumentEngine.parseFlexibleNumber(value(at: coord.row, col: coord.col)) {
                        pairs.append((coord, num))
                    }
                }
                guard !pairs.isEmpty else { continue }
                let sortedNums = pairs.map(\.1).sorted()
                let thresholdIdx = max(0, Int(Double(sortedNums.count - 1) * 0.90))
                let threshold = sortedNums[thresholdIdx]
                for (coord, num) in pairs where num >= threshold {
                    overlays[coord] = SpreadsheetConditionalOverlay(fillHex: "DBEAFE", textHex: "1E40AF")
                }

            case .heatScale:
                var pairs: [(SpreadsheetCellCoord, Double)] = []
                for coord in targetCoords {
                    if let num = CSVDocumentEngine.parseFlexibleNumber(value(at: coord.row, col: coord.col)) {
                        pairs.append((coord, num))
                    }
                }
                guard let minV = pairs.map(\.1).min(), let maxV = pairs.map(\.1).max(), maxV > minV else { continue }
                for (coord, num) in pairs {
                    let t = max(0.0, min(1.0, (num - minV) / (maxV - minV)))
                    // Interpolación suave Rojo (#FCA5A5) -> Amarillo (#FEF08A) -> Verde (#86EFAC)
                    let r: Double
                    let g: Double
                    let b: Double
                    if t < 0.5 {
                        let u = t * 2.0
                        r = 252 + (254 - 252) * u
                        g = 165 + (240 - 165) * u
                        b = 165 + (138 - 165) * u
                    } else {
                        let u = (t - 0.5) * 2.0
                        r = 254 + (134 - 254) * u
                        g = 240 + (239 - 240) * u
                        b = 138 + (172 - 138) * u
                    }
                    let hex = String(format: "%02X%02X%02X", Int(r.rounded()), Int(g.rounded()), Int(b.rounded()))
                    overlays[coord] = SpreadsheetConditionalOverlay(fillHex: hex, textHex: "111827")
                }
            }
        }
        return overlays
    }

    /// Calcula estadísticas avanzadas (Conteo, No vacías, Numéricas, Únicas, Suma, Promedio, Mín, Máx, Mediana, Desv. Estándar).
    public static func computeAdvancedStats(for values: [String]) -> SpreadsheetAdvancedStats {
        guard !values.isEmpty else { return .empty }
        var nonEmpty = 0
        var uniqueValues = Set<String>()
        var numbers: [Double] = []
        numbers.reserveCapacity(values.count)

        for raw in values {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                nonEmpty += 1
                uniqueValues.insert(trimmed.lowercased())
                if let parsed = CSVDocumentEngine.parseFlexibleNumber(trimmed) {
                    numbers.append(parsed)
                }
            }
        }

        guard !numbers.isEmpty else {
            return SpreadsheetAdvancedStats(
                totalSelected: values.count,
                nonEmptyCount: nonEmpty,
                numericCount: 0,
                uniqueCount: uniqueValues.count,
                sum: 0, average: 0, min: 0, max: 0, median: 0, stdDev: 0
            )
        }

        let sorted = numbers.sorted()
        let count = Double(sorted.count)
        let sum = sorted.reduce(0, +)
        let avg = sum / count
        let median: Double = (sorted.count % 2 == 1)
            ? sorted[sorted.count / 2]
            : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2.0
        let variance = sorted.reduce(0.0) { $0 + pow($1 - avg, 2.0) } / count
        let stdDev = sqrt(variance)

        return SpreadsheetAdvancedStats(
            totalSelected: values.count,
            nonEmptyCount: nonEmpty,
            numericCount: sorted.count,
            uniqueCount: uniqueValues.count,
            sum: sum,
            average: avg,
            min: sorted.first ?? 0,
            max: sorted.last ?? 0,
            median: median,
            stdDev: stdDev
        )
    }

    /// Evalúa fórmulas rápidas estándar (`=SUM(A2:A10)`, `=AVERAGE(...)`, `=MIN(...)`, `=MAX(...)`, `=COUNT(...)`).
    public func evaluateSimpleFormula(_ rawFormula: String) -> String? {
        let trimmed = rawFormula.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("=") else { return nil }
        let expr = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let openIdx = expr.firstIndex(of: "("),
              let closeIdx = expr.lastIndex(of: ")"),
              openIdx < closeIdx else {
            return nil
        }

        let funcName = expr[..<openIdx].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let arg = String(expr[expr.index(after: openIdx)..<closeIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = arg.split(separator: ":").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2,
              let startCoord = parseSimpleCellRef(parts[0]),
              let endCoord = parseSimpleCellRef(parts[1]) else {
            return nil
        }

        let minR = max(0, min(startCoord.row, endCoord.row))
        let maxR = min(rows.count - 1, max(startCoord.row, endCoord.row))
        let minC = max(0, min(startCoord.col, endCoord.col))
        let maxC = min(columnCount - 1, max(startCoord.col, endCoord.col))
        guard minR <= maxR, minC <= maxC else { return nil }

        var values: [String] = []
        values.reserveCapacity((maxR - minR + 1) * (maxC - minC + 1))
        for r in minR...maxR {
            for c in minC...maxC {
                values.append(value(at: r, col: c))
            }
        }
        let stats = Self.computeStats(for: values)

        let numberResult: Double
        switch funcName {
        case "SUM", "SUMA":
            numberResult = stats.sum
        case "AVERAGE", "AVG", "PROMEDIO":
            numberResult = stats.numericCount > 0 ? stats.average : 0
        case "MIN":
            numberResult = stats.numericCount > 0 ? stats.min : 0
        case "MAX":
            numberResult = stats.numericCount > 0 ? stats.max : 0
        case "COUNT", "CONTAR":
            return "\(stats.numericCount)"
        case "COUNTA", "CONTARA":
            return "\(stats.nonEmptyCount)"
        default:
            return nil
        }

        if numberResult.rounded() == numberResult && abs(numberResult) < 1e15 {
            return String(format: "%.0f", numberResult)
        }
        return String(format: "%.2f", numberResult)
    }

    private func parseSimpleCellRef(_ ref: String) -> SpreadsheetCellCoord? {
        var letters = ""
        var digits = ""
        for ch in ref {
            if ch.isLetter {
                letters.append(ch)
            } else if ch.isNumber {
                digits.append(ch)
            }
        }
        guard let col = Self.excelColumnIndex(from: letters),
              let rowOneBased = Int(digits), rowOneBased >= 1 else {
            return nil
        }
        return SpreadsheetCellCoord(row: rowOneBased - 1, col: col)
    }

    /// Genera nombre de columna estilo Excel (`0 -> A`, `25 -> Z`, `26 -> AA`).
    public static func excelColumnName(for index: Int) -> String {
        guard index >= 0 else { return "" }
        var n = index
        var letters = ""
        repeat {
            let rem = n % 26
            if let scalar = UnicodeScalar(65 + rem) {
                letters = String(Character(scalar)) + letters
            }
            n = (n / 26) - 1
        } while n >= 0
        return letters
    }

    /// Convierte un nombre de columna estilo Excel (`"AB"`) a índice base 0 (`27`).
    public static func excelColumnIndex(from letters: String) -> Int? {
        let upper = letters.uppercased()
        guard !upper.isEmpty else { return nil }
        var result = 0
        for scalar in upper.unicodeScalars {
            guard scalar.value >= 65 && scalar.value <= 90 else { return nil }
            result = result * 26 + Int(scalar.value - 64)
        }
        return result - 1
    }

    /// Calcula estadísticas instantáneas (`Suma`, `Promedio`, `Mín`, `Máx`) para un conjunto de valores.
    public static func computeStats(for values: [String]) -> SpreadsheetSelectionStats {
        guard !values.isEmpty else { return .empty }
        var nonEmpty = 0
        var numbers: [Double] = []
        numbers.reserveCapacity(values.count)

        for raw in values {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                nonEmpty += 1
                if let parsed = CSVDocumentEngine.parseFlexibleNumber(trimmed) {
                    numbers.append(parsed)
                }
            }
        }

        if numbers.isEmpty {
            return SpreadsheetSelectionStats(
                totalSelected: values.count,
                nonEmptyCount: nonEmpty,
                numericCount: 0,
                sum: 0, average: 0, min: 0, max: 0
            )
        }

        let sum = numbers.reduce(0, +)
        return SpreadsheetSelectionStats(
            totalSelected: values.count,
            nonEmptyCount: nonEmpty,
            numericCount: numbers.count,
            sum: sum,
            average: sum / Double(numbers.count),
            min: numbers.min() ?? 0,
            max: numbers.max() ?? 0
        )
    }
}

/// Resultado de lectura de un archivo `.csv` / `.tsv`.
public struct CSVLoadedDocument: Sendable, Equatable {
    public var table: SpreadsheetTableData
    public var detectedDelimiter: Character
    public var encodingName: String
    public var wasTruncated: Bool
    public var totalSourceBytes: Int

    public init(
        table: SpreadsheetTableData,
        detectedDelimiter: Character,
        encodingName: String,
        wasTruncated: Bool = false,
        totalSourceBytes: Int = 0
    ) {
        self.table = table
        self.detectedDelimiter = detectedDelimiter
        self.encodingName = encodingName
        self.wasTruncated = wasTruncated
        self.totalSourceBytes = totalSourceBytes
    }
}

// MARK: - Motor RFC-4180 para CSV / TSV

public enum CSVDocumentEngine {

    /// Límite de seguridad para mantener respuesta instantánea en archivos gigantes (12 MB).
    public static let maxPreviewBytes = 12_000_000

    /// Lee y parsea un archivo CSV/TSV desde disco detectando automáticamente codificación y delimitador.
    public static func load(
        from url: URL,
        forcedDelimiter: CSVDelimiterOption = .auto
    ) throws -> CSVLoadedDocument {
        let rawData = try Data(contentsOf: url, options: .mappedIfSafe)
        let totalBytes = rawData.count
        let wasTruncated = totalBytes > maxPreviewBytes
        let workingData = wasTruncated ? rawData.prefix(maxPreviewBytes) : rawData[...]

        let (text, encodingName) = decodeText(from: Data(workingData))
        let delimiter: Character
        if let forced = forcedDelimiter.character {
            delimiter = forced
        } else if url.pathExtension.lowercased() == "tsv" {
            delimiter = "\t"
        } else {
            delimiter = detectDelimiter(in: text)
        }

        let parsedRows = parseRows(from: text, delimiter: delimiter)
        let table = SpreadsheetTableData(
            sheetName: url.deletingPathExtension().lastPathComponent,
            rows: parsedRows.isEmpty ? [[""]] : parsedRows
        )

        return CSVLoadedDocument(
            table: table,
            detectedDelimiter: delimiter,
            encodingName: encodingName,
            wasTruncated: wasTruncated,
            totalSourceBytes: totalBytes
        )
    }

    /// Decodifica texto manejando BOM UTF-8, UTF-16 y fallback Windows-1252 / ISO-Latin-1.
    public static func decodeText(from data: Data) -> (String, String) {
        if data.starts(with: [0xEF, 0xBB, 0xBF]),
           let str = String(data: data.dropFirst(3), encoding: .utf8) {
            return (str, "UTF-8 (BOM)")
        }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let str = String(data: data, encoding: .utf16) {
            return (str, "UTF-16")
        }
        if let str = String(data: data, encoding: .utf8) {
            return (str, "UTF-8")
        }
        if let str = String(data: data, encoding: .windowsCP1252) {
            return (str, "Windows-1252")
        }
        if let str = String(data: data, encoding: .isoLatin1) {
            return (str, "ISO-8859-1")
        }
        return (String(decoding: data, as: UTF8.self), "UTF-8")
    }

    /// Detecta automáticamente el separador más consistente entre `,`, `;`, `\t` y `|` leyendo solo los primeros ~32 KB.
    public static func detectDelimiter(in text: String) -> Character {
        let candidates: [Character] = [",", ";", "\t", "|"]
        // Muestrear únicamente el prefijo del archivo para evitar dividir millones de bytes en líneas
        let prefixSlice = text.utf8.prefix(32_768)
        let sampleText = String(decoding: prefixSlice, as: UTF8.self)
        let sampleLines = sampleText
            .split(whereSeparator: \.isNewline)
            .prefix(40)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

        guard !sampleLines.isEmpty else { return "," }

        var bestChar: Character = ","
        var bestScore: Double = -1.0

        for candidate in candidates {
            var counts: [Int] = []
            counts.reserveCapacity(sampleLines.count)
            for line in sampleLines {
                var inQuotes = false
                var count = 0
                for ch in line {
                    if ch == "\"" {
                        inQuotes.toggle()
                    } else if ch == candidate && !inQuotes {
                        count += 1
                    }
                }
                counts.append(count)
            }

            let nonZero = counts.filter { $0 > 0 }
            guard !nonZero.isEmpty else { continue }
            let avg = Double(counts.reduce(0, +)) / Double(counts.count)
            let variance = counts.reduce(0.0) { $0 + pow(Double($1) - avg, 2.0) } / Double(counts.count)
            // Premia alta presencia de separadores con baja varianza entre filas (columnas regulares)
            let consistency = 1.0 / (1.0 + variance)
            let coverage = Double(nonZero.count) / Double(counts.count)
            let score = avg * consistency * coverage

            if score > bestScore {
                bestScore = score
                bestChar = candidate
            }
        }

        return bestChar
    }

    /// Parser RFC-4180 de alto rendimiento sobre bytes UTF-8 (20×–50× más rápido y 16× menos RAM que `[Character]`):
    /// soporta comillas escapadas (`""`), saltos de línea embebidos y CRLF/LF.
    public static func parseRows(from text: String, delimiter: Character) -> [[String]] {
        let delimBytes = Array(String(delimiter).utf8)
        guard delimBytes.count == 1, let delimByte = delimBytes.first else {
            return parseRowsFallback(from: text, delimiter: delimiter)
        }

        let quoteByte: UInt8 = 0x22 // "
        let crByte: UInt8 = 0x0D    // \r
        let lfByte: UInt8 = 0x0A    // \n

        let bytes = Array(text.utf8)
        let n = bytes.count
        var rows: [[String]] = []
        rows.reserveCapacity(min(65_536, max(16, n / 48)))

        var currentRow: [String] = []
        var fieldBuffer: [UInt8] = []
        fieldBuffer.reserveCapacity(128)
        var inQuotes = false
        var fieldHasData = false
        var i = 0

        @inline(__always)
        func flushField() -> String {
            if fieldBuffer.isEmpty {
                fieldHasData = false
                return ""
            }
            let str = String(decoding: fieldBuffer, as: UTF8.self)
            fieldBuffer.removeAll(keepingCapacity: true)
            fieldHasData = false
            return str
        }

        while i < n {
            let b = bytes[i]
            if inQuotes {
                if b == quoteByte {
                    if i + 1 < n && bytes[i + 1] == quoteByte {
                        fieldBuffer.append(quoteByte)
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    fieldBuffer.append(b)
                }
            } else {
                if b == quoteByte && !fieldHasData && fieldBuffer.isEmpty {
                    inQuotes = true
                    fieldHasData = true
                } else if b == delimByte {
                    currentRow.append(flushField())
                } else if b == crByte || b == lfByte {
                    if b == crByte && i + 1 < n && bytes[i + 1] == lfByte {
                        i += 1
                    }
                    currentRow.append(flushField())
                    rows.append(currentRow)
                    currentRow = []
                } else {
                    fieldBuffer.append(b)
                    fieldHasData = true
                }
            }
            i += 1
        }

        if fieldHasData || !fieldBuffer.isEmpty || !currentRow.isEmpty {
            currentRow.append(flushField())
            rows.append(currentRow)
        }

        // Quitar última fila totalmente vacía si proviene de salto de línea final
        while rows.count > 1, let last = rows.last, last.allSatisfy({ $0.isEmpty }) {
            rows.removeLast()
        }

        return rows
    }

    private static func parseRowsFallback(from text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        let chars = Array(text)
        let n = chars.count
        var i = 0

        while i < n {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < n && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" && currentField.isEmpty {
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\r" || ch == "\n" {
                    if ch == "\r" && i + 1 < n && chars[i + 1] == "\n" {
                        i += 1
                    }
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }

        while rows.count > 1, let last = rows.last, last.allSatisfy({ $0.isEmpty }) {
            rows.removeLast()
        }

        return rows
    }

    /// Serializa las filas de vuelta a texto RFC-4180 escapando comillas, delimitadores y saltos de línea.
    public static func serialize(rows: [[String]], delimiter: Character, alwaysQuote: Bool = false) -> String {
        let delimStr = String(delimiter)
        return rows.map { row in
            row.map { field in
                let needsQuotes = alwaysQuote
                    || field.contains(delimiter)
                    || field.contains("\"")
                    || field.contains("\n")
                    || field.contains("\r")
                if needsQuotes {
                    let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
                    return "\"\(escaped)\""
                }
                return field
            }.joined(separator: delimStr)
        }.joined(separator: "\n") + "\n"
    }

    /// Guarda la tabla como CSV/TSV UTF-8 de forma atómica.
    public static func save(rows: [[String]], delimiter: Character, alwaysQuote: Bool = false, to url: URL) throws {
        let output = serialize(rows: rows, delimiter: delimiter, alwaysQuote: alwaysQuote)
        try output.write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: - Formateadores de Exportación / Portapapeles (Markdown, JSON, HTML)

    public static func formatAsMarkdownTable(rows: [[String]], firstRowIsHeader: Bool) -> String {
        guard !rows.isEmpty else { return "" }
        let colCount = max(1, rows.map(\.count).max() ?? 1)

        func escapeMD(_ text: String) -> String {
            text
                .replacingOccurrences(of: "|", with: "\\|")
                .replacingOccurrences(of: "\r\n", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
        }

        let headerCells: [String]
        let bodyRows: [[String]]
        if firstRowIsHeader {
            let first = rows[0]
            headerCells = (0..<colCount).map { c in
                let raw = c < first.count ? escapeMD(first[c]) : ""
                return raw.isEmpty ? SpreadsheetTableData.excelColumnName(for: c) : raw
            }
            bodyRows = Array(rows.dropFirst())
        } else {
            headerCells = (0..<colCount).map { SpreadsheetTableData.excelColumnName(for: $0) }
            bodyRows = rows
        }

        var lines: [String] = []
        lines.reserveCapacity(bodyRows.count + 2)
        lines.append("| " + headerCells.joined(separator: " | ") + " |")
        lines.append("| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |")
        for row in bodyRows {
            let cells = (0..<colCount).map { c in
                c < row.count ? escapeMD(row[c]) : ""
            }
            lines.append("| " + cells.joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func formatAsJSON(rows: [[String]], firstRowIsHeader: Bool) -> String {
        guard !rows.isEmpty else { return "[]\n" }
        let colCount = max(1, rows.map(\.count).max() ?? 1)

        if firstRowIsHeader && rows.count >= 1 {
            var rawHeaders: [String] = []
            var usedCounts: [String: Int] = [:]
            for c in 0..<colCount {
                let raw = (c < rows[0].count ? rows[0][c] : "").trimmingCharacters(in: .whitespacesAndNewlines)
                let base = raw.isEmpty ? SpreadsheetTableData.excelColumnName(for: c) : raw
                let count = usedCounts[base, default: 0] + 1
                usedCounts[base] = count
                rawHeaders.append(count == 1 ? base : "\(base)_\(count)")
            }

            let objects: [[String: Any]] = rows.dropFirst().map { row in
                var dict: [String: Any] = [:]
                for c in 0..<colCount {
                    dict[rawHeaders[c]] = c < row.count ? row[c] : ""
                }
                return dict
            }
            if let data = try? JSONSerialization.data(withJSONObject: objects, options: [.prettyPrinted, .sortedKeys]),
               let str = String(data: data, encoding: .utf8) {
                return str + "\n"
            }
        } else {
            if let data = try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted]),
               let str = String(data: data, encoding: .utf8) {
                return str + "\n"
            }
        }
        return "[]\n"
    }

    public static func formatAsHTMLTable(
        rows: [[String]],
        title: String,
        firstRowIsHeader: Bool,
        styles: [SpreadsheetCellCoord: SpreadsheetCellStyle] = [:]
    ) -> String {
        func esc(_ text: String) -> String {
            text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }

        func cssForCell(row: Int, col: Int) -> String {
            guard let st = styles[SpreadsheetCellCoord(row: row, col: col)], !st.isDefault else { return "" }
            var parts: [String] = []
            if st.isBold { parts.append("font-weight:700") }
            if st.isItalic { parts.append("font-style:italic") }
            if st.isUnderline && st.isStrikethrough {
                parts.append("text-decoration:underline line-through")
            } else if st.isUnderline {
                parts.append("text-decoration:underline")
            } else if st.isStrikethrough {
                parts.append("text-decoration:line-through")
            }
            switch st.alignment {
            case .leading: break
            case .center: parts.append("text-align:center")
            case .trailing: parts.append("text-align:right")
            }
            switch st.verticalAlignment {
            case .top: parts.append("vertical-align:top")
            case .middle: parts.append("vertical-align:middle")
            case .bottom: parts.append("vertical-align:bottom")
            }
            if let fg = st.textColorHex?.replacingOccurrences(of: "#", with: ""), fg.count >= 6 {
                parts.append("color:#\(fg.suffix(6))")
            }
            if let bg = st.fillColorHex?.replacingOccurrences(of: "#", with: ""), bg.count >= 6 {
                parts.append("background-color:#\(bg.suffix(6))")
            }
            if let fam = st.fontFamily, !fam.isEmpty {
                parts.append("font-family:'\(esc(fam))',sans-serif")
            }
            if let sz = st.fontSize, sz > 0 {
                parts.append("font-size:\(Int(sz.rounded()))px")
            }
            return parts.isEmpty ? "" : " style=\"\(parts.joined(separator: ";"))\""
        }

        let colCount = max(1, rows.map(\.count).max() ?? 1)
        var html = """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="UTF-8">
        <title>\(esc(title))</title>
        <style>
          body { font-family: -apple-system, BlinkMacSystemFont, "Helvetica Neue", Arial, sans-serif; font-size: 12px; color: #1f2328; margin: 16px; }
          h2 { font-size: 15px; margin: 0 0 12px 0; }
          table { border-collapse: collapse; width: 100%; }
          th, td { border: 1px solid #d0d7de; padding: 6px 8px; text-align: left; vertical-align: top; }
          th { background: #f3f6fa; font-weight: 600; }
          tbody tr:nth-child(even) { background: #fafbfc; }
        </style>
        </head>
        <body>
        <h2>\(esc(title))</h2>
        <table>
        """

        if firstRowIsHeader, let first = rows.first {
            html += "<thead><tr>"
            for c in 0..<colCount {
                let val = c < first.count ? esc(first[c]) : ""
                html += "<th\(cssForCell(row: 0, col: c))>\(val)</th>"
            }
            html += "</tr></thead><tbody>\n"
            for r in 1..<rows.count {
                html += "<tr>"
                for c in 0..<colCount {
                    let val = c < rows[r].count ? esc(rows[r][c]) : ""
                    html += "<td\(cssForCell(row: r, col: c))>\(val)</td>"
                }
                html += "</tr>\n"
            }
            html += "</tbody>"
        } else {
            html += "<tbody>\n"
            for r in 0..<rows.count {
                html += "<tr>"
                for c in 0..<colCount {
                    let val = c < rows[r].count ? esc(rows[r][c]) : ""
                    html += "<td\(cssForCell(row: r, col: c))>\(val)</td>"
                }
                html += "</tr>\n"
            }
            html += "</tbody>"
        }

        html += "</table></body></html>\n"
        return html
    }

    // MARK: - Portapapeles TSV (Compatible con Excel, Google Sheets, Numbers)

    public static func formatForClipboard(matrix: [[String]]) -> String {
        matrix.map { row in
            row.map { cell in
                cell
                    .replacingOccurrences(of: "\t", with: " ")
                    .replacingOccurrences(of: "\r\n", with: " ")
                    .replacingOccurrences(of: "\n", with: " ")
            }.joined(separator: "\t")
        }.joined(separator: "\n")
    }

    public static func parseClipboardMatrix(_ rawText: String) -> [[String]] {
        let trimmed = rawText.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return [] }
        if trimmed.contains("\t") {
            return parseRows(from: trimmed, delimiter: "\t")
        }
        if trimmed.contains("\n") || trimmed.contains("\r") {
            // Varias líneas sin tabs: pegar como columna vertical o detectar CSV si es consistente
            let lines = trimmed.components(separatedBy: .newlines)
            return lines.map { [$0] }
        }
        return [[trimmed]]
    }

    // MARK: - Ordenamiento Inteligente (Numérico, Fechas y Texto Natural)

    /// Parsea números con formatos internacionales (`$1,234.50`, `1.234,50`, `-42%`, `€ 99,90`, `$ (1,234.50)`).
    public static func parseFlexibleNumber(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let isPercent = s.hasSuffix("%")
        if isPercent { s.removeLast() }

        // Remover monedas y espacios
        for token in ["US$", "ARS", "USD", "EUR", "$", "€", "£", "¥", " "] {
            s = s.replacingOccurrences(of: token, with: "")
        }
        guard !s.isEmpty else { return nil }

        // Soportar paréntesis contables para negativos: `(1,234.50)` -> `-1,234.50`
        var isAccountingNegative = false
        if s.hasPrefix("(") && s.hasSuffix(")") && s.count > 2 {
            s.removeFirst()
            s.removeLast()
            isAccountingNegative = true
        }
        guard !s.isEmpty else { return nil }

        // Normalizar separadores decimales y de miles
        let hasDot = s.contains(".")
        let hasComma = s.contains(",")
        if hasDot && hasComma {
            if let lastDot = s.lastIndex(of: "."), let lastComma = s.lastIndex(of: ",") {
                if lastComma > lastDot {
                    // Formato europeo/latam: 1.234,56
                    s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                } else {
                    // Formato US: 1,234.56
                    s = s.replacingOccurrences(of: ",", with: "")
                }
            }
        } else if hasComma {
            // Si hay exactamente una coma seguida de 1-2 dígitos (ej. 12,50), tratar como decimal
            let parts = s.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2 && parts[1].count != 3 {
                s = s.replacingOccurrences(of: ",", with: ".")
            } else {
                s = s.replacingOccurrences(of: ",", with: "")
            }
        }

        guard var num = Double(s), num.isFinite else { return nil }
        if isAccountingNegative { num = -abs(num) }
        return num
    }

    public static func compareCellValues(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = lhs.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = rhs.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty && b.isEmpty { return .orderedSame }
        if a.isEmpty { return .orderedDescending }
        if b.isEmpty { return .orderedAscending }

        if let na = parseFlexibleNumber(a), let nb = parseFlexibleNumber(b) {
            if na < nb { return .orderedAscending }
            if na > nb { return .orderedDescending }
            return .orderedSame
        }

        return a.localizedStandardCompare(b)
    }
}
