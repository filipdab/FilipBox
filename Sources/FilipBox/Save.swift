import Foundation

/// Zapis całego świata do pliku .filipbox (JSON skompresowany LZFSE).
struct SaveFile: Codable {
    static let currentVersion = 1

    struct C: Codable {
        var id: Int, race: Int
        var x, y, tx, ty, hp, age, lifespan, hunger: Double
        var civ, village, sick, cd, stuck: Int
        var raiding: Bool
        var settlerX: Int?, settlerY: Int?
        var foe: Int?
        var name: String
        var strength, agility, toughness: Int
        var immortal: Bool
        var weapon, armor: Int
        var shield: Bool
        var potions, wood, stone: Int
        var sand: Int?
    }
    struct K: Codable {
        var id: Int, race: Int, name: String, color: UInt32
        var food: Double, houses, pop, villageCount: Int
        var alive, starving: Bool
        var enemies: [Int]
        var settlerUntil, foundedYear: Int
    }
    struct V: Codable { var id, civ, x, y: Int; var alive: Bool }

    var version: Int
    var app: String
    var savedAt: Date
    var width, height: Int
    var terrain, fire, building: Data
    var heat, owner: Data
    var creatures: [C]
    var civs: [K]
    var villages: [V]
    var events: [String]
    var rng: UInt64
    var tick, nextId: Int
    var controlled: Int?
}

enum SaveError: LocalizedError {
    case notASave, newerVersion(Int), broken(String)
    var errorDescription: String? {
        switch self {
        case .notASave: return "To nie jest plik zapisu FilipBox."
        case .newerVersion(let v): return "Ten zapis pochodzi z nowszej wersji gry (format \(v)). Zaktualizuj FilipBox."
        case .broken(let s): return "Plik zapisu jest uszkodzony (\(s))."
        }
    }
}

private func data<T>(_ a: [T]) -> Data { a.withUnsafeBufferPointer { Data(buffer: $0) } }
private func array<T>(_ d: Data, _ n: Int, _ zero: T) -> [T]? {
    guard d.count == n * MemoryLayout<T>.stride else { return nil }
    var out = [T](repeating: zero, count: n)
    _ = out.withUnsafeMutableBytes { d.copyBytes(to: $0) }
    return out
}

extension World {
    func snapshot() -> SaveFile {
        let cs = creatures.filter { $0.alive }.map { c in
            SaveFile.C(id: c.id, race: c.race.rawValue, x: c.x, y: c.y, tx: c.tx, ty: c.ty, hp: c.hp, age: c.age,
                       lifespan: c.lifespan, hunger: c.hunger, civ: c.civ, village: c.village, sick: c.sick, cd: c.cd,
                       stuck: c.stuck, raiding: c.raiding, settlerX: c.settler?.0, settlerY: c.settler?.1,
                       foe: c.foe.flatMap { $0.alive ? $0.id : nil }, name: c.name,
                       strength: c.strength, agility: c.agility, toughness: c.toughness, immortal: c.immortal,
                       weapon: c.weapon.rawValue, armor: c.armor.rawValue, shield: c.shield,
                       potions: c.potions, wood: c.wood, stone: c.stone, sand: c.sand)
        }
        let ks = civs.map { k in
            SaveFile.K(id: k.id, race: k.race.rawValue, name: k.name, color: k.color, food: k.food, houses: k.houses,
                       pop: k.pop, villageCount: k.villageCount, alive: k.alive, starving: k.starving,
                       enemies: k.enemies.sorted(), settlerUntil: k.settlerUntil, foundedYear: k.foundedYear)
        }
        return SaveFile(version: SaveFile.currentVersion, app: About.gameName + " " + About.version, savedAt: Date(),
                        width: W, height: H,
                        terrain: Data(terrain.map { $0.rawValue }), fire: data(fire), building: Data(building.map { $0.rawValue }),
                        heat: data(heat), owner: data(owner),
                        creatures: cs, civs: ks, villages: villages.map { SaveFile.V(id: $0.id, civ: $0.civ, x: $0.x, y: $0.y, alive: $0.alive) },
                        events: events, rng: rng.state, tick: tick, nextId: nextId,
                        controlled: controlled.flatMap { $0.alive ? $0.id : nil })
    }

    func save(to url: URL) throws {
        let json = try JSONEncoder().encode(snapshot())
        let packed = try (json as NSData).compressed(using: .lzfse) as Data
        var out = Data("FILIPBOX1\n".utf8)
        out.append(packed)
        try out.write(to: url, options: .atomic)
    }

    static func load(from url: URL) throws -> World {
        let raw = try Data(contentsOf: url)
        let magic = Data("FILIPBOX1\n".utf8)
        guard raw.count > magic.count, raw.prefix(magic.count) == magic else { throw SaveError.notASave }
        let json: Data
        do { json = try (raw.dropFirst(magic.count) as NSData).decompressed(using: .lzfse) as Data }
        catch { throw SaveError.broken("nie da się rozpakować") }
        let s: SaveFile
        do { s = try JSONDecoder().decode(SaveFile.self, from: json) }
        catch { throw SaveError.broken("zły format danych") }
        if s.version > SaveFile.currentVersion { throw SaveError.newerVersion(s.version) }
        return try World(save: s)
    }

    convenience init(save s: SaveFile) throws {
        let n = s.width * s.height
        guard s.width > 0, s.height > 0, s.terrain.count == n, s.building.count == n,
              let fire: [UInt8] = array(s.fire, n, 0), let heat: [Int16] = array(s.heat, n, 0),
              let owner: [Int16] = array(s.owner, n, 0)
        else { throw SaveError.broken("zły rozmiar mapy") }
        self.init(width: s.width, height: s.height, seed: 1)
        terrain = s.terrain.map { Terrain(rawValue: $0) ?? .grass }
        building = s.building.map { Building(rawValue: $0) ?? .none }
        self.fire = fire; self.heat = heat; self.owner = owner

        civs = s.civs.enumerated().map { k, c in
            let civ = Civ(id: k, race: Race(rawValue: c.race) ?? .human, name: c.name, color: c.color, year: c.foundedYear)
            civ.food = c.food; civ.houses = c.houses; civ.pop = c.pop; civ.villageCount = c.villageCount
            civ.alive = c.alive; civ.starving = c.starving; civ.enemies = Set(c.enemies.filter { $0 >= 0 && $0 < s.civs.count })
            civ.settlerUntil = c.settlerUntil
            return civ
        }
        villages = s.villages.enumerated().map { k, v in
            let vil = Village(id: k, civ: max(0, min(civs.count - 1, v.civ)), x: v.x, y: v.y)
            vil.alive = v.alive && !civs.isEmpty && v.x >= 0 && v.y >= 0 && v.x < W && v.y < H
            return vil
        }
        var byId: [Int: Creature] = [:]
        creatures = s.creatures.compactMap { c in
            guard let race = Race(rawValue: c.race), c.x >= 0, c.y >= 0, c.x < Double(W), c.y < Double(H) else { return nil }
            let o = Creature(id: c.id, race: race, x: c.x, y: c.y, age: c.age, lifespan: c.lifespan)
            o.tx = c.tx; o.ty = c.ty; o.hp = c.hp; o.hunger = c.hunger
            o.civ = c.civ < civs.count ? c.civ : -1
            o.village = c.village < villages.count ? c.village : -1
            o.sick = c.sick; o.cd = c.cd; o.stuck = c.stuck; o.raiding = c.raiding
            if let sx = c.settlerX, let sy = c.settlerY { o.settler = (sx, sy) }
            o.name = c.name
            o.strength = max(1, min(20, c.strength)); o.agility = max(1, min(20, c.agility)); o.toughness = max(1, min(20, c.toughness))
            o.immortal = c.immortal
            o.weapon = Weapon(rawValue: c.weapon) ?? .fists
            o.armor = ArmorKind(rawValue: c.armor) ?? .none
            o.shield = c.shield; o.potions = max(0, c.potions); o.wood = max(0, c.wood); o.stone = max(0, c.stone); o.sand = max(0, c.sand ?? 0)
            byId[c.id] = o
            return o
        }
        for (o, c) in zip(creatures, s.creatures.filter { Race(rawValue: $0.race) != nil && $0.x >= 0 && $0.y >= 0 && $0.x < Double(W) && $0.y < Double(H) }) {
            if let f = c.foe { o.foe = byId[f] }
        }
        events = s.events
        rng = RNG(state: s.rng)
        tick = s.tick
        nextId = max(s.nextId, (creatures.map { $0.id }.max() ?? -1) + 1)
        controlled = s.controlled.flatMap { byId[$0] }
        rebuildGrid()
        log("💾 Wczytano zapis świata")
    }
}
