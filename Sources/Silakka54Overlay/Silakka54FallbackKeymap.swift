import Foundation

final class Silakka54FallbackKeymap {
    private let layerNames: [Int: String] = [
        0: "BASE",
        1: "FN",
    ]

    private let fallbackLabels: [Int: [String]] = [
        0: [
            "Esc", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-",
            "Tab", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "Bksp",
            "Ctrl", "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'",
            "Shift", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/", "Shift",
            "Cmd", "MO1", "Space", "Enter", "Ctrl", "Opt",
        ],
        1: [
            "`", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11",
            "", "", "", "", "", "", "PgUp", "PgDn", "Home", "End", "Del", "F12",
            "", "", "", "", "", "", "←", "↓", "↑", "→", "[", "]",
            "", "", "", "", "", "", "", "", "", "", "", "",
            "", "", "", "", "", "",
        ],
    ]

    func layerName(for layerIndex: Int) -> String {
        layerNames[layerIndex] ?? "L\(layerIndex)"
    }

    func labelsForLayerIndex(_ layerIndex: Int) -> [String] {
        fallbackLabels[layerIndex] ?? Array(repeating: "", count: 54)
    }
}
