import AppKit

/// Pikselowe ikonki narzędzi (16×16), rysowane z map znaków i palety.
enum ToolIcons {
    static let size = 16

    static let palette: [Character: UInt32] = [
        "k": 0x14101C, // obrys
        "w": 0xF4F4F4, "g": 0xB8B8C0, "G": 0x6E6E78,
        "s": 0xF0C8A0, "S": 0xC89870, "h": 0x5A3A1C,
        "b": 0x3C78D8, "B": 0x24489C, "c": 0x9CD4FA,
        "r": 0xD83020, "R": 0x8C1C14, "o": 0xF08020,
        "y": 0xFFE040, "Y": 0xFFF6B8, "a": 0xD8A030,
        "l": 0x9CDC5C, "e": 0x4CA03C, "E": 0x24682C,
        "n": 0x8C5A30, "N": 0x5A3418,
        "t": 0xE8D498, "T": 0xC8AE6C,
        "p": 0x6A3490, "P": 0xC090E0,
        "m": 0x9A9690, "M": 0x625E5A,
        "u": 0x7CB858, "U": 0x4A7C32,
        "x": 0x26262E, "z": 0xF26A14,
    ]

    static func art(_ t: Tool) -> [String] {
        switch t {
        case .raise: return [
            ".......kk.......", "......kyyk......", ".....kyyyyk.....", "....kyyyyyyk....",
            "...kkkkyykkkk...", "......kyyk......", "......kyyk......", "......kkkk......",
            "................", "......kkkk......", "....kkeellkk....", "...keeeelllek...",
            "..keeeeeeellek..", ".keeEeeeeeeeeek.", "kEEEEnnnnnnEEEEk", "kkkkkkkkkkkkkkkk"]
        case .lower: return [
            "......kkkk......", "......kyyk......", "......kyyk......", "...kkkkyykkkk...",
            "....kyyyyyyk....", ".....kyyyyk.....", "......kyyk......", ".......kk.......",
            "................", "kk............kk", "lekkbbccbbbbkkel", "eeekkbbbbbBkkeee",
            "eeeeekkBBkkeeeee", "EeeeeeekkeeeeeeE", "nnnnnnnnnnnnnnnn", "kkkkkkkkkkkkkkkk"]
        case .water: return [
            "................", ".......kk.......", "......kcck......", ".....kccbbk.....",
            ".....kcbbbk.....", "......kbbk......", ".......kk.......", "................",
            "..kk......kk....", ".kcck....kcck...", "kcbbck..kcbbck..", "bbbbbbbbbbbbbbbb",
            "bbcbbbbbbbcbbbbb", "BbbbbbBbbbbbbBbb", "BBBBBBBBBBBBBBBB", "kkkkkkkkkkkkkkkk"]
        case .sand: return [
            "................", "...........kkk..", "..........kyyyk.", "..........kyyyk.",
            "..........kyyyk.", "...........kkk..", "................", "................",
            "....kkkk........", "..kkttttkk......", ".kttttttTTkkkk..", "kttttttTTTttttkk",
            "tttttTTTttttttTk", "ttttTTttttttTTTt", "TTTTTTTTTTTTTTTT", "kkkkkkkkkkkkkkkk"]
        case .grass: return [
            "................", "................", "................", "................",
            "..k.......k.....", "..kl..k...kl..k.", ".klek.kl.kle.kl.", ".kleklle.kleklel",
            "kleelleekleelele", "eleeeleeleeeleel", "eeEeeeeEeeeEeeee", "EeeeEeeeeEeeeEee",
            "eEeeeeEeeeeEeeeE", "EEEEEEEEEEEEEEEE", "NnnnnnNnnnnnnNnn", "kkkkkkkkkkkkkkkk"]
        case .forest: return [
            ".......kk.......", "......kllk......", ".....klleek.....", "....kkleeekk....",
            ".....kleeek.....", "....klleeeEk....", "...kkleeeeEkk...", "....kleeeeEk....",
            "...klleeeeeEk...", "..klleeeeeeEEk..", ".kleeeeeeeeeEEk.", ".kkkkkkkkkkkkkk.",
            "......knnk......", "......knNk......", "....kkkkkkkk....", "................"]
        case .mountain: return [
            "................", "................", ".....kk.........", "....kwwk........",
            "...kwwwgk.......", "...kwgmmk..kk...", "..kgmmmmMkkwwk..", "..kmmmmmMkwwgmk.",
            ".kmmmmmMMkgmmmk.", ".kmmmmmMMmmmmMMk", "kmmmmmMMMmmmmMMk", "kmmmmMMMmmmmMMMk",
            "kmmmMMMmmmmMMMMk", "kMMMMMMMMMMMMMMk", "kkkkkkkkkkkkkkkk", "................"]
        case .lava: return [
            "................", "................", "................", "................",
            ".....kk....k....", "....kzyk..kzk...", ".....kk....k....", "................",
            "..kkkkkkkkkkkk..", ".kNzzzyyzzzzzNk.", "kNzzyyyzzzzyzzNk", "kNzzzzzzyyzzzzNk",
            "kNrzzzzzzzzzzrNk", ".kNrrzzzzzzrrNk.", "..kkkkkkkkkkkk..", "................"]
        case .human: return [
            "................", ".....kkkkkk.....", "....khhhhhhk....", "....khssssSk....",
            "....kskssksk....", "....kssssssk....", ".....kssssk.....", "....kkbbbbkk....",
            "...kbbbbbbbbk...", "..ksbkbbbbkbsk..", "..kskBbbbbBksk..", "...kkBBBBBBkk...",
            ".....knnnnk.....", ".....kNkkNk.....", "....kkNk.kNkk...", "....kkk...kkk..."]
        case .elf: return [
            ".......kk.......", "......kEEk......", ".....kEeeEk.....", "....kEeeeeEk....",
            ".k..kEyyyyEk..k.", ".kssssksskssssk.", "..kkksssssskkk..", ".....kssssk.....",
            "....kkEEEEkk....", "...kEEeeeeEEk...", "..kskEeeeeEksk..", "...kkEEaaEEkk...",
            ".....knnnnk.....", ".....kNkkNk.....", "....kkNk.kNkk...", "....kkk...kkk..."]
        case .dwarf: return [
            "................", ".....kkkkkk.....", "....kgwggggk....", "..kkggggggggkk..",
            "....kkkkkkkk....", "....kskssksk....", "...kossssssok...", "...koooSSoook...",
            "...kooooooook...", "..ksoooooooosk..", "..kskooooooksk..", "....kbboobbk....",
            "....kaaaaaak....", "....knNkkNnk....", "...kkNNk.kNNkk..", "...kkkk...kkkk.."]
        case .orc: return [
            "................", "................", ".....kkkkkk.....", "....khhhhhhk....",
            "...kUuuuuuuUk...", "...kuruuuuruk...", "...kuuuUUuuuk...", "...kuwkkkkwuk...",
            "....kUuuuuUk....", "...kkNNNNNNkk...", "..kukNGNNGNkuk..", "..kukNNNNNNkuk..",
            "...kkRRRRRRkk...", ".....kUkkUk.....", "....kkUk.kUkk...", "....kkk...kkk..."]
        case .sheep: return [
            "................", "................", "................", "................",
            "......kkkkkk....", "....kkwwwwwwkk..", ".kkkwwgwwwgwwwk.", "kGGGkwwwwwwwgwwk",
            "kGkGkwwwgwwwwwwk", "kGGGkwwwwwwwwwgk", ".kkkwwgwwwwgwwk.", "...kwwwwwwwwwk..",
            "....kGk...kGk...", "....kGk...kGk...", "....kkk...kkk...", "................"]
        case .wolf: return [
            "................", "................", "................", "...k.k..........",
            "..kgkgk.........", "..kgggk.........", ".kgkgggkkkkkkk.k", "kkggggggggggggkk",
            "..kgggggggggGGk.", "...kGgggggggGGk.", "...kGkkkkkkGk...", "...kGk....kGk...",
            "...kkk....kkk...", "................", "................", "................"]
        case .fire: return [
            "........k.......", ".......kok......", "......kooyk.....", "..k...koyyok....",
            ".kok.koyyyyok...", ".kookoyyYYyok...", "kooyoyyYYYyyok..", "kroyyyYYYYYyyok.",
            "kroyyYYwwYYyyrok", "kroyyYYwwwYYyrok", "krooyYYwwYYyoork", ".kroyyYYYYyyork.",
            "..krooyyyyoork..", "...kkrrrrrrkk...", ".....kkkkkk.....", "................"]
        case .lightning: return [
            "...kkkk.kkkk....", "..kggggkggggk...", ".kgggggggggggk..", ".kGGGGGGGGGGGk..",
            "..kkkkykkkkkk...", ".....kyyk.......", "....kyyk........", "...kyyykkk......",
            "...kyyyyyyk.....", "...kkkkyyk......", "......kyyk......", ".....kyyk.......",
            ".....kyk........", "....kyk.........", "....kk..........", "................"]
        case .meteor: return [
            "...............y", ".............yo.", "...........yoy..", "..........yoo...",
            "........kkoyo...", "......kknnkoy...", ".....knnnNNko...", "....knnnnnNNk...",
            "...knNnnnnnNNk..", "...knnnnNnnnNk..", "...kNnnnnnnNNk..", "....kNNnnnNNk...",
            ".....kNNNNNk....", "......kkkkk.....", "................", "................"]
        case .volcano: return [
            ".....gg..gg.....", "....gGGggGGg....", "......gGGg......", ".......zy.......",
            "......kzyzk.....", ".....kMzzzMk....", ".....kmMzMmk....", "....kmmmzmmMk...",
            "....kmmmmzmMk...", "...kmmmmmzmMMk..", "...kmmmmmmzmMk..", "..kmmmmmmmmzMMk.",
            "..kMmmmmmmmmzMk.", ".kMMMMMMMMMMMzMk", ".kkkkkkkkkkkkkkk", "................"]
        case .earthquake: return [
            "................", "................", "..k.....k....k..", ".k.....k....k...",
            "kkkkkkk..kkkkkkk", "eeeeeek..keeeeee", "nnnnnnk..knnnnnn", "nNnnnnnk..knnNnn",
            "nnnnNnk..knnnnnn", "NnnnnnnNk..knnNn", "nnNnnnnk..knnnnn", "nnnnnNk..knnnnNn",
            "NNNNNNNk.kNNNNNN", "kkkkkkkkkkkkkkkk", "................", "................"]
        case .plague: return [
            "................", ".....kkkkkk.....", "....kwwwwwwk....", "...kwwwwwwwwk...",
            "...kwwwwwwwgk...", "...kwkkwwkkgk...", "...kwkkwwkkgk...", "...kwwwkkwwgk...",
            "....kwwwwwgk....", ".....kwkwkk.....", ".....kkkkkk.....", "................",
            "..l..l...l...l..", ".lel.lel..lel...", "..l...l....l....", "................"]
        case .bless: return [
            ".......k........", "......kyk.......", "......kyk.......", ".....kyYyk......",
            "....kyYwYyk.....", ".kkkyYwwwYykkk..", "kyyYYwwwwwYYyyk.", ".kkkyYwwwYykkk..",
            "....kyYwYyk.....", ".....kyYyk......", "......kyk.......", "......kyk.......",
            ".k.....k.....k..", "kyk.........kyk.", ".k...........k..", "................"]
        case .smite: return [
            "...kkkk.kkkk....", "..kppppkppppk...", ".kpPPpppppPPpk..", ".kpppppppppppk..",
            "..kkkkrrkkkkk...", ".....krrk.......", ".....krYrk......", "....krYYrk......",
            ".....krYrk......", ".....krYrk......", "....krYYYrk.....", "...krYYwYYrk....",
            "..krrYwwwYrrk...", ".kkrrrrrrrrrkk..", "...kkkkkkkkk....", "................"]
        case .bomb: return [
            "...........y....", "..........yoy...", ".........kk.....", "........kn......",
            "......kkkkk.....", "......kGGGk.....", "....kkxxxxxkk...", "...kxxgxxxxxxk..",
            "..kxxgwxxxxxxxk.", "..kxxgxxxxxxxxk.", "..kxxxxxxxxxxxk.", "..kxxxxxxxxxxGk.",
            "...kxxxxxxxxGk..", "....kkxxxxxkk...", "......kkkkk.....", "................"]
        case .napalm: return [
            "....kkkkkkkk....", "....kGggggGk....", "...kkkkkkkkkk...", "...kRrrrrrrRk...",
            "...kRrrrrrrRk...", "...kkkkkkkkkk...", "...kRrroorrRk...", "...kRroyyorRk...",
            "...kRroyyorRk...", "...kRrroorrRk...", "...kkkkkkkkkk...", "...kRrrrrrrRk...",
            "...kkkkkkkkkk...", ".o..y..o..y..o..", "oyo.oyo.oyo.oyo.", "yry.ryr.yry.ryr."]
        case .cluster: return [
            ".........y......", "........k.......", "......kkkk......", ".....kxgxxk.....",
            ".....kgxxxk.....", ".....kxxxGk.....", "......kkkk......", "................",
            ".....y.......y..", "....k.......k...", "..kkkk....kkkk..", ".kxgxxk..kxgxxk.",
            ".kgxxxk..kgxxxk.", ".kxxxGk..kxxxGk.", "..kkkk....kkkk..", "................"]
        case .nuke: return [
            "................", "................", "....kkkkkkkk....", "...kyyyyyyyyk...",
            "..kyxxyyyyxxyk..", ".kyxxxxyyxxxxyk.", ".kyxxxxyyxxxxyk.", ".kyyxxyxxyxxyyk.",
            ".kyyyyyxxyyyyyk.", ".kyyyyyyyyyyyyk.", ".kyyyyxxxxyyyyk.", "..kyyxxxxxxyyk..",
            "...kyyxxxxyyk...", "....kkkkkkkk....", "................", "................"]
        case .control: return [
            "................", "................", "................", "................",
            "..kkkkkkkkkkkk..", ".kGggggggggggGk.", "kggkggggggggrggk", "kgkkkggggggbgygk",
            "kggkggggggggegGk", "kGgggGkkkkGgggGk", ".kGGGk....kGGGk.", "..kkk......kkk..",
            "................", "................", "................", "................"]
        case .rename: return [
            "................", "...........kPPk.", "..........kgggk.", ".........kyygk..",
            "........kyyak...", ".......kyyak....", "......kyyak.....", ".....kyyak......",
            "....kyyak.......", "...ktyak........", "..kttak.........", "..kxtk..........",
            "..kxk...........", "..kk............", "....kkkkkkkkkkk.", "................"]
        }
    }

    private static var cache: [Tool: CGImage] = [:]

    static func image(_ t: Tool) -> CGImage? {
        if let c = cache[t] { return c }
        let n = size
        var px = [UInt32](repeating: 0, count: n * n)
        for (y, row) in art(t).prefix(n).enumerated() {
            for (x, ch) in row.prefix(n).enumerated() {
                if let c = palette[ch] { px[y * n + x] = 0xFF00_0000 | c }
            }
        }
        let img = px.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8,
                                      bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return nil }
            return ctx.makeImage()
        }
        cache[t] = img
        return img
    }
}
