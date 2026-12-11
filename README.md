# OBS Szenen-Zoom

**Zoomen, Drehen, Verschieben, Verzerren und perspektivisches Kippen von Szenen und Quellen in OBS Studio – animiert, per Hotkey und Stream Deck.**

> 🇬🇧 *Lua script for OBS Studio: animated zoom, rotation, position, stretch and 3D perspective tilt for up to 5 scenes with 8 presets each. Every preset has its own hotkey, so it works with an Elgato Stream Deck. Includes a rounded-corner / circle mask with border (via the obs-shaderfilter plugin). The user interface is in German.*

---

## Funktionen

- **5 Ziele** (Szene + Quelle darin), je **8 Presets**
- Jedes Preset setzt **gleichzeitig**:
  - Zoom
  - Drehung
  - Verschiebung (X/Y)
  - Verzerren (Breite/Höhe in %) und Spiegeln
  - Perspektive (3D-Kippen oben/unten und links/rechts, Perspektive-Stärke)
- **Weiche Animation** mit einstellbarer Dauer und Bewegungsart (weich, abbremsen, linear)
- **Ansicht per Klick übernehmen:** Quelle in OBS mit der Maus einrichten und auf „📍 Aktuelle Ansicht übernehmen“ klicken
- **Umschalten:** Dieselbe Taste noch einmal drücken setzt die Ansicht zurück (abschaltbar)
- **Maske:** Rechteck mit abgerundeten Ecken oder Kreis/Ellipse, weiche Kante, Rahmen mit Farbe. Ersetzt zum Beispiel einen „Advanced Mask“-Filter für die Webcam. Die Maske kippt bei der Perspektive mit.
- **Hotkeys für alles:**
  - 40 feste Preset-Hotkeys (Ziel 1–5 × Preset 1–8)
  - Zurücksetzen pro Ziel
  - Presets für die gerade laufende Szene
  - Einzelschritte: Zoom +/-, Drehen, Verschieben, Kippen

## Voraussetzungen

- **OBS Studio** 28 oder neuer (Windows, macOS, Linux)
- Für **Perspektive und Maske**: das Plugin **[Shader Filter (obs-shaderfilter)](https://github.com/exeldro/obs-shaderfilter)** von Exeldro.
  Zoom, Drehen, Verschieben und Verzerren funktionieren auch ohne dieses Plugin.

## Installation

1. `obs-szenen-zoom.lua` herunterladen.
2. In OBS: **Werkzeuge → Skripte → „+“** und die Datei auswählen.
3. Optional das Plugin *Shader Filter* installieren und OBS neu starten.

## Einrichtung

1. **Ziel wählen:** Im Skriptfenster unter „Ziel bearbeiten“ ein Ziel (1–5) auswählen. Dann die **Szene** eintragen und die **Quelle** darin, die bewegt werden soll. Das kann eine verschachtelte Szene sein, eine Kamera oder eine Bildschirmaufnahme.
   *Tipp:* Wenn du eine komplette Szene zoomen willst, füge sie als Quelle in eine Ausgabe-Szene ein (*Quelle hinzufügen → Szene*).
2. **Presets einstellen:** Werte direkt eintragen. Oder die Quelle in der OBS-Vorschau mit der Maus verschieben, skalieren (mit Shift frei verzerren) und drehen, dann **„📍 Aktuelle Ansicht übernehmen“** klicken. Mit **„▶ testen“** probierst du das Preset sofort aus.
3. **Maske / Perspektive:** Beim Ziel auf **„Effekt-Filter (Perspektive + Maske) an Quelle anlegen“** klicken. Danach mit Rechtsklick auf die Quelle → *Filter* → **„Szenen-Zoom Effekt“** öffnen und Maske, Eckenradius und Rahmen mit Live-Vorschau einstellen.

> **Hinweis:** Das Skript stellt die Ausrichtung der Quelle auf „Mitte“ und schaltet die Begrenzungsbox aus, damit Zoom und Drehung um die Bildmitte laufen. Zoom 1,0 bedeutet: Die Quelle füllt die Leinwand genau aus.

## Hotkeys und Stream Deck

Unter **Einstellungen → Hotkeys** nach „Szenen-Zoom“ suchen:

| Hotkey | Wirkung |
|---|---|
| `Szenen-Zoom: Ziel X – Preset Y` | Preset Y von Ziel X, egal welche Szene gerade läuft |
| `Szenen-Zoom: Ziel X – Zurücksetzen` | Ziel X auf normal zurücksetzen |
| `Szenen-Zoom: Preset Y (laufende Szene)` | Preset Y für das Ziel der aktuell laufenden Szene |
| `Szenen-Zoom: Zurücksetzen` / `Alle zurücksetzen` | laufende Szene bzw. alle Ziele zurücksetzen |
| `Zoom +/-`, `Drehen`, `Verschieben`, `Perspektive kippen` | Einzelschritte, Schrittweite einstellbar |

**Stream Deck:** Jedem Hotkey eine Tastenkombination geben, zum Beispiel `Strg+Shift+F13`. In der Stream-Deck-Software die Aktion **System → Hotkey** auf eine Taste legen und dieselbe Kombination eintragen. Für viele Presets lohnt sich ein **Ordner pro Ziel**.

## Fehlerbehebung

- **Quelle verschwunden oder nicht mehr greifbar:** Im Skriptfenster auf „Alle Ziele zurücksetzen“ klicken. Alternativ Rechtsklick auf die Quelle → *Transformieren → Transformation zurücksetzen*.
- **Perspektive/Maske ohne Wirkung:** Prüfen, ob das Plugin *Shader Filter* installiert ist. Fehlt es, zeigt das Skriptfenster oben eine Warnung.
- **Meldungen ansehen:** *Werkzeuge → Skripte → Skript-Log*.
- **Update von einer älteren Version:** OBS vor dem Ersetzen der Datei schließen. Ein alter Filter „Perspektive (Szenen-Zoom)“ wird automatisch entfernt.

## Lizenz

[MIT](LICENSE): frei nutzbar, veränderbar und weitergebbar, auch kommerziell. Der Lizenzhinweis muss erhalten bleiben.
