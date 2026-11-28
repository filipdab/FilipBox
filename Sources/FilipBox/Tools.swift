import Foundation

enum ToolGroup: String, CaseIterable {
    case terrain = "Teren"
    case life = "Życie"
    case powers = "Moce boga"
    case bombs = "Bomby"
}

enum Tool: Int, CaseIterable {
    case raise, lower, water, sand, grass, forest, mountain, lava
    case human, elf, dwarf, orc, sheep, wolf
    case fire, lightning, meteor, volcano, earthquake, plague, bless, smite
    case bomb, napalm, cluster, nuke
    case control, rename

    var label: String {
        switch self {
        case .raise: return "Podnieś ląd"
        case .lower: return "Obniż ląd"
        case .water: return "Woda"
        case .sand: return "Piasek"
        case .grass: return "Trawa"
        case .forest: return "Las"
        case .mountain: return "Góry"
        case .lava: return "Lawa"
        case .human: return "Ludzie"
        case .elf: return "Elfy"
        case .dwarf: return "Krasnoludy"
        case .orc: return "Orkowie"
        case .sheep: return "Owce"
        case .wolf: return "Wilki"
        case .fire: return "Ogień"
        case .lightning: return "Piorun"
        case .meteor: return "Meteoryt"
        case .volcano: return "Wulkan"
        case .earthquake: return "Trzęsienie"
        case .plague: return "Zaraza"
        case .bless: return "Błogosławieństwo"
        case .smite: return "Gniew boży"
        case .bomb: return "Bomba"
        case .napalm: return "Napalm"
        case .cluster: return "Bomba kasetowa"
        case .nuke: return "Bomba atomowa"
        case .control: return "Steruj ludzikiem"
        case .rename: return "Zmień nazwę"
        }
    }

    var group: ToolGroup {
        switch self {
        case .raise, .lower, .water, .sand, .grass, .forest, .mountain, .lava: return .terrain
        case .human, .elf, .dwarf, .orc, .sheep, .wolf, .control, .rename: return .life
        case .bomb, .napalm, .cluster, .nuke: return .bombs
        default: return .powers
        }
    }

    /// Działa raz na kliknięcie (a nie ciągle podczas przeciągania).
    var oneShot: Bool {
        switch self {
        case .lightning, .meteor, .volcano, .earthquake, .plague, .bless: return true
        case .bomb, .napalm, .cluster, .nuke: return true
        case .control, .rename: return true
        default: return false
        }
    }

    var isBomb: Bool { group == .bombs }

    /// Promień działania na mapie (w kafelkach) dla danego rozmiaru pędzla.
    func radius(brush: Int) -> Int {
        switch self {
        case .meteor: return max(3, brush)
        case .earthquake: return max(8, brush)
        case .volcano: return 5
        case .lightning: return 1
        case .bomb: return max(2, brush)
        case .napalm: return brush + 4
        case .cluster: return brush + 6
        case .nuke: return brush + 13
        case .control, .rename: return 1
        default: return brush
        }
    }

    var race: Race? {
        switch self {
        case .human: return .human
        case .elf: return .elf
        case .dwarf: return .dwarf
        case .orc: return .orc
        case .sheep: return .sheep
        case .wolf: return .wolf
        default: return nil
        }
    }

    /// Kolor ikonki na przycisku.
    var swatch: UInt32 {
        switch self {
        case .raise: return 0x8A9A56
        case .lower: return 0x3C6EB4
        case .water: return 0x2E64B0
        case .sand: return 0xDCCA8C
        case .grass: return 0x5CA446
        case .forest: return 0x24682C
        case .mountain: return 0x84807C
        case .lava: return 0xF06E18
        case .human: return 0xF0C8A0
        case .elf: return 0xB8E890
        case .dwarf: return 0xC08050
        case .orc: return 0x6EAA50
        case .sheep: return 0xF4F4F4
        case .wolf: return 0x6E6E78
        case .fire: return 0xFFA020
        case .lightning: return 0xFFF060
        case .meteor: return 0xA05030
        case .volcano: return 0xC03018
        case .earthquake: return 0x8C6A40
        case .plague: return 0x90C030
        case .bless: return 0xFFE8A0
        case .smite: return 0xE02020
        case .bomb: return 0x404048
        case .napalm: return 0xFF6A00
        case .cluster: return 0x707850
        case .nuke: return 0xC8F040
        case .control: return 0xFFD020
        case .rename: return 0xB0B8FF
        }
    }
}
