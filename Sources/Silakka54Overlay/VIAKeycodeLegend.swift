import Foundation

enum VIAKeycodeLegend {
    static func tapLegend(for keycode: UInt16) -> String {
        switch keycode {
        case 0x0000, 0x0001:
            return ""
        case 0x2000...0x3FFF: // QK_MOD_TAP
            return tapLegend(for: keycode & 0x00FF)
        case 0x4000...0x4FFF: // QK_LAYER_TAP
            return tapLegend(for: keycode & 0x00FF)
        case 0x0100...0x1FFF: // QK_MODS
            let mods = UInt8((keycode >> 8) & 0x1F)
            let basic = UInt8(keycode & 0xFF)
            if let action = chordLegend(mods: mods, basic: basic) {
                return action
            }
            return tapLegend(for: UInt16(basic))
        case 0x5200...0x521F: // QK_TO
            return layerName(Int(keycode & 0x1F))
        case 0x5220...0x523F: // QK_MOMENTARY
            return layerName(Int(keycode & 0x1F))
        case 0x5240...0x525F: // QK_DEF_LAYER
            return layerName(Int(keycode & 0x1F))
        case 0x5260...0x527F: // QK_TOGGLE_LAYER
            return layerName(Int(keycode & 0x1F))
        case 0x5280...0x529F: // QK_ONE_SHOT_LAYER
            return layerName(Int(keycode & 0x1F))
        case 0x52C0...0x52DF: // QK_LAYER_TAP_TOGGLE
            return layerName(Int(keycode & 0x1F))
        case 0x52E0...0x52FF: // QK_PERSISTENT_DEF_LAYER
            return layerName(Int(keycode & 0x1F))
        case 0x52A0...0x52BF: // QK_ONE_SHOT_MOD
            let mods = UInt8(keycode & 0x1F)
            return modLegend(mods) ?? "OSM"
        case 0x5700...0x57FF: // QK_TAP_DANCE
            return "TD"
        case 0x7780:
            return "Auto"
        case 0x7C73:
            return "CapsWord"
        default:
            break
        }

        if let basic = basicLegend(keycode) {
            return basic
        }

        return String(format: "0x%04X", keycode)
    }

    private static func layerName(_ index: Int) -> String {
        switch index {
        case 0: return "BASE"
        case 1: return "EXTRA"
        case 2: return "TAP"
        case 3: return "BUTTON"
        case 4: return "NAV"
        case 5: return "MOUSE"
        case 6: return "MEDIA"
        case 7: return "NUM"
        case 8: return "SYM"
        case 9: return "FUN"
        default: return "L\(index)"
        }
    }

    private static func chordLegend(mods: UInt8, basic: UInt8) -> String? {
        let hasCtrlOrGui = (mods & 0x01) != 0 || (mods & 0x08) != 0
        guard hasCtrlOrGui else { return nil }

        switch basic {
        case 0x1D: return "Undo" // Z
        case 0x1C: return "Redo" // Y
        case 0x1B: return "Cut"  // X
        case 0x06: return "Copy" // C
        case 0x19: return "Paste" // V
        default: return nil
        }
    }

    private static func modLegend(_ mods: UInt8) -> String? {
        switch mods {
        case 0x01, 0x11: return "Ctrl"
        case 0x02, 0x12: return "Shift"
        case 0x04, 0x14: return "Opt"
        case 0x08, 0x18: return "Cmd"
        default: return nil
        }
    }

    private static func basicLegend(_ keycode: UInt16) -> String? {
        if (0x0004...0x001D).contains(keycode) {
            let scalar = UnicodeScalar(Int(keycode - 0x0004) + Int(UnicodeScalar("A").value))
            return scalar.map { String($0) }
        }

        switch keycode {
        case 0x001E...0x0027:
            let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
            return digits[Int(keycode - 0x001E)]
        case 0x0028: return "Enter"
        case 0x0029: return "Esc"
        case 0x002A: return "Bksp"
        case 0x002B: return "Tab"
        case 0x002C: return "Space"
        case 0x002D: return "-"
        case 0x002E: return "="
        case 0x002F: return "["
        case 0x0030: return "]"
        case 0x0031: return "\\"
        case 0x0033: return ";"
        case 0x0034: return "'"
        case 0x0035: return "`"
        case 0x0036: return ","
        case 0x0037: return "."
        case 0x0038: return "/"
        case 0x0039: return "Caps"
        case 0x003A...0x0045:
            return "F\(Int(keycode - 0x003A) + 1)"
        case 0x0046: return "PrtSc"
        case 0x0047: return "ScrLk"
        case 0x0048: return "Pause"
        case 0x0049: return "Ins"
        case 0x004A: return "Home"
        case 0x004B: return "PgUp"
        case 0x004C: return "Del"
        case 0x004D: return "End"
        case 0x004E: return "PgDn"
        case 0x004F: return "→"
        case 0x0050: return "←"
        case 0x0051: return "↓"
        case 0x0052: return "↑"
        case 0x0065: return "App"
        case 0x0068...0x0073:
            return "F\(Int(keycode - 0x0068) + 13)"
        case 0x00A8: return "Mute"
        case 0x00A9: return "Vol+"
        case 0x00AA: return "Vol-"
        case 0x00AB: return "Next"
        case 0x00AC: return "Prev"
        case 0x00AD: return "Stop"
        case 0x00AE: return "Play"
        case 0x00CD: return "MS↑"
        case 0x00CE: return "MS↓"
        case 0x00CF: return "MS←"
        case 0x00D0: return "MS→"
        case 0x00D1: return "Btn1"
        case 0x00D2: return "Btn2"
        case 0x00D3: return "Btn3"
        case 0x00D9: return "WH↑"
        case 0x00DA: return "WH↓"
        case 0x00DB: return "WH←"
        case 0x00DC: return "WH→"
        case 0x00E0: return "Ctrl"
        case 0x00E1: return "Shift"
        case 0x00E2, 0x00E6: return "Opt"
        case 0x00E3, 0x00E7: return "Cmd"
        default: return nil
        }
    }
}
