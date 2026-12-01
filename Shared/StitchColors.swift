import SwiftUI

/// La paleta de la app, compartida por el iPhone y el Apple Watch para que las
/// dos se vean como el mismo producto.
struct StitchColors {
    static let background = Color(red: 0.98, green: 0.94, blue: 0.87)
    static let card = Color(red: 1.00, green: 0.98, blue: 0.94)
    static let text = Color(red: 0.29, green: 0.22, blue: 0.20)
    static let secondaryText = Color(red: 0.55, green: 0.45, blue: 0.42)
    static let dustyRose = Color(red: 0.78, green: 0.45, blue: 0.50)
    static let lavender = Color(red: 0.86, green: 0.80, blue: 0.91)
    static let sage = Color(red: 0.52, green: 0.64, blue: 0.50)
    static let terracotta = Color(red: 0.74, green: 0.38, blue: 0.30)
    static let softTerracotta = Color(red: 0.92, green: 0.73, blue: 0.66)
    static let shadow = Color(red: 0.42, green: 0.29, blue: 0.24).opacity(0.12)
}

extension StitchColors {
    /// Color del botón de sumar de cada contador extra. Rota por la paleta
    /// para que dos contadores seguidos no se confundan.
    static func extraCounterAccent(at index: Int) -> Color {
        let palette = [terracotta, dustyRose, sage]
        return palette[index % palette.count]
    }

    /// El color de un contador: el de su botón de sumar y el de su barrita.
    static func accent(for counter: CounterID, in project: StitchProject) -> Color {
        switch counter {
        case .rows:
            return dustyRose
        case .stitches:
            return sage
        case .extra(let id):
            let index = project.extraCounters.firstIndex { $0.id == id } ?? 0
            return extraCounterAccent(at: index)
        }
    }
}
