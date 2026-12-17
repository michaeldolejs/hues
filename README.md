![Hues](docs/preview.png)

# Hues

Malá mac appka na barevné procházení inspirační složky (Dropbox) — jako barevný filtr v Eagle, ale nad tvou existující složkou. Jen čte, nic nepřesouvá ani nemění.

## Jak to funguje

- Při prvním spuštění vybereš složku (např. Dropbox `Inspiration`)
- Appka na pozadí projde obrázky a videa, spočítá dominantní barvy a uloží si index + náhledy do `~/Library/Application Support/Hues/` (do tvé složky se nikdy nezapisuje)
- Nahoře barevná kolečka → klik filtruje grid podle barvy
- Vedle nich color picker + hex pole → filtr podle libovolné barvy (řadí dle podobnosti, Lab/deltaE)
- Řazení v toolbaru: datum přidání, datum změny, velikost, barva (duha), poměr stran, formát
- Klik = výběr, šipky = pohyb po gridu jako ve Finderu, mezerník = Quick Look (šipky fungují i s otevřeným náhledem), dvojklik = otevřít, pravý klik = další akce
- Nové soubory ve složce se detekují automaticky (FSEvents), případně tlačítko refresh
- Index se ukládá průběžně — appku lze kdykoli vypnout, práce se neztratí

## Build

Stačí Command Line Tools (bez Xcode):

```
zsh build-app.sh
```

Výsledek: `build/Hues 1.1.app` a `build/Hues 1.0.app` a build je rovnou nainstaluje do `/Applications`. Na druhém Macu stačí jednou dvakrát kliknout na `build/Nainstalovat.command`, dál se Hues aktualizuje sám, když v Dropboxu přibude novější build.

## Ladění barev

Klasifikátor je v `Sources/Hues/ColorAnalyzer.swift` (funkce `classify` — HSV prahy).
Na testování konkrétního souboru:

```
./.build/release/Hues --analyze cesta/k/obrazku.png
```

Vypíše dominantní hex a procenta jednotlivých barevných košů.

## Formáty

Obrázky: JPG, PNG, GIF, WebP, HEIC, TIFF, BMP, AVIF · Videa: MP4, MOV, M4V, WebM (náhled = první frame přes QuickLook). Dropbox online-only soubory se při indexaci automaticky načtou/stáhnou.
