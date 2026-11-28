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

    /// Dźwięk przy użyciu narzędzia na mapie (bomby: gwizd spadania, wybuch gra osobno).
    var sound: Sfx {
        switch self {
        case .raise, .lower, .sand, .grass, .forest, .mountain: return .paint
        case .water: return .water
        case .lava: return .lava
        case .human, .elf, .dwarf, .orc, .sheep, .wolf: return .spawn
        case .fire: return .fire
        case .lightning: return .lightning
        case .meteor: return .meteor
        case .volcano, .earthquake: return .rumble
        case .plague: return .plague
        case .bless: return .bless
        case .smite: return .smite
        case .bomb, .napalm, .cluster, .nuke: return .whistle
        case .control, .rename: return .click
        }
    }
}
