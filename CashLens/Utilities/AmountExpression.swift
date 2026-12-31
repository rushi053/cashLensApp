import Foundation

/// Evaluates a short amount expression typed in Add Expense.
///
/// A string with no operator is returned to `parse` unchanged, so
/// ordinary entry, decimals, and grouping stay exactly as they are.
/// Operators are `+ - * /` and the `× ÷` glyphs. Each operand is
/// parsed with the same function the amount field already uses.
enum AmountExpression {
    private static let operators: Set<Character> = ["+", "-", "*", "/", "×", "÷"]

    /// True when the string contains a binary operator. A single
    /// leading minus is not treated as an expression, so a pasted
    /// "-12" still goes through the existing parser.
    static func isExpression(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let body = trimmed.first == "-" ? String(trimmed.dropFirst()) : trimmed
        return body.contains { operators.contains($0) }
    }

    static func value(of raw: String, parse: (String) -> Double?) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isExpression(trimmed) else { return parse(trimmed) }
        guard let tokens = tokenize(trimmed, parse: parse) else { return nil }
        return evaluate(tokens)
    }

    /// Plain number the amount field can store after `=`.
    /// Uses a dot decimal so the existing parser's fallback accepts it
    /// in every locale. Whole numbers drop the fraction.
    static func plainString(for value: Double) -> String {
        let posix = Locale(identifier: "en_US_POSIX")
        if value.rounded() == value, abs(value) < 1_000_000_000_000 {
            return String(format: "%.0f", locale: posix, value)
        }
        return String(format: "%.2f", locale: posix, value)
    }

    private enum Token {
        case number(Double)
        case op(Character)
    }

    private static func tokenize(_ raw: String, parse: (String) -> Double?) -> [Token]? {
        var tokens: [Token] = []
        var operand = ""
        var expectOperand = true

        func flushOperand() -> Bool {
            let piece = operand.trimmingCharacters(in: .whitespacesAndNewlines)
            operand = ""
            guard !piece.isEmpty, let value = parse(piece), value.isFinite else { return false }
            tokens.append(.number(value))
            return true
        }

        for character in raw {
            if character == " " {
                if !expectOperand { operand.append(character) }
                continue
            }
            let normalized: Character
            switch character {
            case "×": normalized = "*"
            case "÷": normalized = "/"
            default: normalized = character
            }
            if operators.contains(character) || normalized == "*" || normalized == "/" {
                if expectOperand { return nil }
                guard flushOperand() else { return nil }
                tokens.append(.op(normalized))
                expectOperand = true
            } else {
                operand.append(character)
                expectOperand = false
            }
        }
        if expectOperand { return nil }
        guard flushOperand() else { return nil }
        return tokens
    }

    private static func evaluate(_ tokens: [Token]) -> Double? {
        var values: [Double] = []
        var ops: [Character] = []

        func apply(_ op: Character) -> Bool {
            guard values.count >= 2 else { return false }
            let rhs = values.removeLast()
            let lhs = values.removeLast()
            let result: Double
            switch op {
            case "+": result = lhs + rhs
            case "-": result = lhs - rhs
            case "*": result = lhs * rhs
            case "/":
                guard rhs != 0 else { return false }
                result = lhs / rhs
            default: return false
            }
            guard result.isFinite else { return false }
            values.append(result)
            return true
        }

        func precedence(_ op: Character) -> Int {
            (op == "*" || op == "/") ? 2 : 1
        }

        for token in tokens {
            switch token {
            case .number(let value):
                values.append(value)
            case .op(let op):
                while let last = ops.last, precedence(last) >= precedence(op) {
                    ops.removeLast()
                    guard apply(last) else { return nil }
                }
                ops.append(op)
            }
        }
        while let last = ops.popLast() {
            guard apply(last) else { return nil }
        }
        guard values.count == 1, let result = values.first, result.isFinite else { return nil }
        return result
    }
}
