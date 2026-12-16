import Foundation

/// Motor de evaluación de fórmulas en vivo para MacSheets y el Editor de Excel/CSV (#32).
/// Soporta `SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `COUNTA`, `IF`, `AND`, `OR`, `ROUND`, `ABS`, `CONCAT`, `SUMIF`, `COUNTIF`, `VLOOKUP`, `XLOOKUP`, rangos y porcentajes.
public enum SpreadsheetFormulaEngine {

    public static func recalculateAllFormulas(in table: inout SpreadsheetTableData) {
        guard !table.formulas.isEmpty else { return }
        var cache: [SpreadsheetCellCoord: Value] = [:]
        var visiting = Set<SpreadsheetCellCoord>()

        for coord in table.formulas.keys {
            let val = evaluateCell(coord: coord, table: table, cache: &cache, visiting: &visiting)
            table.ensureBounds(row: coord.row, col: coord.col)
            table.rows[coord.row][coord.col] = val.displayString
        }
    }

    public static func evaluateSingle(formula: String, in table: SpreadsheetTableData) -> String {
        var cache: [SpreadsheetCellCoord: Value] = [:]
        var visiting = Set<SpreadsheetCellCoord>()
        return evaluateExpression(formula, table: table, cache: &cache, visiting: &visiting).displayString
    }

    private enum Value {
        case number(Double)
        case text(String)
        case bool(Bool)
        case error(String)

        var asDouble: Double? {
            switch self {
            case .number(let n): return n
            case .bool(let b): return b ? 1 : 0
            case .text(let s):
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasSuffix("%"), let p = Double(trimmed.dropLast()) {
                    return p / 100.0
                }
                return Double(trimmed.replacingOccurrences(of: ",", with: ""))
            case .error:
                return nil
            }
        }

        var asBool: Bool {
            switch self {
            case .bool(let b): return b
            case .number(let n): return n != 0
            case .text(let s): return s.lowercased() == "true" || (!s.isEmpty && s != "0")
            case .error: return false
            }
        }

        var displayString: String {
            switch self {
            case .number(let n):
                if !n.isFinite { return "#DIV/0!" }
                if abs(n - n.rounded()) < 1e-9 {
                    return String(Int64(n.rounded()))
                }
                return String(format: "%.4g", n)
            case .text(let s): return s
            case .bool(let b): return b ? "TRUE" : "FALSE"
            case .error(let e): return e
            }
        }
    }

    private static func evaluateCell(
        coord: SpreadsheetCellCoord,
        table: SpreadsheetTableData,
        cache: inout [SpreadsheetCellCoord: Value],
        visiting: inout Set<SpreadsheetCellCoord>
    ) -> Value {
        if let cached = cache[coord] { return cached }
        if visiting.contains(coord) { return .error("#REF!") }
        visiting.insert(coord)
        defer { visiting.remove(coord) }

        let result: Value
        if let formula = table.formulas[coord], !formula.isEmpty {
            result = evaluateExpression(formula, table: table, cache: &cache, visiting: &visiting)
        } else {
            let raw = table.value(at: coord.row, col: coord.col)
            if let num = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")) {
                result = .number(num)
            } else {
                result = .text(raw)
            }
        }
        cache[coord] = result
        return result
    }

    private static func evaluateExpression(
        _ rawFormula: String,
        table: SpreadsheetTableData,
        cache: inout [SpreadsheetCellCoord: Value],
        visiting: inout Set<SpreadsheetCellCoord>
    ) -> Value {
        let body = rawFormula.trimmingCharacters(in: .whitespacesAndNewlines)
        let expr = body.hasPrefix("=") ? String(body.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) : body
        guard !expr.isEmpty else { return .text("") }

        var parser = Parser(input: expr, table: table)
        return parser.parseComparison(cache: &cache, visiting: &visiting)
    }

    private struct Parser {
        let chars: [Character]
        var index: Int = 0
        let table: SpreadsheetTableData

        init(input: String, table: SpreadsheetTableData) {
            self.chars = Array(input)
            self.table = table
        }

        mutating func skipWS() {
            while index < chars.count, chars[index].isWhitespace {
                index += 1
            }
        }

        mutating func peek() -> Character? {
            skipWS()
            return index < chars.count ? chars[index] : nil
        }

        mutating func match(_ str: String) -> Bool {
            skipWS()
            let target = Array(str)
            guard index + target.count <= chars.count else { return false }
            for i in 0..<target.count where chars[index + i] != target[i] {
                return false
            }
            index += target.count
            return true
        }

        mutating func parseComparison(cache: inout [SpreadsheetCellCoord: Value], visiting: inout Set<SpreadsheetCellCoord>) -> Value {
            let lhs = parseAddSub(cache: &cache, visiting: &visiting)
            for op in ["<>", "!=", "<=", ">=", "=", "<", ">"] {
                if match(op) {
                    let rhs = parseAddSub(cache: &cache, visiting: &visiting)
                    return compare(lhs, rhs, op: op)
                }
            }
            return lhs
        }

        private func compare(_ a: Value, _ b: Value, op: String) -> Value {
            if let na = a.asDouble, let nb = b.asDouble {
                switch op {
                case "=": return .bool(abs(na - nb) < 1e-9)
                case "<>", "!=": return .bool(abs(na - nb) >= 1e-9)
                case "<": return .bool(na < nb)
                case "<=": return .bool(na <= nb)
                case ">": return .bool(na > nb)
                case ">=": return .bool(na >= nb)
                default: return .bool(false)
                }
            }
            let sa = a.displayString.lowercased()
            let sb = b.displayString.lowercased()
            switch op {
            case "=": return .bool(sa == sb)
            case "<>", "!=": return .bool(sa != sb)
            case "<": return .bool(sa < sb)
            case "<=": return .bool(sa <= sb)
            case ">": return .bool(sa > sb)
            case ">=": return .bool(sa >= sb)
            default: return .bool(false)
            }
        }

        mutating func parseAddSub(cache: inout [SpreadsheetCellCoord: Value], visiting: inout Set<SpreadsheetCellCoord>) -> Value {
            var val = parseMulDiv(cache: &cache, visiting: &visiting)
            while true {
                if match("+") {
                    let rhs = parseMulDiv(cache: &cache, visiting: &visiting)
                    val = .number((val.asDouble ?? 0) + (rhs.asDouble ?? 0))
                } else if match("-") {
                    let rhs = parseMulDiv(cache: &cache, visiting: &visiting)
                    val = .number((val.asDouble ?? 0) - (rhs.asDouble ?? 0))
                } else if match("&") {
                    let rhs = parseMulDiv(cache: &cache, visiting: &visiting)
                    val = .text(val.displayString + rhs.displayString)
                } else {
                    break
                }
            }
            return val
        }

        mutating func parseMulDiv(cache: inout [SpreadsheetCellCoord: Value], visiting: inout Set<SpreadsheetCellCoord>) -> Value {
            var val = parseUnary(cache: &cache, visiting: &visiting)
            while true {
                if match("*") {
                    let rhs = parseUnary(cache: &cache, visiting: &visiting)
                    val = .number((val.asDouble ?? 0) * (rhs.asDouble ?? 0))
                } else if match("/") {
                    let rhs = parseUnary(cache: &cache, visiting: &visiting)
                    let denom = rhs.asDouble ?? 0
                    if denom == 0 { return .error("#DIV/0!") }
                    val = .number((val.asDouble ?? 0) / denom)
                } else if match("^") {
                    let rhs = parseUnary(cache: &cache, visiting: &visiting)
                    val = .number(pow(val.asDouble ?? 0, rhs.asDouble ?? 1))
                } else {
                    break
                }
            }
            return val
        }

        mutating func parseUnary(cache: inout [SpreadsheetCellCoord: Value], visiting: inout Set<SpreadsheetCellCoord>) -> Value {
            if match("-") {
                let inner = parseUnary(cache: &cache, visiting: &visiting)
                return .number(-(inner.asDouble ?? 0))
            }
            if match("+") {
                return parseUnary(cache: &cache, visiting: &visiting)
            }
            return parsePrimary(cache: &cache, visiting: &visiting)
        }

        mutating func parsePrimary(cache: inout [SpreadsheetCellCoord: Value], visiting: inout Set<SpreadsheetCellCoord>) -> Value {
            guard let ch = peek() else { return .error("#VALUE!") }

            if ch == "(" {
                index += 1
                let v = parseComparison(cache: &cache, visiting: &visiting)
                _ = match(")")
                return v
            }

            if ch == "\"" {
                index += 1
                var str = ""
                while index < chars.count, chars[index] != "\"" {
                    str.append(chars[index])
                    index += 1
                }
                if index < chars.count { index += 1 }
                return .text(str)
            }

            if ch.isNumber || ch == "." {
                var numStr = ""
                while index < chars.count, (chars[index].isNumber || chars[index] == ".") {
                    numStr.append(chars[index])
                    index += 1
                }
                var num = Double(numStr) ?? 0
                if index < chars.count && chars[index] == "%" {
                    index += 1
                    num /= 100.0
                }
                return .number(num)
            }

            // Identificador (función o referencia de celda)
            if ch.isLetter || ch == "$" {
                var token = ""
                while index < chars.count, (chars[index].isLetter || chars[index].isNumber || chars[index] == "$" || chars[index] == "_") {
                    token.append(chars[index])
                    index += 1
                }
                if peek() == "(" {
                    index += 1
                    return parseFunctionCall(name: token.uppercased(), cache: &cache, visiting: &visiting)
                }
                let cleanRef = token.replacingOccurrences(of: "$", with: "")
                if cleanRef.uppercased() == "TRUE" { return .bool(true) }
                if cleanRef.uppercased() == "FALSE" { return .bool(false) }
                if let coord = XLSXDocumentEngine.parseCellReference(cleanRef) {
                    return evaluateCell(coord: coord, table: table, cache: &cache, visiting: &visiting)
                }
                return .text(token)
            }

            return .error("#NAME?")
        }

        private mutating func parseRawArgRangeOrExpr(cache: inout [SpreadsheetCellCoord: Value], visiting: inout Set<SpreadsheetCellCoord>) -> (range: SpreadsheetCellRange?, value: Value?) {
            let saved = index
            skipWS()
            var token = ""
            while index < chars.count, (chars[index].isLetter || chars[index].isNumber || chars[index] == "$" || chars[index] == ":") {
                token.append(chars[index])
                index += 1
            }
            if token.contains(":"),
               let next = peek(), (next == "," || next == ";" || next == ")"),
               let range = SpreadsheetCellRange(excelRef: token.replacingOccurrences(of: "$", with: "")) {
                return (range, nil)
            }
            index = saved
            return (nil, parseComparison(cache: &cache, visiting: &visiting))
        }

        private mutating func parseFunctionCall(
            name: String,
            cache: inout [SpreadsheetCellCoord: Value],
            visiting: inout Set<SpreadsheetCellCoord>
        ) -> Value {
            var argSpecs: [(range: SpreadsheetCellRange?, value: Value?)] = []
            if peek() != ")" {
                while true {
                    argSpecs.append(parseRawArgRangeOrExpr(cache: &cache, visiting: &visiting))
                    if match(",") || match(";") { continue }
                    break
                }
            }
            _ = match(")")

            func expandNumbers(_ specs: [(range: SpreadsheetCellRange?, value: Value?)]) -> [Double] {
                var nums: [Double] = []
                for spec in specs {
                    if let r = spec.range {
                        for row in r.startRow...min(r.endRow, table.rows.count + 200) {
                            for col in r.startCol...min(r.endCol, table.columnCount + 50) {
                                let v = evaluateCell(coord: SpreadsheetCellCoord(row: row, col: col), table: table, cache: &cache, visiting: &visiting)
                                if let d = v.asDouble { nums.append(d) }
                            }
                        }
                    } else if let d = spec.value?.asDouble {
                        nums.append(d)
                    }
                }
                return nums
            }

            func expandStrings(_ specs: [(range: SpreadsheetCellRange?, value: Value?)]) -> [String] {
                var strs: [String] = []
                for spec in specs {
                    if let r = spec.range {
                        for row in r.startRow...min(r.endRow, table.rows.count + 200) {
                            for col in r.startCol...min(r.endCol, table.columnCount + 50) {
                                let v = evaluateCell(coord: SpreadsheetCellCoord(row: row, col: col), table: table, cache: &cache, visiting: &visiting)
                                strs.append(v.displayString)
                            }
                        }
                    } else if let v = spec.value {
                        strs.append(v.displayString)
                    }
                }
                return strs
            }

            switch name {
            case "SUM":
                return .number(expandNumbers(argSpecs).reduce(0, +))
            case "AVERAGE", "AVG":
                let nums = expandNumbers(argSpecs)
                return nums.isEmpty ? .error("#DIV/0!") : .number(nums.reduce(0, +) / Double(nums.count))
            case "MIN":
                return .number(expandNumbers(argSpecs).min() ?? 0)
            case "MAX":
                return .number(expandNumbers(argSpecs).max() ?? 0)
            case "COUNT":
                return .number(Double(expandNumbers(argSpecs).count))
            case "COUNTA":
                let nonEmpty = expandStrings(argSpecs).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                return .number(Double(nonEmpty.count))
            case "ABS":
                return .number(abs(argSpecs.first?.value?.asDouble ?? 0))
            case "ROUND":
                let n = argSpecs.first?.value?.asDouble ?? 0
                let digits = Int(argSpecs.dropFirst().first?.value?.asDouble ?? 0)
                let factor = pow(10.0, Double(digits))
                return .number((n * factor).rounded() / factor)
            case "CONCAT", "CONCATENATE":
                return .text(expandStrings(argSpecs).joined())
            case "IF":
                let cond = argSpecs.first?.value?.asBool ?? false
                if cond {
                    return argSpecs.count > 1 ? (argSpecs[1].value ?? .text("")) : .bool(true)
                } else {
                    return argSpecs.count > 2 ? (argSpecs[2].value ?? .text("")) : .bool(false)
                }
            case "AND":
                return .bool(argSpecs.allSatisfy { $0.value?.asBool ?? false })
            case "OR":
                return .bool(argSpecs.contains { $0.value?.asBool ?? false })
            case "COUNTIF":
                guard argSpecs.count >= 2, let r = argSpecs[0].range else { return .number(0) }
                let crit = argSpecs[1].value?.displayString ?? ""
                var matched = 0
                for row in r.startRow...min(r.endRow, table.rows.count + 200) {
                    for col in r.startCol...min(r.endCol, table.columnCount + 50) {
                        let v = evaluateCell(coord: SpreadsheetCellCoord(row: row, col: col), table: table, cache: &cache, visiting: &visiting)
                        if matchesCriteria(v, criteria: crit) { matched += 1 }
                    }
                }
                return .number(Double(matched))
            case "SUMIF":
                guard argSpecs.count >= 2, let r = argSpecs[0].range else { return .number(0) }
                let crit = argSpecs[1].value?.displayString ?? ""
                let sumRange = (argSpecs.count >= 3 ? argSpecs[2].range : nil) ?? r
                var total = 0.0
                for (dr, row) in (r.startRow...min(r.endRow, table.rows.count + 200)).enumerated() {
                    for (dc, col) in (r.startCol...min(r.endCol, table.columnCount + 50)).enumerated() {
                        let v = evaluateCell(coord: SpreadsheetCellCoord(row: row, col: col), table: table, cache: &cache, visiting: &visiting)
                        if matchesCriteria(v, criteria: crit) {
                            let sr = sumRange.startRow + dr
                            let sc = sumRange.startCol + dc
                            let sv = evaluateCell(coord: SpreadsheetCellCoord(row: sr, col: sc), table: table, cache: &cache, visiting: &visiting)
                            total += sv.asDouble ?? 0
                        }
                    }
                }
                return .number(total)
            case "VLOOKUP":
                guard argSpecs.count >= 3, let r = argSpecs[1].range else { return .error("#N/A") }
                let needle = (argSpecs[0].value?.displayString ?? "").lowercased()
                let colOffset = max(1, Int(argSpecs[2].value?.asDouble ?? 1)) - 1
                let targetCol = r.startCol + colOffset
                guard targetCol <= r.endCol else { return .error("#REF!") }
                for row in r.startRow...min(r.endRow, table.rows.count + 200) {
                    let keyVal = evaluateCell(coord: SpreadsheetCellCoord(row: row, col: r.startCol), table: table, cache: &cache, visiting: &visiting)
                    if keyVal.displayString.lowercased() == needle {
                        return evaluateCell(coord: SpreadsheetCellCoord(row: row, col: targetCol), table: table, cache: &cache, visiting: &visiting)
                    }
                }
                return .error("#N/A")
            case "XLOOKUP":
                guard argSpecs.count >= 3, let lookupR = argSpecs[1].range, let retR = argSpecs[2].range else { return .error("#N/A") }
                let needle = (argSpecs[0].value?.displayString ?? "").lowercased()
                for (dr, row) in (lookupR.startRow...min(lookupR.endRow, table.rows.count + 200)).enumerated() {
                    let keyVal = evaluateCell(coord: SpreadsheetCellCoord(row: row, col: lookupR.startCol), table: table, cache: &cache, visiting: &visiting)
                    if keyVal.displayString.lowercased() == needle {
                        return evaluateCell(coord: SpreadsheetCellCoord(row: retR.startRow + dr, col: retR.startCol), table: table, cache: &cache, visiting: &visiting)
                    }
                }
                return argSpecs.count >= 4 ? (argSpecs[3].value ?? .error("#N/A")) : .error("#N/A")
            default:
                return .error("#NAME?")
            }
        }

        private func matchesCriteria(_ val: Value, criteria: String) -> Bool {
            let c = criteria.trimmingCharacters(in: .whitespacesAndNewlines)
            for op in [">=", "<=", "<>", "!=", ">", "<", "="] {
                if c.hasPrefix(op) {
                    let rhsStr = String(c.dropFirst(op.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                    let rhs: Value = Double(rhsStr).map { .number($0) } ?? .text(rhsStr)
                    return compare(val, rhs, op: op).asBool
                }
            }
            return val.displayString.lowercased() == c.lowercased()
        }
    }
}
