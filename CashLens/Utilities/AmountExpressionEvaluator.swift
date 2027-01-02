import Foundation

/// Evaluates the amount expression typed on Add and Edit Expense.
///
/// Operators live in the app, so the amount field can stay on the
/// decimal pad. Multiplication and division bind tighter than addition
/// and subtraction. The result is rounded to the currency's fraction
/// digits. An incomplete expression, a divide by zero, or a result
/// that is not a positive amount returns nil so Save stays disabled.
enum AmountExpressionEvaluator {
    static func evaluate(
        _ expression: String,
        fractionDigits: Int,
        decimalSeparator: String = Locale.current.decimalSeparator ?? "."
    ) -> Double? {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let tokens = tokenize(trimmed, decimalSeparator: decimalSeparator) else { return nil }
        guard let value = evaluate(tokens) else { return nil }
        guard value.isFinite, value > 0 else { return nil }
        return MoneyFormat.rounded(value, fractionDigits: fractionDigits)
    }

    /// True when the string is only a plain amount, with no operator.
    static func isPlainAmount(_ expression: String) -> Bool {
        !expression.contains(where: { "+-−×÷*/".contains($0) })
    }

    /// The number the decimal pad is editing: the digits after the last
    /// operator, or the whole string when there is no operator.
    static func trailingOperand(of expression: String) -> String {
        let operators = Set<Character>("+-−×÷*/")
        var index = expression.endIndex
        while index > expression.startIndex {
            let previous = expression.index(before: index)
            if operators.contains(expression[previous]) { break }
            index = previous
        }
        return String(expression[index...])
    }
}

/// Keeps the decimal-pad field on the number after the last operator.
///
/// After an operator, iPad can write the previous digits back into the
/// field. That write-back must not become the next number. Once the
/// field has been seen empty, the next digits are a new number, even
/// when they match the number before the operator (`1+1`).
struct AmountKeypadSession: Equatable {
    var awaitingFreshOperand = false
    var stalePadValue = ""
    var sawEmptyPad = false

    mutating func beginFreshOperand(currentPad: String) {
        stalePadValue = currentPad
        awaitingFreshOperand = true
        sawEmptyPad = currentPad.isEmpty
    }

    mutating func finishFreshOperand() {
        awaitingFreshOperand = false
        stalePadValue = ""
        sawEmptyPad = false
    }

    /// Returns the pad text to apply, or nil when the edit is the old
    /// number coming back and the field should be cleared again.
    mutating func padValue(forIncoming raw: String) -> String? {
        let cleaned = String(raw.filter { $0.isNumber || $0 == "." || $0 == "," })
        guard awaitingFreshOperand else { return cleaned }
        if cleaned.isEmpty {
            sawEmptyPad = true
            return ""
        }
        if !sawEmptyPad, !stalePadValue.isEmpty, cleaned == stalePadValue {
            return nil
        }
        if !sawEmptyPad, !stalePadValue.isEmpty, cleaned.hasPrefix(stalePadValue) {
            let fresh = String(cleaned.dropFirst(stalePadValue.count))
            awaitingFreshOperand = false
            sawEmptyPad = true
            return fresh
        }
        awaitingFreshOperand = false
        sawEmptyPad = true
        return cleaned
    }

    /// Replaces the trailing operand of `expression` with `padValue`.
    static func expression(_ expression: String, replacingTrailingOperandWith padValue: String) -> String {
        let operand = AmountExpressionEvaluator.trailingOperand(of: expression)
        return String(expression.dropLast(operand.count)) + padValue
    }
}

extension AmountExpressionEvaluator {
    private enum Token {
        case number(Double)
        case op(Character)
    }

    private static func tokenize(_ expression: String, decimalSeparator: String) -> [Token]? {
        let separator = decimalSeparator.isEmpty ? "." : decimalSeparator
        var tokens: [Token] = []
        var index = expression.startIndex
        var expectNumber = true

        while index < expression.endIndex {
            let character = expression[index]
            if character == " " {
                index = expression.index(after: index)
                continue
            }
            if expectNumber {
                var raw = ""
                var sawSeparator = false
                var cursor = index
                while cursor < expression.endIndex {
                    let next = expression[cursor]
                    if next.isNumber {
                        raw.append(next)
                    } else if String(next) == separator || next == "." || next == "," {
                        // The locale separator is the decimal mark. A second
                        // separator, or the other mark, makes the number invalid.
                        if sawSeparator { return nil }
                        if String(next) != separator && next != "." { return nil }
                        sawSeparator = true
                        raw.append(".")
                    } else {
                        break
                    }
                    cursor = expression.index(after: cursor)
                }
                guard !raw.isEmpty, raw != ".", let value = Double(raw) else { return nil }
                tokens.append(.number(value))
                index = cursor
                expectNumber = false
            } else {
                guard let op = normalizedOperator(character) else { return nil }
                tokens.append(.op(op))
                index = expression.index(after: index)
                expectNumber = true
            }
        }

        // A trailing operator is incomplete.
        guard !expectNumber, !tokens.isEmpty else { return nil }
        return tokens
    }

    private static func normalizedOperator(_ character: Character) -> Character? {
        switch character {
        case "+", "＋": return "+"
        case "-", "−", "–": return "-"
        case "*", "×", "x", "X": return "*"
        case "/", "÷": return "/"
        default: return nil
        }
    }

    private static func evaluate(_ tokens: [Token]) -> Double? {
        var values: [Double] = []
        var ops: [Character] = []

        func apply() -> Bool {
            guard let op = ops.popLast(), values.count >= 2 else { return false }
            let rhs = values.removeLast()
            let lhs = values.removeLast()
            switch op {
            case "+": values.append(lhs + rhs)
            case "-": values.append(lhs - rhs)
            case "*": values.append(lhs * rhs)
            case "/":
                guard rhs != 0 else { return false }
                values.append(lhs / rhs)
            default: return false
            }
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
                    guard apply() else { return nil }
                }
                ops.append(op)
            }
        }
        while !ops.isEmpty {
            guard apply() else { return nil }
        }
        guard values.count == 1 else { return nil }
        return values[0]
    }
}
