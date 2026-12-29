import BingoKit
import SwiftUI

/// Whether scans also read the number printed in a card's FREE square. On unless it's switched off
/// on the Cards screen. Numbers already saved stay either way.
enum CardNumberSetting {
    static let key = "readsCardNumbers"

    static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
}

/// A card's printed number, for typing in or correcting.
struct CardNumberField: View {
    @Binding var board: BingoBoard

    var body: some View {
        LabeledContent("Card number") {
            TextField("None", text: Binding(
                get: { board.cardNumber ?? "" },
                set: { board.setCardNumber($0) }
            ))
            .keyboardType(.numbersAndPunctuation)   // has a return key, unlike the number pad
            .submitLabel(.done)
            .autocorrectionDisabled()
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 160)
            .accessibilityLabel("Card number")
        }
    }
}
