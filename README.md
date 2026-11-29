# FilipBox

Sandbox, w którym jesteś bogiem: kształtuj ląd, zasiedlaj świat stworzeniami,
zsyłaj katastrofy i patrz, jak rodzą się (i upadają) cywilizacje.
Natywna gra na macOS napisana w Swift (AppKit), bez zewnętrznych bibliotek.

![FilipBox – cały świat](docs/screenshot.png)

![FilipBox – przybliżenie i sterowany ludzik](docs/screenshot-zoom.png)

**Autor:** Filip · **Strona:** https://dabrowski.in

## Wymagania

- macOS 12 lub nowszy (Apple Silicon lub Intel)
- Narzędzia Swift: wystarczą „Command Line Tools” (`xcode-select --install`) albo Xcode

## Uruchomienie

W Terminalu, w folderze `FilipBox`:

```bash
swift run -c release
```

Pierwsza kompilacja trwa ok. minuty. Tryb `release` jest ważny, bo symulacja działa wtedy płynnie.

### Aplikacja .app (Dock, Launchpad)

```bash
./build_app.sh
open FilipBox.app
```

Możesz przeciągnąć `FilipBox.app` do folderu Programy.

## Jak grać

- Wybierz moc na pasku po prawej i klikaj lub maluj po mapie.
- **Teren:** podnoszenie/obniżanie lądu, woda, piasek, trawa, las, góry, lawa.
- **Życie:** ludzie, elfy, krasnoludy, orkowie, owce, wilki.
  Postaw kilka istot jednej rasy na trawie, a po chwili założą osadę.
  Osady budują domy, rosną, wysyłają osadników, toczą wojny i zawierają pokój.
- **Moce boga:** ogień, piorun, meteoryt, wulkan, trzęsienie ziemi, zaraza,
  błogosławieństwo (leczy i daje żywność), gniew boży (usuwa istoty).
- **Bomby:** zwykła bomba (krater), napalm (morze ognia), bomba kasetowa
  (seria wybuchów), bomba atomowa (ogromny krater z jeziorem). Bomby spadają
  z nieba i wybuchają po chwili od kliknięcia.
- **Prędkość czasu:** przyciski 1×, 10×, 100× albo „Wpisz”, gdzie podajesz
  dowolną wartość od 1 do 500. Przy bardzo dużych światach komputer może nie
  nadążyć, wtedy pasek pokazuje realną prędkość.

- **Sterowanie ludzikiem:** wybierz „Steruj ludzikiem” i kliknij istotę. Ruch: WASD lub strzałki.
  Lewy przycisk myszy to akcja postaci w stronę kursora: cios w istotę (łuk strzela na 7 pól),
  burzenie budynku, ścinanie drzewa albo kopanie (obniża teren, daje kamień lub piasek);
  pochodnia podpala. Przytrzymany przycisk powtarza akcję. F – atak najbliższej istoty,
  G – burzenie / ścinanie obok, Q – mikstura. Puszczenie i zmiana postaci są tylko w panelu
  postaci („Wybierz inną” + kliknięcie istoty, „Najbliższa” albo lista osób obok) oraz
  pod klawiszami Esc (puść) i Tab (najbliższa). W panelu zmienisz też imię i cechy
  (siła, zręczność, wytrzymałość, nieśmiertelność), broń (miecz, topór, młot, łuk, pochodnia),
  zbroję, tarczę i mikstury. Broń i zbroję widać na pikselowej postaci.
- **Zapis świata:** „Zapisz świat” (⌘S) i „Wczytaj” (⌘O) na pasku albo w menu „Świat”.
  Zapis obejmuje cały świat: mapę, istoty z ekwipunkiem, królestwa, osady i kronikę.
  Domyślny folder: `~/Library/Application Support/FilipBox/Zapisy` (pliki `.filipbox`).
- **Wojny:** na mapie widać, kto kogo atakuje: strzałka w kolorze napastnika prowadzi od jego
  osady do najbliższej osady obrońcy (ze skrzyżowanymi mieczami pośrodku), granice z wrogiem
  migają na czerwono, najeźdźcy niosą chorągiew swojego królestwa, a walczący mają nad głową
  czerwone miecze. Na pasku jest lista „Wojny”: kto wypowiedział, komu, od ilu lat i ilu
  poległo po obu stronach. Kliknięcie wojny przybliża mapę na front.
- **Narrator:** przycisk „Narrator” na pasku włącza głos, który ogłasza ważne wydarzenia, np.
  „Królestwo Velania, czerwone, wypowiedziało wojnę królestwu Draor, niebieskiemu”. W „Ustawieniach”
  wybierzesz, o czym mówi (wojny i pokój, nowe i upadłe królestwa, katastrofy, Twoja postać),
  tempo i głośność. Na macOS używa systemowego głosu (polski, np. Zosia, jeśli jest zainstalowany).
- **Nazwy królestw:** kliknij królestwo na liście po prawej albo wybierz
  „Zmień nazwę” i kliknij jego terytorium.
- **Szerokość pędzla:** suwak (1–30) działa na teren, moce i bomby.
- **Dźwięk:** efekty dźwiękowe są generowane w kodzie gry. Przycisk „Dźwięk” na pasku
  (albo klawisz M) wycisza grę, a suwak obok ustawia głośność.

### Skróty

| Klawisz / gest | Działanie |
|---|---|
| Spacja | pauza / start |
| 1 / 2 / 3 / 4 | prędkość 1× / 10× / 100× / 500× |
| S | wpisz własną prędkość (1–500) |
| kółko myszy / dwa palce góra–dół na gładziku | przybliżenie w stronę kursora |
| szczypanie na gładziku | przybliżenie |
| prawy przycisk + przeciąganie, dwa palce w bok, Shift + przewijanie, strzałki | przesuwanie mapy |
| 0 | cała mapa (bez przybliżenia) |
| [ ] lub ⌥ + kółko | szerokość pędzla |
| WASD / strzałki, lewy przycisk, F, G, Q, Tab, Esc | sterowanie ludzikiem: ruch, akcja w stronę kursora, atak, burzenie / ścinanie, mikstura, następna postać, puść |
| N | nowy świat |
| M | dźwięk wł. / wył. |
| ⌘S / ⌘O | zapisz / wczytaj świat |
| ⌘Q | wyjście |

## Pliki

- `World.swift` – świat, generowanie mapy, symulacja istot i cywilizacji, moce
- `Renderer.swift` – rysowanie pikselowej mapy
- `Icon.swift` – ikona aplikacji (pikselowa kula ziemska)
- `GameView.swift` – okno gry, pasek boczny, mysz i klawiatura
- `Tools.swift` – lista mocy boga
- `ToolIcons.swift` – pikselowe ikonki narzędzi
- `Sound.swift` – efekty dźwiękowe (synteza w kodzie)
- `Hero.swift`, `HeroPanel.swift` – ekwipunek, cechy i panel sterowanej postaci
- `Save.swift` – zapis i wczytanie świata
- `About.swift` – dane autora
