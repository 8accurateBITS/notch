# Notch

Eine kleine macOS-App, die eine **MacBook-Air-13"-Notch vortäuscht**: eine schwarze
Notch-Form oben mittig am Bildschirm, mit abgerundeten unteren Ecken — auch auf
Macs ganz ohne echte Notch. Die Menüleiste fließt optisch um die Notch herum:
konkave Übergänge an ihrer Unterkante und eine auslaufende Verlängerung in
Menüleisten-Farbe (Hell/Dunkel passend) links und rechts der Notch.

Die App läuft als Hintergrund-/Menüleisten-App **ohne Dock-Icon**. Die Notch bleibt
immer sichtbar: über allen Fenstern, auf allen Spaces und auch in Vollbild-Apps.
Über das kleine Notch-Symbol rechts in der Menüleiste lässt sie sich ausblenden,
nach Updates suchen oder beenden.

## Installation

1. Im [neuesten Release](../../releases/latest) die passende DMG laden:
   - **`Notch.dmg`** — normale Version
   - **`Notch-DEV.dmg`** — DEV-Version
2. DMG öffnen und **Notch.app** in den Ordner **Programme** ziehen.
3. Erster Start: **Rechtsklick auf Notch.app → Öffnen** und bestätigen.
   (Die App ist ad-hoc signiert, aber nicht notarisiert. Meldet macOS trotzdem
   „beschädigt“, im Terminal ausführen:
   `xattr -dr com.apple.quarantine "/Applications/Notch.app"`)

Nur **Apple Silicon** (M-Chip), macOS 12 oder neuer. Keine Intel-Version.

Erfolgreich, wenn: oben mittig eine schwarze Notch zu sehen ist, kein Notch-Icon
im Dock auftaucht und rechts in der Menüleiste ein kleines Notch-Symbol erscheint.

## Zwei Versionen: DEV und normal

Beide Versionen sind dieselbe App und unterscheiden sich nur darin, **wann sie
nach Updates suchen**:

| Version | Update-Suche |
|---|---|
| Normal (`Notch.dmg`) | Nur beim **ersten Start des Tages** |
| DEV (`Notch-DEV.dmg`) | Bei **jedem Start** |

Über das Menüleisten-Symbol geht „Nach Updates suchen“ jederzeit manuell.
Beide Versionen installieren sich nur ihre eigene Variante als Update.

## Automatische Updates (OTA)

Die App prüft die GitHub-Releases dieses Repos. Gibt es eine neuere Version,
lädt sie die DMG herunter, ersetzt sich selbst und startet neu — **ohne
Bestätigungsdialog**. Kopplung gibt es keine, Einstellungen bleiben erhalten
(die normale Version merkt sich nur das Datum der letzten Update-Suche).

Jeder Push auf `main` baut per GitHub Actions beide DMGs auf einem
macOS-Runner und veröffentlicht ein neues Release (`v1.0.<Buildnummer>`),
das die App dann findet.

## Grenzen von macOS — ehrlich gesagt

- Die Notch ist ein **visuelles Overlay** auf höchstem Fensterlevel, keine
  echte Hardware-Notch. Programme und Fenster werden nicht wirklich
  „umgeleitet“: macOS erlaubt es normalen Apps nicht, Fenster anderer
  Programme automatisch um eine Notch herum zu legen. Dafür bräuchte es
  Accessibility-Berechtigungen und private APIs.
- Die Notch ist **klick-durchlässig**: Klicks gehen durch sie hindurch, auch
  auf Menüleisten-Einträge, die hinter ihr versteckt sind. Sie verdeckt also
  nur die Sicht, blockiert aber nichts.
- Menüleisten-Symbole und App-Menüs, die unter der Notch liegen, sind
  verdeckt — genau wie bei der echten Notch. Bei sehr vielen Menüleisten-
  Symbolen kann das echte Menü darunter verschwinden. Die App kann
  Menüeinträge anderer Programme nicht verschieben; das „Herumfließen“
  der Menüleiste ist rein optisch (Übergänge und Farbverlauf), keine
  echte Umleitung. Die Notch ist dafür etwas schmaler als vorher, damit
  möglichst wenig Menüleiste verdeckt wird.
- Bei mehreren Displays erscheint die Notch auf dem Hauptdisplay
  (dem mit der Menüleiste). Hat das Display eine echte Notch, übernimmt die
  App deren Größe.
- In Vollbild-Apps bleibt die Notch sichtbar, weil sie über dem Vollbild
  liegt. Wer das nicht will, blendet sie über das Menüleisten-Symbol aus.

## Selbst bauen

Auf einem Mac mit Xcode Command Line Tools:

```bash
bash scripts/build.sh 1.0.1 stable   # -> dist/Notch.dmg
bash scripts/build.sh 1.0.1 dev      # -> dist/Notch-DEV.dmg
```

Der Quellcode ist eine einzige Swift-Datei: `Sources/Notch/main.swift`.
