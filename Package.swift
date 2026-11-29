// swift-tools-version:5.7
import PackageDescription

// Jeden kod gry (Sources/FilipBox/Core) i dwie nakładki: macOS (AppKit, Sources/FilipBox/Mac)
// oraz Linux (SDL2, Sources/FilipBox/Linux). Na każdym systemie budowana jest tylko jego wersja.
#if os(Linux)
let targets: [Target] = [
    .systemLibrary(name: "CSDL2", path: "Sources/CSDL2", pkgConfig: "sdl2",
                   providers: [.apt(["libsdl2-dev"]), .yum(["SDL2-devel"])]),
    .executableTarget(name: "FilipBox", dependencies: ["CSDL2"], path: "Sources/FilipBox", exclude: ["Mac"]),
]
#else
let targets: [Target] = [
    .executableTarget(name: "FilipBox", path: "Sources/FilipBox", exclude: ["Linux"]),
]
#endif

let package = Package(
    name: "FilipBox",
    platforms: [.macOS(.v12)],
    targets: targets
)
