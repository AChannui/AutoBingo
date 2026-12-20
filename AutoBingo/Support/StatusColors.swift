import SwiftUI
import UIKit

// Status colours that stay readable in both light and dark mode.
//
// The stock .green and .orange are bright, so in light mode small green or orange
// text on a white background, and white text on a green fill, are hard to read
// (about 2:1 contrast). These use a deeper shade in light mode and the bright
// system shade in dark mode, where it already reads well on black.
extension ShapeStyle where Self == Color {
    /// Good news: a winning board, a card that is ready, a number that will be added.
    static var success: Color {
        adaptive(light: UIColor(red: 0.14, green: 0.54, blue: 0.24, alpha: 1),  // #248A3D
                 dark: .systemGreen)
    }

    /// Fill behind white text, such as the BINGO banner and winning squares.
    /// Deep enough in both modes for white text to stay readable.
    static var successFill: Color {
        adaptive(light: UIColor(red: 0.14, green: 0.54, blue: 0.24, alpha: 1),  // #248A3D
                 dark: UIColor(red: 0.12, green: 0.50, blue: 0.22, alpha: 1))   // #1F8038
    }

    /// Needs a look: an uncertain scan, a near-win, a number to check.
    static var warning: Color {
        adaptive(light: UIColor(red: 0.79, green: 0.33, blue: 0.0, alpha: 1),   // #C95400
                 dark: .systemOrange)
    }

    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}
