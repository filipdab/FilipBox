import Foundation
import CSDL2

// FilipBox na Linuksa: okno SDL2, ten sam świat co na macOS.
let args = CommandLine.arguments
if args.contains("--selftest") { exit(runSelfTest()) }
if args.contains("--snapshot") { exit(linuxSnapshot(args)) }
if args.contains("--help") || args.contains("-h") {
    print("""
    \(About.gameName) \(About.version) — sandbox, w którym jesteś bogiem.
    Użycie: FilipBox [--selftest] [--snapshot plik.bmp [szer wys] [--hero] [--wars]]
    """)
    exit(0)
}

guard SDL_Init(u32(SDL_INIT_VIDEO) | u32(SDL_INIT_AUDIO)) == 0 else {
    print("Nie mogę uruchomić SDL: \(sdlError())")
    exit(1)
}

let centered = i32(0x2FFF_0000)          // SDL_WINDOWPOS_CENTERED
guard let window = SDL_CreateWindow("\(About.gameName) – dabrowski.in", centered, centered, 1400, 940,
                                    u32(SDL_WINDOW_RESIZABLE) | u32(SDL_WINDOW_SHOWN)) else {
    print("Nie mogę otworzyć okna: \(sdlError())")
    exit(1)
}
SDL_SetWindowMinimumSize(window, 1100, 860)
var renderer = SDL_CreateRenderer(window, -1, u32(SDL_RENDERER_ACCELERATED) | u32(SDL_RENDERER_PRESENTVSYNC))
if renderer == nil { renderer = SDL_CreateRenderer(window, -1, u32(SDL_RENDERER_SOFTWARE)) }
guard let ren = renderer else { print("Nie mogę utworzyć renderera: \(sdlError())"); exit(1) }

let game = LinuxGame()
var texture: OpaquePointer? = nil
var texW: Int32 = 0, texH: Int32 = 0
SDL_StartTextInput()

func keyName(_ e: SDL_Event) -> String { String(cString: SDL_GetKeyName(e.key.keysym.sym)) }
func modState() -> UInt32 { u32(SDL_GetModState()) }
let ctrlMask = u32(KMOD_LCTRL) | u32(KMOD_RCTRL) | u32(KMOD_LGUI) | u32(KMOD_RGUI)
let shiftMask = u32(KMOD_LSHIFT) | u32(KMOD_RSHIFT)
let altMask = u32(KMOD_LALT) | u32(KMOD_RALT)

var event = SDL_Event()
while !game.quit {
    let t0 = SDL_GetTicks()
    while SDL_PollEvent(&event) != 0 {
        let type = event.type
        if type == u32(SDL_QUIT) {
            game.quit = true
        } else if type == u32(SDL_KEYDOWN) {
            game.keyDown(keyName(event), ctrl: u32(event.key.keysym.mod) & ctrlMask != 0)
        } else if type == u32(SDL_KEYUP) {
            game.keyUp(keyName(event))
        } else if type == u32(SDL_TEXTINPUT) {
            var t = event.text.text
            let s = withUnsafePointer(to: &t) { $0.withMemoryRebound(to: CChar.self, capacity: 32) { String(cString: $0) } }
            game.textInput(s)
        } else if type == u32(SDL_MOUSEBUTTONDOWN) {
            game.mouseDown(Int(event.button.x), Int(event.button.y), button: Int(event.button.button))
        } else if type == u32(SDL_MOUSEBUTTONUP) {
            game.mouseUp(button: Int(event.button.button))
        } else if type == u32(SDL_MOUSEMOTION) {
            game.mouseMove(Int(event.motion.x), Int(event.motion.y))
        } else if type == u32(SDL_MOUSEWHEEL) {
            var dx = Int(event.wheel.x), dy = Int(event.wheel.y)
            if u32(event.wheel.direction) == u32(SDL_MOUSEWHEEL_FLIPPED) { dx = -dx; dy = -dy }
            let m = modState()
            game.wheel(dx, dy, shift: m & shiftMask != 0, alt: m & altMask != 0 || m & ctrlMask != 0)
        }
    }

    var w: Int32 = 0, h: Int32 = 0
    SDL_GetWindowSize(window, &w, &h)
    if w != texW || h != texH || texture == nil {
        if let t = texture { SDL_DestroyTexture(t) }
        texture = SDL_CreateTexture(ren, u32(SDL_PIXELFORMAT_ARGB8888), i32(SDL_TEXTUREACCESS_STREAMING), w, h)
        texW = w; texH = h
        game.cv.resize(Int(w), Int(h))
    }

    game.tick()
    game.draw()
    if let tex = texture {
        _ = game.cv.px.withUnsafeBytes { SDL_UpdateTexture(tex, nil, $0.baseAddress, Int32(game.cv.w * 4)) }
        SDL_RenderClear(ren)
        SDL_RenderCopy(ren, tex, nil, nil)
        SDL_RenderPresent(ren)
    }
    let dt = SDL_GetTicks() - t0
    if dt < 33 { SDL_Delay(33 - dt) }
}
if let t = texture { SDL_DestroyTexture(t) }
SDL_DestroyRenderer(ren)
SDL_DestroyWindow(window)
SDL_Quit()
