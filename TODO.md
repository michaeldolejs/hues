# Hues — požadavky a plán

Průběžný seznam toho, co v appce chci mít. Hotové věci se odškrtávají, nové se přidávají dolů.

## Verze

Obě nainstalované v `/Applications`, build vzniká v `build/` přes `zsh build-app.sh` (staví obě naráz).

### Hues 1.0 — „easy" verze (bez pomalého indexování)
- [x] Výběr složky na Dropboxu, jen čtení — nic se nepřesouvá ani nemění
- [x] Indexace obrázků + videí (náhled = první frame), dominantní barvy, lokální cache mimo složku
- [x] Grid s náhledy + filtr podle barevných koleček (Eagle-style), práh 20 %, řazeno podle podílu barvy
- [x] Filtr libovolnou barvou — color picker + hex pole, řazení dle podobnosti (Lab/deltaE)
- [x] Řazení: Date Added, Date Modified, Size, Color (duha)
- [x] Quick Look mezerníkem, šipky jako ve Finderu (i s otevřeným náhledem), dvojklik otevře
- [x] Pravý klik: Open, Copy, Copy Path, Rename, Move to Trash, Reveal in Finder
- [x] Cmd+Backspace do koše, drag & drop ven z appky
- [x] Taby s různými složkami, pamatují se přes restart, pinch-to-zoom
- [x] Automatická detekce nových souborů, průběžné ukládání indexu
- [x] Ikonka v neonové žlutozelené (#D6F221)

### Hues 1.1 — vše z 1.0 plus
- [x] Filtry: obrázky/videa, orientace, barevné/černobílé (bez dalšího indexování)
- [x] Vision filtry: Text-heavy / Little text, s lidmi / bez lidí (vyžaduje OCR indexaci na pozadí — pomalé, desítky minut na celou knihovnu, jednorázově)
- [x] OCR fulltextové hledání v toolbaru (názvy souborů + text v obrázcích)

## Backlog

- [ ] Doladit hranice barevných košů podle reálné knihovny (až Michael projde výsledky)
- [ ] Doladit práh Text-heavy (teď ≥ 10 % plochy textu, Little text < 2 %)
- [ ] Kategorie (Typography / UI / 3D / Pattern / Photography…) přes lokální CLIP model — PROVĚŘENO, PROVEDITELNÉ, zatím odloženo. Zjištění: Apple oficiálně vydal MobileCLIP pro CoreML, model (~120 MB) už je stažený v `~/Library/Application Support/Hues/models/`. Znamenalo by to další indexovací průchod (podobně pomalý jako OCR) + ~půl dne práce (CLIP tokenizer ve Swiftu, CoreML inference, UI chipy). Rozhodnutí: až bude jasné, že to za to stojí.

## Poznámky

- GitHub: https://github.com/michaeldolejs/hues-colour-filtering-app (private)

- Index + náhledy: `~/Library/Application Support/Hues/` (index per složka)
- Ladění barev: `Sources/Hues/ColorAnalyzer.swift` → `classify()`, test: `./.build/release/Hues --analyze <soubor>`
- Práh barevných koleček: `LibraryModel.filterThreshold` (0.20 = 20 % plochy)
- Tolerance barevného filtru: `LibraryModel.customColorTolerance` (deltaE, default 25)
- „Date Added" u souborů hromadně syncnutých Dropboxem 22. 5. 2026 = datum syncu, ne původního uložení — u starých věcí je vypovídající spíš Date Modified. Nové soubory už mají datum přidání správně.
- Appky nespouštět z Dropbox složky (file provider je blokuje) — proto instalace do /Applications
