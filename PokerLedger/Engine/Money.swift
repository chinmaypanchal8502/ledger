import Foundation

/// All currency math goes through here. Money is `Decimal`, never `Double`.
/// Persistent storage uses integer minor units (paise / cents) so nothing can drift.
enum Money {
    /// Minor-unit scale: 2 = paise / cents.
    static let scale = 2

    static func pow10(_ n: Int) -> Decimal { Decimal(sign: .plus, exponent: n, significand: 1) }

    static func rounded(_ value: Decimal, scale: Int = Money.scale, mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, scale, mode)
        return result
    }

    static func toMinor(_ value: Decimal, scale: Int = Money.scale) -> Int64 {
        NSDecimalNumber(decimal: rounded(value * pow10(scale), scale: 0)).int64Value
    }

    static func fromMinor(_ minor: Int64, scale: Int = Money.scale) -> Decimal {
        Decimal(minor) / pow10(scale)
    }

    /// Lenient parser for user input: strips currency symbols, grouping commas and spaces.
    static func parse(_ text: String) -> Decimal? {
        let cleaned = text.filter { "0123456789.-".contains($0) }
        guard !cleaned.isEmpty, cleaned != "-", cleaned != "." else { return nil }
        return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func string(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).description(withLocale: Locale(identifier: "en_US_POSIX"))
    }
}

/// Splitting money so the parts always add back up to the whole.
enum Allocation {
    /// Largest Remainder Method. Splits `total` (minor units, any sign) across non-negative `weights`
    /// so the parts sum exactly to `total`. Remainder units go to the largest fractional parts; ties go to the lower index.
    static func largestRemainder(_ total: Int64, weights: [Decimal]) -> [Int64] {
        guard !weights.isEmpty else { return [] }
        let sum = weights.reduce(Decimal(0), +)
        precondition(sum > 0, "weights must have a positive sum")
        let sign: Int64 = total < 0 ? -1 : 1
        let magnitude = Decimal(abs(total))
        var parts: [Int64] = []
        var remainders: [(index: Int, rem: Decimal)] = []
        for (i, w) in weights.enumerated() {
            let exact = magnitude * w / sum
            let floorValue = Money.rounded(exact, scale: 0, mode: .down)
            parts.append(NSDecimalNumber(decimal: floorValue).int64Value)
            if w > 0 { remainders.append((i, exact - floorValue)) }
        }
        var leftover = abs(total) - parts.reduce(0, +)
        let order = remainders.sorted { $0.rem != $1.rem ? $0.rem > $1.rem : $0.index < $1.index }
        var k = 0
        while leftover > 0, !order.isEmpty {
            parts[order[k % order.count].index] += 1
            leftover -= 1
            k += 1
        }
        return parts.map { $0 * sign }
    }

    /// Like `largestRemainder`, but no part's magnitude may exceed `caps[i]` (minor units; nil = uncapped).
    /// Anything a capped part can't take is re-split among the rest. Returns what nobody could absorb.
    static func capped(_ total: Int64, weights: [Decimal], caps: [Int64?]) -> (parts: [Int64], unallocated: Int64) {
        var parts = Array(repeating: Int64(0), count: weights.count)
        var open = Set(weights.indices.filter { weights[$0] > 0 && (caps[$0] ?? 1) > 0 })
        var remaining = total
        let sign: Int64 = total < 0 ? -1 : 1
        while remaining != 0, !open.isEmpty {
            let idx = open.sorted()
            let shares = largestRemainder(remaining, weights: idx.map { weights[$0] })
            let over = idx.enumerated().filter { j, i in
                if let cap = caps[i] { return abs(parts[i] + shares[j]) > cap } else { return false }
            }
            if over.isEmpty {
                for (j, i) in idx.enumerated() { parts[i] += shares[j] }
                remaining = 0
            } else {
                for (_, i) in over {
                    let fill = (caps[i]! - abs(parts[i])) * sign
                    parts[i] += fill
                    remaining -= fill
                    open.remove(i)
                }
            }
        }
        return (parts, remaining)
    }
}
