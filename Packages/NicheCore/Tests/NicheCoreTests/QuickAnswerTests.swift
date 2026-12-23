import Foundation
import Testing
@testable import NicheCore

/// What the command bar works out itself as you type.
@Suite struct QuickAnswerTests {
    private func answer(_ s: String) -> String? { QuickAnswer.of(s, locale: Locale(identifier: "en_US"))?.text }

    @Test func arithmetic() {
        #expect(answer("12*7") == "84")
        #expect(answer("2 + 3 * 4") == "14")
        #expect(answer("(2 + 3) × 4") == "20")
        #expect(answer("2^3^2") == "512")
        #expect(answer("-3 + 5") == "2")
        #expect(answer("10 ÷ 4") == "2.5")
        #expect(answer("0.1 + 0.2") == "0.3")
        #expect(answer("1200*1.25") == "1,500")
        #expect(answer("1,200 * 2 =") == "2,400")
        #expect(answer("1,5 * 2") == "3")
        #expect(answer("7 x 6") == "42")
        #expect(answer("-2^2") == "-4")
    }

    @Test func percent() {
        #expect(answer("15% of 80") == "12")
        #expect(answer("200 + 10%") == "220")
        #expect(answer("200 - 25%") == "150")
        #expect(answer("50% * 4") == "2")
    }

    @Test func units() {
        #expect(answer("10 km in miles") == "6.2137 mi")
        #expect(answer("72f to c") == "22.2222 °C")
        #expect(answer("5 lb to kg") == "2.268 kg")
        #expect(answer("3 gb in mb") == "3,000 MB")
        #expect(answer("90 min to hours") == "1.5 h")
        #expect(answer("5 km to kg") == nil)
    }

    /// Searches, dates, versions and addresses are not sums.
    @Test func leavesOrdinaryTextAlone() {
        for s in ["", "7", "-7", "2026", "github", "c++", "3 gb", "2026-12-23", "12/23/2026", "555-123-4567", "24/7", "9/11", "1.2.3", "10.0.0.1/24",
                  "a*b", "2 +", "(2+3", "1/0", "to", "10 km in", "iphone 17 - price", "=", "%", "50%", "0^-1", "x", "e5+3"] {
            #expect(answer(s) == nil, "\(s)")
        }
    }

    /// The clipboard gets a plain number, without separators another app would trip over.
    @Test func copiesAPlainNumber() {
        #expect(QuickAnswer.of("1000*1000", locale: Locale(identifier: "en_US"))?.copied == "1000000")
        #expect(QuickAnswer.of("3 gb in mb", locale: Locale(identifier: "en_US"))?.copied == "3000")
    }

    @Test func deepNestingEnds() {
        #expect(answer(String(repeating: "(", count: 5000) + "1+1") == nil)
        #expect(answer(String(repeating: "-", count: 5000) + "1") == nil)
    }
}
