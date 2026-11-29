import Foundation

let TICKS_PER_YEAR = 100

// MARK: - Losowość

struct RNG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func d() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func i(_ n: Int) -> Int { n <= 0 ? 0 : Int(next() % UInt64(n)) }
    mutating func chance(_ p: Double) -> Bool { d() < p }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * d() }
}

func hash2(_ x: Int, _ y: Int, _ s: Int) -> Double {
    var h = UInt64(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ s &* 982451653)
    h = (h ^ (h >> 13)) &* 1274126177
    h = h ^ (h >> 16)
    return Double((h >> 8) & 0xFFFF) / 65535.0
}

func valueNoise(_ x: Double, _ y: Double, _ s: Int) -> Double {
    let fx = floor(x), fy = floor(y)
    let xi = Int(fx), yi = Int(fy)
    let xf = x - fx, yf = y - fy
    let u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf)
    let a = hash2(xi, yi, s), b = hash2(xi + 1, yi, s)
    let c = hash2(xi, yi + 1, s), d = hash2(xi + 1, yi + 1, s)
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}

func fbm(_ x: Double, _ y: Double, _ s: Int, _ octaves: Int) -> Double {
    var sum = 0.0, amp = 0.5, f = 1.0, norm = 0.0
    for o in 0..<octaves {
        sum += amp * valueNoise(x * f, y * f, s + o * 131)
        norm += amp
        amp *= 0.5
        f *= 2
    }
    return sum / norm
}

// MARK: - Teren, budynki, rasy

enum Terrain: UInt8 {
    case deepWater, water, sand, grass, forest, hills, mountain, snow, lava, ash

    var level: Int {
        switch self {
        case .deepWater: return 0
        case .water: return 1
        case .sand: return 2
        case .grass, .forest, .ash, .lava: return 3
        case .hills: return 4
        case .mountain: return 5
        case .snow: return 6
        }
    }
    static func fromLevel(_ l: Int) -> Terrain {
        let table: [Terrain] = [.deepWater, .water, .sand, .grass, .hills, .mountain, .snow]
        return table[max(0, min(6, l))]
    }
    var isWater: Bool { self == .deepWater || self == .water }
    var walkable: Bool { !isWater && self != .lava && self != .snow && self != .mountain }
    var flammable: Bool { self == .forest || self == .grass }
    var buildable: Bool { self == .grass || self == .sand || self == .ash || self == .hills || self == .forest }
    var name: String {
        ["Głęboka woda", "Płycizna", "Piasek", "Trawa", "Las", "Wzgórza", "Góry", "Śnieg", "Lawa", "Popiół"][Int(rawValue)]
    }
}

enum Building: UInt8 { case none, house, hall }

enum Race: Int, CaseIterable {
    case human, elf, dwarf, orc, sheep, wolf

    var isAnimal: Bool { self == .sheep || self == .wolf }
    var name: String { ["Ludzie", "Elfy", "Krasnoludy", "Orkowie", "Owce", "Wilki"][rawValue] }
    var lifespanYears: Double { [70, 160, 110, 50, 12, 14][rawValue] }
    var maxHp: Double { [100, 80, 130, 120, 30, 60][rawValue] }
    var attack: Double { [10, 9, 12, 15, 0, 14][rawValue] }
    var speed: Double { [0.12, 0.15, 0.09, 0.12, 0.07, 0.16][rawValue] }
    var aggression: Double { [1.0, 0.5, 0.8, 2.5, 0, 0][rawValue] }
}

// MARK: - Obiekty

final class Creature {
    let id: Int
    let race: Race
    var x: Double, y: Double
    var tx: Double, ty: Double
    var hp: Double
    var age: Double
    let lifespan: Double
    var hunger: Double = 0
    var civ: Int = -1
    var village: Int = -1
    var sick = 0
    var cd = 0
    var stuck = 0
    var raiding = false
    var settler: (Int, Int)? = nil
    var foe: Creature? = nil
    var alive = true

    // Postać gracza: imię, cechy (1–20, 5 = przeciętne) i ekwipunek. Używane też przez zwykłe istoty.
    var name = ""
    var strength = 5, agility = 5, toughness = 5
    var immortal = false
    var weapon: Weapon = .fists
    var armor: ArmorKind = .none
    var shield = false
    var potions = 0
    var wood = 0, stone = 0, sand = 0

    init(id: Int, race: Race, x: Double, y: Double, age: Double, lifespan: Double) {
        self.id = id
        self.race = race
        self.x = x; self.y = y
        self.tx = x; self.ty = y
        self.hp = race.maxHp
        self.age = age
        self.lifespan = lifespan
    }
    var arrived: Bool { abs(tx - x) < 0.3 && abs(ty - y) < 0.3 }
}

final class Civ {
    let id: Int
    let race: Race
    var name: String
    let color: UInt32
    var food: Double = 25
    var houses = 0
    var pop = 0
    var villageCount = 1
    var alive = true
    var starving = false
    var enemies = Set<Int>()
    var settlerUntil = 0
    let foundedYear: Int

    init(id: Int, race: Race, name: String, color: UInt32, year: Int) {
        self.id = id; self.race = race; self.name = name; self.color = color; self.foundedYear = year
    }
}

final class Village {
    let id: Int, civ: Int, x: Int, y: Int
    var alive = true
    init(id: Int, civ: Int, x: Int, y: Int) { self.id = id; self.civ = civ; self.x = x; self.y = y }
}

let civPalette: [UInt32] = [
    0xE53935, 0x1E88E5, 0xFDD835, 0x8E24AA, 0xFB8C00, 0x00ACC1,
    0xD81B60, 0x7CB342, 0x5E35B1, 0xF4511E, 0x00897B, 0xC0CA33,
]

// MARK: - Świat

final class World {
    let W: Int, H: Int
    var terrain: [Terrain]
    var heat: [Int16]
    var fire: [UInt8]
    var building: [Building]
    var owner: [Int16]
    var creatures: [Creature] = []
    var civs: [Civ] = []
    var villages: [Village] = []
    var events: [String] = []
    var rng: RNG
    var tick = 0
    var nextId = 0
    let cell = 8
    let gridW: Int, gridH: Int
    var grid: [[Creature]]
    /// Wybuchy do narysowania (efekt wizualny): środek, promień, czy atomowy.
    var blasts: [(x: Double, y: Double, r: Double, nuke: Bool)] = []
    /// Dźwięki zdarzeń do odtworzenia przez widok (opróżniane co klatkę).
    var sounds: [Sfx] = []
    /// Wojny: kto komu ją wypowiedział, od kiedy, straty.
    var wars: [War] = []
    /// Wiadomości dla narratora (opróżniane przez widok co klatkę).
    var narration: [(Narr, String)] = []

    func sfx(_ s: Sfx) {
        if sounds.count < 16 && !sounds.contains(s) { sounds.append(s) }
    }

    /// Istota, którą steruje gracz (nil = brak).
    var controlled: Creature? = nil
    /// Kierunek ruchu z klawiatury (-1…1).
    var controlDX = 0.0, controlDY = 0.0
    /// Cel marszu wskazany myszką.
    var controlTarget: (Double, Double)? = nil
    /// Gracz nacisnął „atak”.
    var controlAttack = false
    /// Gracz nacisnął „burz / ścinaj”.
    var controlWork = false
    /// Uszkodzenia budynków i drzew zadane przez gracza (indeks kafelka → liczba uderzeń).
    var tileDamage: [Int: Int] = [:]
    /// Lecące strzały (efekt wizualny): skąd, dokąd, wiek w klatkach.
    var arrows: [(x0: Double, y0: Double, x1: Double, y1: Double, age: Int)] = []
    /// Zamach bronią sterowanej postaci (efekt wizualny): skąd, w którą stronę, wiek w klatkach.
    var swing: (x: Double, y: Double, tx: Double, ty: Double, age: Int) = (0, 0, 0, 0, 99)

    var year: Int { tick / TICKS_PER_YEAR }

    init(width: Int, height: Int, seed: UInt64) {
        W = width; H = height
        let n = width * height
        terrain = Array(repeating: .deepWater, count: n)
        heat = Array(repeating: 0, count: n)
        fire = Array(repeating: 0, count: n)
        building = Array(repeating: .none, count: n)
        owner = Array(repeating: -1, count: n)
        rng = RNG(state: seed)
        gridW = (width + cell - 1) / cell
        gridH = (height + cell - 1) / cell
        grid = Array(repeating: [], count: gridW * gridH)
        generate(seed: seed)
    }

    @inline(__always) func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
    @inline(__always) func inb(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < W && y < H }

    func log(_ s: String) {
        events.append("Rok \(year): \(s)")
        if events.count > 60 { events.removeFirst() }
    }

    // MARK: Generowanie

    func generate(seed: UInt64) {
        rng = RNG(state: seed)
        let s = Int(rng.next() & 0xFFFF)
        for y in 0..<H {
            for x in 0..<W {
                let nx = Double(x) / Double(W) - 0.5, ny = Double(y) / Double(H) - 0.5
                let d2 = (nx * nx + ny * ny) * 4
                let h = fbm(Double(x) / 38, Double(y) / 38, s, 5) * 1.25 - 0.05 - d2 * 0.45
                let m = fbm(Double(x) / 22 + 100, Double(y) / 22 + 100, s + 7, 3)
                let t: Terrain
                if h < 0.30 { t = .deepWater }
                else if h < 0.39 { t = .water }
                else if h < 0.42 { t = .sand }
                else if h < 0.62 { t = m > 0.55 ? .forest : .grass }
                else if h < 0.68 { t = .hills }
                else if h < 0.76 { t = .mountain }
                else { t = .snow }
                let i = idx(x, y)
                terrain[i] = t
                heat[i] = 0; fire[i] = 0; building[i] = .none; owner[i] = -1
            }
        }
        creatures.removeAll(); civs.removeAll(); villages.removeAll(); events.removeAll()
        tick = 0
        for _ in 0..<50 { spawnRandom(.sheep) }
        for _ in 0..<6 { spawnRandom(.wolf) }
        log("Świat został stworzony. Czas na boskie decyzje!")
    }

    func spawnRandom(_ race: Race) {
        for _ in 0..<200 {
            let x = rng.i(W), y = rng.i(H)
            let t = terrain[idx(x, y)]
            if t == .grass || t == .forest {
                spawn(race, Double(x) + 0.5, Double(y) + 0.5)
                return
            }
        }
    }

    @discardableResult
    func spawn(_ race: Race, _ x: Double, _ y: Double, adult: Bool = true) -> Creature? {
        guard x >= 0, y >= 0, inb(Int(x), Int(y)), terrain[idx(Int(x), Int(y))].walkable else { return nil }
        if creatures.count > 4000 { return nil }
        let life = race.lifespanYears * Double(TICKS_PER_YEAR) * rng.range(0.75, 1.2)
        let age = adult ? life * rng.range(0.22, 0.3) : 0
        let c = Creature(id: nextId, race: race, x: x, y: y, age: age, lifespan: life)
        nextId += 1
        creatures.append(c)
        return c
    }

    // MARK: Siatka przestrzenna

    func rebuildGrid() {
        for i in 0..<grid.count { grid[i].removeAll(keepingCapacity: true) }
        for c in creatures where c.alive {
            let gx = max(0, min(gridW - 1, Int(c.x) / cell))
            let gy = max(0, min(gridH - 1, Int(c.y) / cell))
            grid[gy * gridW + gx].append(c)
        }
    }

    func forEachNear(_ x: Double, _ y: Double, _ r: Double, _ body: (Creature) -> Void) {
        let gx0 = max(0, Int(max(0, x - r)) / cell), gx1 = min(gridW - 1, Int(x + r) / cell)
        let gy0 = max(0, Int(max(0, y - r)) / cell), gy1 = min(gridH - 1, Int(y + r) / cell)
        if gx0 > gx1 || gy0 > gy1 { return }
        let r2 = r * r
        for gy in gy0...gy1 {
            for gx in gx0...gx1 {
                for o in grid[gy * gridW + gx] where o.alive {
                    let dx = o.x - x, dy = o.y - y
                    if dx * dx + dy * dy <= r2 { body(o) }
                }
            }
        }
    }

    func nearest(_ x: Double, _ y: Double, _ r: Double, _ pred: (Creature) -> Bool) -> Creature? {
        var best: Creature? = nil
        var bd = Double.infinity
        forEachNear(x, y, r) { o in
            if pred(o) {
                let dx = o.x - x, dy = o.y - y
                let d = dx * dx + dy * dy
                if d < bd { bd = d; best = o }
            }
        }
        return best
    }

    func count(_ x: Double, _ y: Double, _ r: Double, _ pred: (Creature) -> Bool) -> Int {
        var n = 0
        forEachNear(x, y, r) { o in if pred(o) { n += 1 } }
        return n
    }

    // MARK: Krok symulacji

    func step() {
        tick += 1
        rebuildGrid()
        for c in civs { c.pop = 0 }
        for c in creatures where c.alive && c.civ >= 0 { civs[c.civ].pop += 1 }
        let snapshot = creatures
        for c in snapshot where c.alive { update(c) }
        if let h = controlled, !h.alive {
            controlled = nil
            log("💀 Twój ludzik \(h.name) zginął")
            narrate(.hero, "Twoja postać, \(h.name), zginęła.")
        }
        creatures.removeAll { !$0.alive }
        for civ in civs where civ.alive && (tick + civ.id) % 20 == 0 { updateCiv(civ) }
        updateTiles()
    }

    func clampX(_ v: Double) -> Double { max(0.5, min(Double(W) - 0.5, v)) }
    func clampY(_ v: Double) -> Double { max(0.5, min(Double(H) - 0.5, v)) }

    func wander(_ c: Creature, _ cx: Double, _ cy: Double, _ r: Double) {
        c.tx = clampX(cx + rng.range(-r, r))
        c.ty = clampY(cy + rng.range(-r, r))
    }

    func dist(_ a: Creature, _ b: Creature) -> Double {
        let dx = a.x - b.x, dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    func update(_ c: Creature) {
        c.age += 1
        if c.cd > 0 { c.cd -= 1 }
        let i = idx(Int(c.x), Int(c.y))
        if fire[i] > 0 { c.hp -= 3 }
        let t = terrain[i]
        if t == .lava { c.hp -= 25 }
        if !t.walkable {
            if t.isWater { c.hp -= 0.4 }
            escape(c)
        }
        if c.sick > 0 {
            c.sick -= 1
            c.hp -= 0.07
            if rng.chance(0.03), let o = nearest(c.x, c.y, 2, { !$0.race.isAnimal && $0.sick == 0 && $0 !== c }) {
                o.sick = 500
            }
        }
        if c.civ >= 0 && civs[c.civ].starving { c.hp -= 0.03 }
        if c.immortal { c.hp = max(c.hp, 1); c.age = min(c.age, c.lifespan * 0.5) }
        if c.age > c.lifespan || c.hp <= 0 { c.alive = false; return }
        if c === controlled {
            controlStep(c)
            move(c)
            return
        }
        switch c.race {
        case .sheep: sheep(c)
        case .wolf: wolf(c)
        default: person(c)
        }
        move(c)
    }

    // MARK: Sterowanie przez gracza

    func describe(_ c: Creature) -> String {
        var s = c.name.isEmpty ? c.race.name : "\(c.name) (\(c.race.name))"
        if c.civ >= 0 && c.civ < civs.count { s += " z królestwa \(civs[c.civ].name)" }
        return s
    }

    func takeControl(_ c: Creature?) {
        controlled = c
        controlTarget = nil
        controlDX = 0; controlDY = 0
        if let c = c { giveName(c); log("🎮 Przejmujesz kontrolę: \(describe(c))") }
    }

    func controlStep(_ c: Creature) {
        c.hunger = 0
        if controlDX != 0 || controlDY != 0 {
            controlTarget = nil
            c.tx = clampX(c.x + controlDX)
            c.ty = clampY(c.y + controlDY)
        } else if let t = controlTarget {
            c.tx = t.0; c.ty = t.1
            if c.arrived || c.stuck > 6 { controlTarget = nil }
        } else {
            c.tx = c.x; c.ty = c.y
        }
        if controlAttack {
            controlAttack = false
            heroAttack(c)
        }
        if controlWork {
            controlWork = false
            heroWork(c)
        }
    }

    func renameCiv(_ id: Int, to newName: String) {
        guard id >= 0 && id < civs.count else { return }
        let old = civs[id].name
        civs[id].name = newName
        log("👑 Królestwo \(old) nosi teraz nazwę \(newName)")
    }

    func escape(_ c: Creature) {
        let ix = Int(c.x), iy = Int(c.y)
        for r in 1...4 {
            for _ in 0..<8 {
                let x = ix + rng.i(2 * r + 1) - r, y = iy + rng.i(2 * r + 1) - r
                if inb(x, y) && terrain[idx(x, y)].walkable {
                    c.tx = Double(x) + 0.5; c.ty = Double(y) + 0.5
                    return
                }
            }
        }
    }

    func move(_ c: Creature) {
        let dx = c.tx - c.x, dy = c.ty - c.y
        let d = (dx * dx + dy * dy).squareRoot()
        if d < 0.05 { return }
        let s = min(c.speed, d)
        let nx = c.x + dx / d * s, ny = c.y + dy / d * s
        guard nx >= 0, ny >= 0, nx < Double(W), ny < Double(H) else {
            c.tx = c.x; c.ty = c.y; c.stuck += 1; return
        }
        let here = terrain[idx(Int(c.x), Int(c.y))].walkable
        if terrain[idx(Int(nx), Int(ny))].walkable || !here {
            c.x = nx; c.y = ny; c.stuck = 0
        } else {
            c.tx = c.x; c.ty = c.y; c.stuck += 1
        }
    }

    // MARK: Zwierzęta

    func sheep(_ c: Creature) {
        c.hunger += 1
        if c.hunger > 400 { c.hp -= 0.05 }
        let t = terrain[idx(Int(c.x), Int(c.y))]
        if c.hunger > 120 && (t == .grass || t == .forest) { c.hunger = 0 }
        if (c.id + tick) % 6 == 0, let w = nearest(c.x, c.y, 4, { $0.race == .wolf }) {
            c.tx = clampX(c.x + (c.x - w.x) * 2)
            c.ty = clampY(c.y + (c.y - w.y) * 2)
        } else if c.arrived && rng.chance(0.05) {
            wander(c, c.x, c.y, 4)
        }
        if c.hunger < 150 && c.age > c.lifespan * 0.2 && rng.chance(0.003)
            && count(c.x, c.y, 6, { $0.race == .sheep }) < 10 {
            spawn(.sheep, c.x, c.y, adult: false)
        }
    }

    func wolf(_ c: Creature) {
        c.hunger += 1
        if c.hunger > 700 { c.hp -= 0.08 }
        if c.hunger > 150 && (c.id + tick) % 3 == 0 {
            let starving = c.hunger > 400
            if let p = nearest(c.x, c.y, 12, { o in o.race == .sheep || (starving && !o.race.isAnimal) }) {
                c.tx = p.x; c.ty = p.y
                if dist(c, p) < 1.0 && c.cd == 0 {
                    hit(p, by: c, c.attackPower)
                    c.cd = 8
                    if p.hp <= 0 { p.alive = false; c.hunger = 0 }
                }
            }
        }
        if c.arrived && rng.chance(0.04) { wander(c, c.x, c.y, 6) }
        if c.hunger < 100 && c.age > c.lifespan * 0.25 && rng.chance(0.002)
            && count(c.x, c.y, 10, { $0.race == .wolf }) < 4 {
            spawn(.wolf, c.x, c.y, adult: false)
        }
    }

    // MARK: Ludy

    func nearestVillage(civ: Int, x: Double, y: Double) -> Village? {
        var best: Village? = nil
        var bd = Double.infinity
        for v in villages where v.alive && v.civ == civ {
            let dx = Double(v.x) - x, dy = Double(v.y) - y
            let d = dx * dx + dy * dy
            if d < bd { bd = d; best = v }
        }
        return best
    }

    func person(_ c: Creature) {
        if c.civ >= 0 && !civs[c.civ].alive { c.civ = -1; c.village = -1 }
        if c.civ < 0 { nomad(c); return }
        let civ = civs[c.civ]

        var home: Village? = nil
        if c.village >= 0 && c.village < villages.count && villages[c.village].alive {
            home = villages[c.village]
        } else {
            home = nearestVillage(civ: civ.id, x: c.x, y: c.y)
            c.village = home?.id ?? -1
        }

        // Walka
        if let f = c.foe {
            if !f.alive || dist(c, f) > 9 {
                c.foe = nil
            } else {
                c.tx = f.x; c.ty = f.y
                if dist(c, f) < 1.1 && c.cd == 0 {
                    hit(f, by: c, c.attackPower * rng.range(0.6, 1.4))
                    c.cd = 10
                    if f.hp <= 0 {
                        f.alive = false
                        c.foe = nil
                        if f.race == .sheep { civ.food += 10 }
                    }
                }
                return
            }
        }
        if (c.id + tick) % 4 == 0 {
            let foe = nearest(c.x, c.y, 6) { o in
                if o.race == .wolf { return true }
                return o.civ >= 0 && civ.enemies.contains(o.civ)
            }
            if let f = foe { c.foe = f; return }
            if civ.food < 40 && (c.id + tick) % 12 == 0,
               let s = nearest(c.x, c.y, 5, { $0.race == .sheep }) {
                c.foe = s; return
            }
        }

        // Podpalanie wrogich budynków
        let i = idx(Int(c.x), Int(c.y))
        let o = Int(owner[i])
        if o >= 0 && civ.enemies.contains(o) && building[i] != .none && fire[i] == 0 && rng.chance(0.03) {
            fire[i] = 50
        }

        // Osadnik
        if let s = c.settler {
            c.tx = Double(s.0) + 0.5; c.ty = Double(s.1) + 0.5
            if abs(c.x - c.tx) < 0.8 && abs(c.y - c.ty) < 0.8 {
                if canFound(s.0, s.1, 4) {
                    let v = foundVillage(civ, s.0, s.1)
                    c.village = v.id
                    sfx(.settlement); log("\(civ.name) zakłada nową osadę")
                }
                c.settler = nil
            } else if c.stuck > 3 {
                c.settler = nil
            }
            return
        }

        // Najazd
        if c.raiding {
            if c.arrived || c.stuck > 3 { c.raiding = false }
            return
        }
        if !civ.enemies.isEmpty && c.age > c.lifespan * 0.15 && rng.chance(0.0015 * civ.race.aggression) {
            var target: Village? = nil
            var bd = Double.infinity
            for v in villages where v.alive && civ.enemies.contains(v.civ) {
                let dx = Double(v.x) - c.x, dy = Double(v.y) - c.y
                let d = dx * dx + dy * dy
                if d < bd { bd = d; target = v }
            }
            if let t = target, bd < 60 * 60 {
                c.raiding = true
                c.tx = Double(t.x) + 0.5; c.ty = Double(t.y) + 0.5
                return
            }
        }

        guard let h = home else {
            if rng.chance(0.004) && canFound(Int(c.x), Int(c.y), 3) {
                let v = foundVillage(civ, Int(c.x), Int(c.y))
                c.village = v.id
            }
            if c.arrived && rng.chance(0.08) { wander(c, c.x, c.y, 6) }
            return
        }

        // Praca
        let hx = Double(h.x) + 0.5, hy = Double(h.y) + 0.5
        let dvx = c.x - hx, dvy = c.y - hy
        if dvx * dvx + dvy * dvy < 144 {
            var gain = 0.0
            switch terrain[i] {
            case .grass: gain = 0.06
            case .forest: gain = civ.race == .elf ? 0.12 : 0.07
            case .hills: gain = civ.race == .dwarf ? 0.12 : 0.05
            case .sand: gain = 0.03
            case .ash: gain = 0.01
            default: gain = 0
            }
            civ.food += gain
        }
        if c.arrived && rng.chance(0.1) {
            let per = Double(civ.houses) / Double(max(1, civ.villageCount))
            wander(c, hx, hy, min(10, 3 + per.squareRoot() * 1.6))
        }
    }

    func nomad(_ c: Creature) {
        if c.arrived && rng.chance(0.08) { wander(c, c.x, c.y, 6) }
        if (c.id + tick) % 30 == 0 {
            let ix = Int(c.x), iy = Int(c.y)
            let o = Int(owner[idx(ix, iy)])
            if o >= 0 && civs[o].alive && civs[o].race == c.race {
                c.civ = o
                return
            }
            if c.age > c.lifespan * 0.15 && canFound(ix, iy, 6) && rng.chance(0.3) {
                let civ = newCiv(c.race)
                let v = foundVillage(civ, ix, iy)
                c.civ = civ.id
                c.village = v.id
                forEachNear(c.x, c.y, 8) { o in
                    if o.race == c.race && o.civ < 0 { o.civ = civ.id; o.village = v.id }
                }
                sfx(.civFounded); log("👑 Powstało królestwo \(civLabel(civ)) · \(c.race.name)")
                narrate(.kingdoms, "Powstało nowe królestwo \(civ.name), \(colorName(civ).0). Rasa: \(c.race.name.lowercased()).")
            }
        }
    }

    func canFound(_ x: Int, _ y: Int, _ r: Int) -> Bool {
        guard inb(x, y) else { return false }
        let i = idx(x, y)
        guard terrain[i].buildable, building[i] == .none, fire[i] == 0 else { return false }
        var land = 0, total = 0
        for yy in (y - r)...(y + r) {
            for xx in (x - r)...(x + r) {
                total += 1
                guard inb(xx, yy) else { continue }
                let j = idx(xx, yy)
                if owner[j] >= 0 { return false }
                if terrain[j].walkable { land += 1 }
            }
        }
        return land * 10 >= total * 5
    }

    func newCiv(_ race: Race) -> Civ {
        let a = ["Kar", "Vel", "Mor", "Dra", "Lin", "Tor", "Ast", "Bel", "Zor", "Wil", "Rad", "Sol", "Gor", "Ely", "Nar", "Bor"]
        let b = ["ia", "on", "grad", "heim", "ar", "or", "esh", "wia", "ania", "dor", "mir", "un"]
        let name = a[rng.i(a.count)] + b[rng.i(b.count)]
        let id = civs.count
        let base = civPalette[id % civPalette.count]
        let color = id >= civPalette.count ? mixColor(base, 0xFFFFFF, 0.35) : base
        let civ = Civ(id: id, race: race, name: name, color: color, year: year)
        civ.settlerUntil = tick + 600
        civs.append(civ)
        return civ
    }

    @discardableResult
    func foundVillage(_ civ: Civ, _ x: Int, _ y: Int) -> Village {
        let v = Village(id: villages.count, civ: civ.id, x: x, y: y)
        villages.append(v)
        let i = idx(x, y)
        building[i] = .hall
        if terrain[i] == .forest { terrain[i] = .grass }
        fire[i] = 0
        owner[i] = Int16(civ.id)
        claim(x, y, 4, civ.id)
        return v
    }

    func claim(_ cx: Int, _ cy: Int, _ r: Int, _ civ: Int) {
        circle(cx, cy, r) { i, _ in
            if owner[i] < 0 && !terrain[i].isWater { owner[i] = Int16(civ) }
        }
    }

    func destroyBuilding(_ i: Int) {
        if building[i] == .house {
            let o = Int(owner[i])
            if o >= 0 { civs[o].houses = max(0, civs[o].houses - 1) }
        }
        building[i] = .none
    }

    func updateCiv(_ civ: Civ) {
        var live: [Village] = []
        for v in villages where v.alive && v.civ == civ.id {
            if building[idx(v.x, v.y)] != .hall {
                v.alive = false
                sfx(.ruin); log("Osada \(civ.name) została zniszczona")
            } else {
                live.append(v)
            }
        }
        civ.villageCount = live.count
        if civ.pop == 0 { collapse(civ); return }

        civ.food -= Double(civ.pop) * 0.02 * 20
        civ.starving = civ.food < 0
        if civ.food < 0 { civ.food = 0 }

        for e in Array(civ.enemies) where !civs[e].alive { endWar(civ.id, e, announce: false) }

        guard !live.isEmpty else { return }

        // Budowa domów
        if civ.food >= 12 && civ.houses < civ.pop / 2 + 2 {
            let v = live[rng.i(live.count)]
            let per = Double(civ.houses) / Double(live.count)
            let r = 2 + Int(per.squareRoot() * 1.4)
            for _ in 0..<12 {
                let x = v.x + rng.i(2 * r + 1) - r, y = v.y + rng.i(2 * r + 1) - r
                guard inb(x, y), !(x == v.x && y == v.y) else { continue }
                let i = idx(x, y)
                if building[i] == .none && terrain[i].buildable && fire[i] == 0
                    && (owner[i] < 0 || Int(owner[i]) == civ.id) {
                    building[i] = .house
                    if terrain[i] == .forest { terrain[i] = .grass }
                    owner[i] = Int16(civ.id)
                    claim(x, y, 2, civ.id)
                    civ.houses += 1
                    civ.food -= 12
                    break
                }
            }
        }

        // Narodziny
        let cap = 3 + civ.houses * 3 + live.count * 2
        var births = 0
        while civ.pop < cap && civ.food >= 5 && births < 2 {
            let v = live[rng.i(live.count)]
            if let b = spawn(civ.race, Double(v.x) + 0.5, Double(v.y) + 0.5, adult: false) {
                b.civ = civ.id
                b.village = v.id
                civ.pop += 1
            }
            civ.food -= 5
            births += 1
        }

        // Ekspansja
        if civ.pop >= 10 && tick > civ.settlerUntil && live.count < 1 + civ.houses / 7 && rng.chance(0.4) {
            let v = live[rng.i(live.count)]
            for _ in 0..<20 {
                let ang = rng.range(0, 2 * Double.pi), d = rng.range(12, 26)
                let x = v.x + Int(cos(ang) * d), y = v.y + Int(sin(ang) * d)
                if inb(x, y) && canFound(x, y, 4) {
                    if let s = creatures.first(where: { $0.alive && $0.civ == civ.id && $0.settler == nil && $0.age > $0.lifespan * 0.15 }) {
                        s.settler = (x, y)
                        s.foe = nil
                        s.raiding = false
                        civ.settlerUntil = tick + 1200
                    }
                    break
                }
            }
        }

        // Dyplomacja
        if rng.chance(0.02 * civ.race.aggression) {
            let others = civs.filter { $0.alive && $0.id != civ.id && !civ.enemies.contains($0.id) }
            if !others.isEmpty {
                let o = others[rng.i(others.count)]
                let sameRace = o.race == civ.race
                if !sameRace || rng.chance(0.4) {
                    var close = false
                    for a in live {
                        for b in villages where b.alive && b.civ == o.id {
                            let dx = a.x - b.x, dy = a.y - b.y
                            if dx * dx + dy * dy < 45 * 45 { close = true; break }
                        }
                        if close { break }
                    }
                    if close { startWar(civ, o) }
                }
            }
        }
        for e in Array(civ.enemies) where rng.chance(0.01) { endWar(civ.id, e, announce: true) }
    }

    func collapse(_ civ: Civ) {
        civ.alive = false
        for i in 0..<(W * H) where Int(owner[i]) == civ.id {
            owner[i] = -1
            if building[i] != .none {
                building[i] = .none
                if terrain[i] == .grass || terrain[i] == .forest { terrain[i] = .ash }
            }
        }
        for v in villages where v.civ == civ.id { v.alive = false }
        for o in civs { o.enemies.remove(civ.id) }
        wars.removeAll { $0.involves(civ.id) }
        sfx(.collapse); log("💀 Królestwo \(civLabel(civ)) upadło")
        narrate(.kingdoms, "Królestwo \(civ.name), \(colorName(civ).0), upadło.")
    }

    // MARK: Ogień, lawa, wzrost

    func randomNeighbor(_ i: Int) -> Int {
        var x = i % W, y = i / W
        switch rng.i(4) {
        case 0: x = min(W - 1, x + 1)
        case 1: x = max(0, x - 1)
        case 2: y = min(H - 1, y + 1)
        default: y = max(0, y - 1)
        }
        return idx(x, y)
    }

    func ignite(_ i: Int) {
        if fire[i] == 0 && !terrain[i].isWater && (terrain[i].flammable || building[i] != .none) {
            fire[i] = UInt8(30 + rng.i(30))
        }
    }

    func updateTiles() {
        for i in 0..<(W * H) {
            if fire[i] > 0 {
                if terrain[i].isWater { fire[i] = 0; continue }
                fire[i] -= 1
                if rng.chance(terrain[i] == .forest ? 0.1 : 0.06) { ignite(randomNeighbor(i)) }
                if fire[i] == 0 {
                    if building[i] != .none { destroyBuilding(i) }
                    if terrain[i].flammable { terrain[i] = .ash }
                }
            }
            if terrain[i] == .lava {
                heat[i] -= 1
                if heat[i] <= 0 { terrain[i] = .hills; heat[i] = 0; continue }
                if heat[i] > 40 && rng.chance(0.04) {
                    let n = randomNeighbor(i)
                    let tn = terrain[n]
                    if tn.isWater {
                        terrain[i] = .hills; heat[i] = 0
                        if rng.chance(0.5) { terrain[n] = .sand }
                    } else if tn != .lava && tn.level <= 4 {
                        terrain[n] = .lava
                        heat[n] = heat[i] - Int16(10 + rng.i(15))
                        destroyBuilding(n)
                        fire[n] = 0
                    }
                }
                if rng.chance(0.05) { ignite(randomNeighbor(i)) }
            }
        }
        for _ in 0..<700 {
            let i = rng.i(W * H)
            switch terrain[i] {
            case .ash:
                if fire[i] == 0 && rng.chance(0.08) { terrain[i] = .grass }
            case .grass:
                if building[i] == .none && owner[i] < 0 {
                    if terrain[randomNeighbor(i)] == .forest && rng.chance(0.06) { terrain[i] = .forest }
                    else if rng.chance(0.001) { terrain[i] = .forest }
                }
            default: break
            }
        }
    }

    // MARK: Moce boga

    func circle(_ cx: Int, _ cy: Int, _ r: Int, _ body: (Int, Double) -> Void) {
        for y in (cy - r)...(cy + r) {
            for x in (cx - r)...(cx + r) {
                guard inb(x, y) else { continue }
                let dx = Double(x - cx), dy = Double(y - cy)
                let d = (dx * dx + dy * dy).squareRoot()
                if d <= Double(r) + 0.3 { body(idx(x, y), d) }
            }
        }
    }

    func setTerrain(_ i: Int, _ t: Terrain) {
        if t == .forest && building[i] != .none { return }
        terrain[i] = t
        if t.isWater || t == .mountain || t == .snow || t == .lava { destroyBuilding(i) }
        if t.isWater { fire[i] = 0; owner[i] = -1 }
        if t == .lava { heat[i] = 300 }
    }

    func hurt(_ cx: Int, _ cy: Int, _ r: Double, _ dmg: Double) {
        forEachNear(Double(cx) + 0.5, Double(cy) + 0.5, r) { c in
            c.hp -= dmg
            if c.immortal { c.hp = max(c.hp, 1) }
            if c.hp <= 0 { c.alive = false }
        }
    }

    func apply(_ tool: Tool, _ cx: Int, _ cy: Int, _ r: Int, first: Bool) {
        rebuildGrid()
        switch tool {
        case .raise, .lower:
            circle(cx, cy, r) { i, _ in
                if terrain[i] != .lava && rng.chance(0.35) {
                    setTerrain(i, .fromLevel(terrain[i].level + (tool == .raise ? 1 : -1)))
                }
            }
        case .water:
            circle(cx, cy, r) { i, _ in if !terrain[i].isWater { setTerrain(i, .water) } }
        case .sand: circle(cx, cy, r) { i, _ in setTerrain(i, .sand) }
        case .grass: circle(cx, cy, r) { i, _ in setTerrain(i, .grass) }
        case .forest: circle(cx, cy, r) { i, _ in setTerrain(i, .forest) }
        case .mountain: circle(cx, cy, r) { i, _ in setTerrain(i, .mountain) }
        case .lava: circle(cx, cy, r) { i, _ in setTerrain(i, .lava) }
        case .human, .elf, .dwarf, .orc, .sheep, .wolf:
            let race = tool.race!
            for _ in 0..<10 {
                let x = Double(cx) + 0.5 + rng.range(-Double(r), Double(r))
                let y = Double(cy) + 0.5 + rng.range(-Double(r), Double(r))
                if spawn(race, x, y) != nil { break }
            }
        case .fire:
            circle(cx, cy, r) { i, _ in ignite(i) }
        case .lightning:
            circle(cx, cy, 1) { i, _ in
                ignite(i)
                if building[i] != .none && rng.chance(0.5) { destroyBuilding(i) }
            }
            hurt(cx, cy, 2, 80)
        case .meteor:
            let R = max(3, r)
            circle(cx, cy, R) { i, d in
                if d < Double(R) * 0.45 {
                    setTerrain(i, .lava); heat[i] = 180
                } else {
                    destroyBuilding(i)
                    if !terrain[i].isWater {
                        if terrain[i].level <= 3 { terrain[i] = .ash }
                        fire[i] = UInt8(30 + rng.i(30))
                    }
                }
            }
            hurt(cx, cy, Double(R) + 1, 9999)
            log("☄️ Meteoryt uderzył w świat!"); narrate(.disasters, "Meteoryt uderzył w świat!")
        case .volcano:
            circle(cx, cy, 5) { i, d in
                if d <= 2 { setTerrain(i, .lava); heat[i] = 520 }
                else if !terrain[i].isWater && rng.chance(0.5) { ignite(i) }
            }
            hurt(cx, cy, 3, 9999)
            log("🌋 Wybuchł wulkan!"); narrate(.disasters, "Wybuchł wulkan!")
        case .earthquake:
            let R = max(r, 8)
            circle(cx, cy, R) { i, _ in
                if terrain[i] != .lava && rng.chance(0.15) {
                    setTerrain(i, .fromLevel(terrain[i].level + (rng.chance(0.5) ? 1 : -1)))
                }
                if building[i] != .none && rng.chance(0.4) { destroyBuilding(i) }
            }
            hurt(cx, cy, Double(R), 25)
            log("🌍 Trzęsienie ziemi!"); narrate(.disasters, "Trzęsienie ziemi!")
        case .plague:
            forEachNear(Double(cx), Double(cy), Double(r + 4)) { c in
                if !c.race.isAnimal { c.sick = 600 }
            }
            log("☣️ Wybuchła zaraza!"); narrate(.disasters, "Wybuchła zaraza!")
        case .bless:
            var blessed = Set<Int>()
            circle(cx, cy, r + 3) { i, _ in
                if terrain[i] == .ash { terrain[i] = .grass }
                fire[i] = 0
                if owner[i] >= 0 { blessed.insert(Int(owner[i])) }
            }
            forEachNear(Double(cx), Double(cy), Double(r + 3)) { c in c.hp = c.maxHp; c.sick = 0 }
            for b in blessed { civs[b].food += 40 }
            log("✨ Boskie błogosławieństwo")
        case .smite:
            hurt(cx, cy, Double(r) + 0.5, 9999)
        case .control, .rename:
            break   // obsługiwane w GameView
        case .bomb:
            explode(cx, cy, tool.radius(brush: r))
        case .napalm:
            let R = tool.radius(brush: r)
            circle(cx, cy, R) { i, _ in
                if !terrain[i].isWater { fire[i] = UInt8(50 + rng.i(40)) }
            }
            hurt(cx, cy, Double(R), 40)
            blasts.append((Double(cx) + 0.5, Double(cy) + 0.5, Double(R), false))
        case .cluster:
            let R = Double(tool.radius(brush: r))
            for _ in 0..<9 {
                let a = rng.range(0, 2 * Double.pi), d = R * rng.d().squareRoot()
                explode(cx + Int(cos(a) * d), cy + Int(sin(a) * d), max(2, r / 3))
            }
        case .nuke:
            let R = tool.radius(brush: r)
            circle(cx, cy, R) { i, d in
                if d < Double(R) * 0.3 {
                    setTerrain(i, terrain[i] == .deepWater ? .deepWater : .water)
                } else if d < Double(R) * 0.7 {
                    destroyBuilding(i)
                    if !terrain[i].isWater {
                        if terrain[i].level <= 4 { terrain[i] = .ash }
                        fire[i] = UInt8(40 + rng.i(50))
                    }
                } else {
                    if building[i] != .none && rng.chance(0.5) { destroyBuilding(i) }
                    if !terrain[i].isWater && rng.chance(0.35) {
                        if terrain[i].flammable { terrain[i] = .ash }
                        fire[i] = UInt8(30 + rng.i(40))
                    }
                }
            }
            hurt(cx, cy, Double(R) * 0.8, 9999)
            hurt(cx, cy, Double(R), 70)
            blasts.append((Double(cx) + 0.5, Double(cy) + 0.5, Double(R), true))
            log("☢️ Zrzucono bombę atomową!"); narrate(.disasters, "Zrzucono bombę atomową!")
        }
    }

    /// Zwykły wybuch: krater, zniszczone budynki, ogień, ofiary.
    func explode(_ cx: Int, _ cy: Int, _ R: Int) {
        guard inb(cx, cy) else { return }
        circle(cx, cy, R) { i, d in
            let k = d / Double(max(1, R))
            if k < 0.35 && !terrain[i].isWater && terrain[i] != .lava {
                setTerrain(i, .fromLevel(terrain[i].level - 1))
            }
            if k < 0.8 { destroyBuilding(i) } else if building[i] != .none && rng.chance(0.4) { destroyBuilding(i) }
            if !terrain[i].isWater {
                if k < 0.6 && terrain[i].flammable { terrain[i] = .ash }
                if rng.chance(k < 0.6 ? 0.8 : 0.3) { fire[i] = UInt8(25 + rng.i(30)) }
            }
        }
        hurt(cx, cy, Double(R) * 0.7, 9999)
        hurt(cx, cy, Double(R) + 1, 50)
        blasts.append((Double(cx) + 0.5, Double(cy) + 0.5, Double(R), false))
    }

    // MARK: Statystyki

    var population: Int { creatures.reduce(0) { $0 + ($1.race.isAnimal ? 0 : 1) } }
    var animals: Int { creatures.count - population }
}

func mixColor(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
    let ar = Double((a >> 16) & 255), ag = Double((a >> 8) & 255), ab = Double(a & 255)
    let br = Double((b >> 16) & 255), bg = Double((b >> 8) & 255), bb = Double(b & 255)
    let r = UInt32(ar + (br - ar) * t), g = UInt32(ag + (bg - ag) * t), bl = UInt32(ab + (bb - ab) * t)
    return 0xFF00_0000 | (r << 16) | (g << 8) | bl
}
