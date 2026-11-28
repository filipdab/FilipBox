import Foundation

/// Broń sterowanego ludzika (może ją też dostać każda istota).
enum Weapon: Int, CaseIterable, Codable {
    case fists, sword, axe, hammer, bow, torch

    var name: String { ["Pięści", "Miecz", "Topór", "Młot", "Łuk", "Pochodnia"][rawValue] }
    var icon: String { ["👊", "🗡️", "🪓", "🔨", "🏹", "🔥"][rawValue] }
    /// Dodatkowe obrażenia przy ataku.
    var bonus: Double { [0, 14, 9, 8, 7, 4][rawValue] }
    /// Zasięg ataku w kafelkach.
    var range: Double { self == .bow ? 7 : 1.8 }
    /// Siła uderzenia przy burzeniu budynków.
    var buildingPower: Int { [1, 1, 2, 4, 0, 0][rawValue] }
    /// Siła uderzenia przy ścinaniu drzew.
    var treePower: Int { [1, 1, 3, 1, 0, 0][rawValue] }
}

enum ArmorKind: Int, CaseIterable, Codable {
    case none, leather, chain, plate

    var name: String { ["Brak", "Skórzana", "Kolczuga", "Płytowa"][rawValue] }
    /// Jaka część obrażeń jest pochłaniana.
    var reduction: Double { [0, 0.15, 0.3, 0.45][rawValue] }
    var speedMul: Double { [1, 1, 0.95, 0.82][rawValue] }
    /// Kolor zbroi na pikselowej postaci (nil = ubranie w kolorze królestwa).
    var tint: UInt32? { [nil, 0x8C5A30, 0x9AA0AA, 0xD0D6E0][rawValue] }
}

extension Creature {
    var attackPower: Double { race.attack * (0.4 + 0.12 * Double(strength)) + (race.isAnimal ? 0 : weapon.bonus) }
    var maxHp: Double { race.maxHp * (0.5 + 0.1 * Double(toughness)) }
    var speed: Double { race.speed * (0.6 + 0.08 * Double(agility)) * armor.speedMul }
    var defense: Double { min(0.8, armor.reduction + (shield ? 0.15 : 0)) }
}

let heroNames: [Race: [String]] = [
    .human: ["Bolek", "Mirek", "Jaśko", "Zośka", "Hanka", "Wojtek", "Bronek", "Ola"],
    .elf: ["Elerion", "Lithiel", "Aranel", "Sylvar", "Nimra", "Faelor"],
    .dwarf: ["Borin", "Grumli", "Dagna", "Thrak", "Brokk", "Hilda"],
    .orc: ["Grok", "Uzgar", "Mukra", "Zogg", "Krasha", "Burz"],
    .sheep: ["Beka", "Wełenka", "Kłębek", "Mela"],
    .wolf: ["Szary", "Kieł", "Wycie", "Cień"],
]

extension World {
    /// Cios jednej istoty w drugą: pancerz zmniejsza obrażenia, a zaatakowany człowiek się broni.
    func hit(_ target: Creature, by attacker: Creature?, _ amount: Double) {
        target.hp -= amount * (1 - target.defense)
        if target.immortal { target.hp = max(target.hp, 1) }
        if let a = attacker, target !== controlled, !target.race.isAnimal, target.foe == nil { target.foe = a }
    }

    func giveName(_ c: Creature) {
        if c.name.isEmpty, let list = heroNames[c.race] { c.name = list[rng.i(list.count)] }
    }

    /// Atak sterowanego ludzika (klawisz F): najbliższa istota w zasięgu broni.
    func heroAttack(_ c: Creature) {
        guard c.cd == 0 else { return }
        guard let p = nearest(c.x, c.y, c.weapon.range, { $0 !== c }) else { return }
        let dmg = max(c.attackPower, 6) * rng.range(0.9, 1.3)
        if c.weapon == .bow {
            arrows.append((c.x, c.y - 0.4, p.x, p.y - 0.4, 0))
            sfx(.arrow)
        } else {
            sfx(.hit)
        }
        hit(p, by: c, dmg)
        if c.weapon == .torch { ignite(idx(Int(p.x), Int(p.y))) }
        c.cd = c.weapon == .bow ? 10 : 6
        if p.hp <= 0 {
            p.alive = false
            if p.race == .sheep && c.civ >= 0 { civs[c.civ].food += 10 }
            log("🗡 \(c.name) pokonuje: \(describe(p))")
        }
    }

    /// Burzenie budynku albo ścinanie drzewa obok ludzika (klawisz G); pochodnia podpala.
    func heroWork(_ c: Creature) {
        guard c.cd == 0 else { return }
        let cx = Int(c.x), cy = Int(c.y)
        var bestB = -1, bestT = -1, db = Double.infinity, dt = Double.infinity
        for y in (cy - 2)...(cy + 2) {
            for x in (cx - 2)...(cx + 2) where inb(x, y) {
                let i = idx(x, y)
                let dx = Double(x) + 0.5 - c.x, dy = Double(y) + 0.5 - c.y
                let d = dx * dx + dy * dy
                if d > 2.6 * 2.6 { continue }
                if building[i] != .none && d < db { db = d; bestB = i }
                if terrain[i] == .forest && building[i] == .none && d < dt { dt = d; bestT = i }
            }
        }
        let target = bestB >= 0 ? bestB : bestT
        guard target >= 0 else { return }
        c.cd = 7
        if c.weapon == .torch {
            ignite(target)
            sfx(.fire)
            return
        }
        let extra = c.strength >= 12 ? 1 : 0
        if target == bestB {
            let power = c.weapon.buildingPower
            guard power > 0 else { return }
            let isHall = building[target] == .hall
            let need = isHall ? 8 : 4
            let dmg = (tileDamage[target] ?? 0) + power + extra
            if dmg >= need {
                tileDamage[target] = nil
                let o = Int(owner[target])
                destroyBuilding(target)
                c.stone += isHall ? 6 : 3
                if c.civ >= 0 && c.civ < civs.count { civs[c.civ].food += isHall ? 15 : 6 }
                sfx(.crash)
                let whose = o >= 0 && o < civs.count ? " królestwa \(civs[o].name)" : ""
                log("🔨 \(c.name) burzy \(isHall ? "ratusz" : "dom")\(whose)")
            } else {
                tileDamage[target] = dmg
                sfx(.chop)
            }
        } else {
            let power = c.weapon.treePower
            guard power > 0 else { return }
            let dmg = (tileDamage[target] ?? 0) + power + extra
            if dmg >= 3 {
                tileDamage[target] = nil
                terrain[target] = .grass
                c.wood += 3
            } else {
                tileDamage[target] = dmg
            }
            sfx(.chop)
        }
    }

    func heroDrink(_ c: Creature) -> Bool {
        guard c.potions > 0 else { return false }
        c.potions -= 1
        c.hp = c.maxHp
        c.sick = 0
        sfx(.drink)
        return true
    }
}
