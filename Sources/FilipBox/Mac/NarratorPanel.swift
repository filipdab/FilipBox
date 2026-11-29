import AppKit

extension GameView {
    /// Panel ustawień narratora (prawy górny róg mapy).
    func drawNarratorPanel(right: CGFloat, top: CGFloat) {
        let w: CGFloat = 300, pad: CGFloat = 10
        let n = narrator.settings
        let h: CGFloat = 2 * pad + 26 + 18 + 4 * 22 + 18 + 24 + 24 + 30
        let panel = NSRect(x: right - w, y: top - h, width: w, height: h)
        narratorPanelRect = panel
        NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.11, alpha: 0.9).setFill()
        NSBezierPath(roundedRect: panel, xRadius: 8, yRadius: 8).fill()
        NSColor(calibratedRed: 0.5, green: 0.75, blue: 1, alpha: 0.6).setStroke()
        NSBezierPath(roundedRect: panel.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8).stroke()
        let L = panel.minX + pad, inner = w - 2 * pad
        let gray = NSColor(calibratedWhite: 0.6, alpha: 1)
        var y = top - pad

        y -= 26
        text("🗣 Narrator", L, y + 5, size: 13, bold: true)
        button(n.on ? "Włączony" : "Wyłączony", NSRect(x: L + inner - 150, y: y + 3, width: 80, height: 20), selected: n.on, .narratorToggle)
        button("Zamknij", NSRect(x: L + inner - 64, y: y + 3, width: 64, height: 20), .narratorPanel)

        y -= 18
        text("O CZYM MÓWI", L, y + 3, size: 10, bold: true, color: gray)
        for k in Narr.allCases {
            y -= 22
            let on = n.kinds.contains(k)
            button((on ? "☑︎ " : "☐ ") + k.label, NSRect(x: L, y: y + 2, width: inner, height: 19), selected: on, .narrKind(k))
        }
        y -= 18
        text("GŁOS", L, y + 3, size: 10, bold: true, color: gray)
        y -= 24
        text("Tempo \(String(format: "%.1f", n.rate))×", L, y + 5, size: 11)
        button("−", NSRect(x: L + 96, y: y + 3, width: 22, height: 19), .narrRate(-0.1))
        button("+", NSRect(x: L + 122, y: y + 3, width: 22, height: 19), .narrRate(0.1))
        text("Głośność \(Int((n.volume * 100).rounded()))%", L + 156, y + 5, size: 11)
        y -= 24
        button("−", NSRect(x: L + inner - 48, y: y + 27, width: 22, height: 19), .narrVolume(-0.1))
        button("+", NSRect(x: L + inner - 22, y: y + 27, width: 22, height: 19), .narrVolume(0.1))
        button("▶︎ Sprawdź głos", NSRect(x: L, y: y + 2, width: 120, height: 20), .narrTest)
        text(speaker.hasPolishVoice ? "Głos polski systemu" : "Brak polskiego głosu", L + 128, y + 5, size: 10, color: gray)
        y -= 30
        let hint = speaker.hasPolishVoice
            ? "Przy dużej prędkości czasu narrator pomija katastrofy."
            : "Dodaj głos: Ustawienia systemowe → Dostępność → Treść mówiona."
        text(hint, L, y + 10, size: 10, color: gray)
    }

    /// Pokazuje front wybranej wojny (przybliża mapę między stronami).
    func focusWar(_ i: Int) {
        guard i >= 0 && i < world.wars.count, let (a, b) = world.frontTarget(world.wars[i]) else { NSSound.beep(); return }
        let T = CGFloat(Renderer.T)
        zoom = max(zoom, 3)
        cam = CGPoint(x: CGFloat(a.x + b.x) / 2 * T + T / 2, y: CGFloat(a.y + b.y) / 2 * T + T / 2)
        clampCam()
    }
}
