import Foundation

/// A sum or a unit conversion typed in the command bar, worked out here: nothing is sent anywhere.
/// Strict on purpose. Text that only looks like a sum (a date, 24/7, a phone number) is a search.
public struct QuickAnswer: Equatable, Sendable {
    /// The answer as shown: "1,500", "6.2137 mi".
    public let text: String
    /// The number alone, for the clipboard: "1500".
    public let copied: String

    /// Longer text is not a sum, and a deep one would only cost a keystroke its time.
    private static let longest = 120

    public static func of(_ typed: String, locale: Locale = .current) -> QuickAnswer? {
        let s = typed.trimmingCharacters(in: .whitespaces).lowercased()
        guard s.count >= 3, s.count <= longest, s.contains(where: \.isNumber) else { return nil }
        if let c = conversion(s) { return QuickAnswer(c.value, unit: c.unit, digits: 4, locale: locale) }
        guard let v = sum(s) else { return nil }
        return QuickAnswer(v, unit: nil, digits: 8, locale: locale)
    }

    private init?(_ value: Double, unit: String?, digits: Int, locale: Locale) {
        guard value.isFinite, abs(value) < 1e15 else { return nil }
        // Rounded first: 0.1 + 0.2 is 0.3, and nothing shows as -0.
        let scale = pow(10, Double(digits)), rounded = (value * scale).rounded() / scale + 0
        guard rounded != 0 || value == 0 else { return nil }
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...digits))
        text = rounded.formatted(number.locale(locale)) + (unit.map { " " + $0 } ?? "")
        copied = rounded.formatted(number.grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    // MARK: Sums

    private static func sum(_ s: String) -> Double? {
        var t = s.hasSuffix("=") ? String(s.dropLast()).trimmingCharacters(in: .whitespaces) : s
        // Digits joined by the same bare - or / are a date, a number to call or a saying.
        if t.wholeMatch(of: #/\d+([\-\/]\d+)+/#) != nil { return nil }
        t = t.replacing(#/%\s*of\s+/#, with: "% * ")
        var p = Parser(t)
        guard let v = p.expression(), p.atEnd, p.operators > 0 else { return nil }
        return v.value
    }

    private struct Parser {
        private let c: [Character]
        private var i = 0
        private var depth = 0
        private(set) var operators = 0
        private static let deepest = 32

        init(_ s: String) { c = Array(s.filter { !$0.isWhitespace || $0 == " " }) }

        var atEnd: Bool { mutating get { skip(); return i == c.count } }

        private mutating func skip() { while i < c.count, c[i] == " " { i += 1 } }

        private mutating func take(_ any: String) -> Character? {
            skip()
            guard i < c.count, any.contains(c[i]) else { return nil }
            i += 1
            return c[i - 1]
        }

        /// `percent`: written with a %, so "200 + 10%" adds a tenth of 200.
        typealias Term = (value: Double, percent: Bool)

        mutating func expression() -> Term? {
            depth += 1
            defer { depth -= 1 }
            guard depth < Self.deepest, var a = product() else { return nil }
            while let op = take("+-−") {
                operators += 1
                guard let b = product() else { return nil }
                let by = b.percent && !a.percent ? a.value * b.value : b.value
                a = (op == "+" ? a.value + by : a.value - by, a.percent && b.percent)
            }
            return a
        }

        private mutating func product() -> Term? {
            guard var a = signed() else { return nil }
            while let op = take("*×x/÷") {
                operators += 1
                guard let b = signed() else { return nil }
                if "/÷".contains(op), b.value == 0 { return nil }
                a = ("*×x".contains(op) ? a.value * b.value : a.value / b.value, false)
            }
            return a
        }

        /// A sign binds looser than a power: -2^2 is -4.
        private mutating func signed() -> Term? {
            if take("-−") != nil {
                guard let v = power() else { return nil }
                return (-v.value, v.percent)
            }
            return power()
        }

        private mutating func power() -> Term? {
            guard let base = primary() else { return nil }
            guard take("^") != nil else { return base }
            operators += 1
            depth += 1
            defer { depth -= 1 }
            guard depth < Self.deepest, let e = signed() else { return nil }
            return (pow(base.value, e.value), false)
        }

        private mutating func primary() -> Term? {
            var v: Double
            if take("(") != nil {
                guard let inner = expression(), take(")") != nil else { return nil }
                v = inner.value
            } else {
                guard let n = number() else { return nil }
                v = n
            }
            let percent = take("%") != nil
            if percent { v /= 100 }
            return (v, percent)
        }

        private mutating func number() -> Double? {
            skip()
            let from = i
            while i < c.count, c[i].isASCII, c[i].isNumber || c[i] == "." || c[i] == "," { i += 1 }
            return QuickAnswer.number(String(c[from..<i]))
        }
    }

    /// "1,200" is twelve hundred and "1,5" is one and a half.
    private static func number(_ s: String) -> Double? {
        guard s.contains(where: \.isNumber) else { return nil }
        if s.wholeMatch(of: #/\d{1,3}(,\d{3})+(\.\d+)?/#) != nil { return Double(s.replacing(",", with: "")) }
        return s.filter { $0 == "," }.count > 1 ? nil : Double(s.replacing(",", with: "."))
    }

    // MARK: Units

    private static func conversion(_ s: String) -> (value: Double, unit: String)? {
        guard let m = s.wholeMatch(of: #/(-?[\d.,]+)\s*([a-z°\/]+)\s+(?:in|to|as)\s+([a-z°\/]+)/#), let n = number(String(m.1.drop { $0 == "-" })),
              let from = units[String(m.2)], let to = units[String(m.3)], type(of: from.unit) == type(of: to.unit) else { return nil }
        let value = m.1.hasPrefix("-") ? -n : n
        guard let a = from.unit as? Dimension, let b = to.unit as? Dimension else { return nil }
        return (b.converter.value(fromBaseUnitValue: a.converter.baseUnitValue(fromValue: value)), to.shown)
    }

    private struct NamedUnit: @unchecked Sendable {  // Foundation's units are immutable
        let unit: Unit
        let shown: String
    }

    private static let units: [String: NamedUnit] = {
        let table: [(String, Unit, String)] = [
            ("mm|millimeter|millimeters|millimetre|millimetres", UnitLength.millimeters, "mm"),
            ("cm|centimeter|centimeters|centimetre|centimetres", UnitLength.centimeters, "cm"),
            ("m|meter|meters|metre|metres", UnitLength.meters, "m"), ("km|kilometer|kilometers|kilometre|kilometres", UnitLength.kilometers, "km"),
            ("inch|inches", UnitLength.inches, "in"), ("ft|foot|feet", UnitLength.feet, "ft"), ("yd|yard|yards", UnitLength.yards, "yd"),
            ("mi|mile|miles", UnitLength.miles, "mi"),
            ("mg|milligram|milligrams", UnitMass.milligrams, "mg"), ("g|gram|grams", UnitMass.grams, "g"), ("kg|kilo|kilos|kilogram|kilograms", UnitMass.kilograms, "kg"),
            ("oz|ounce|ounces", UnitMass.ounces, "oz"), ("lb|lbs|pound|pounds", UnitMass.pounds, "lb"), ("stone", UnitMass.stones, "st"),
            ("c|°c|celsius", UnitTemperature.celsius, "°C"), ("f|°f|fahrenheit", UnitTemperature.fahrenheit, "°F"), ("k|kelvin", UnitTemperature.kelvin, "K"),
            ("ml|milliliter|milliliters", UnitVolume.milliliters, "ml"), ("cl", UnitVolume.centiliters, "cl"), ("dl", UnitVolume.deciliters, "dl"),
            ("l|liter|liters|litre|litres", UnitVolume.liters, "l"), ("cup|cups", UnitVolume.cups, "cups"), ("gal|gallon|gallons", UnitVolume.gallons, "gal"),
            ("floz", UnitVolume.fluidOunces, "fl oz"), ("tbsp", UnitVolume.tablespoons, "tbsp"), ("tsp", UnitVolume.teaspoons, "tsp"),
            ("km/h|kmh|kph", UnitSpeed.kilometersPerHour, "km/h"), ("mph", UnitSpeed.milesPerHour, "mph"), ("m/s", UnitSpeed.metersPerSecond, "m/s"),
            ("s|sec|second|seconds", UnitDuration.seconds, "s"), ("min|mins|minute|minutes", UnitDuration.minutes, "min"), ("h|hr|hrs|hour|hours", UnitDuration.hours, "h"),
            ("kb", UnitInformationStorage.kilobytes, "KB"), ("mb", UnitInformationStorage.megabytes, "MB"), ("gb", UnitInformationStorage.gigabytes, "GB"),
            ("tb", UnitInformationStorage.terabytes, "TB"), ("mib", UnitInformationStorage.mebibytes, "MiB"), ("gib", UnitInformationStorage.gibibytes, "GiB"),
        ]
        var out: [String: NamedUnit] = [:]
        for (names, unit, shown) in table { for n in names.split(separator: "|") { out[String(n)] = NamedUnit(unit: unit, shown: shown) } }
        return out
    }()
}
