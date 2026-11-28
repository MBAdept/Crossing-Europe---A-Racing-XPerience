## 17. Gesamtabstimmung im Spiel (Paket AU-E)

Vertrag Welle 7 (AU-E), D29, A-36. Alle Zahlen gemessen – im **echten Rennbaum** (`scenes/race/race.tscn` mit
Rennsitzung, Verkehr, Polizei, Feed), aufgenommen mit **Movie Maker**, bei Standardreglern (Gesamt 0,8, Effekte 1,0,
Musik 0,7). **Gehört hat es hier niemand.**

### 17.1 Die Prüfung `tests/race/check_audio_modern.gd`

- **Movie Maker statt Echtzeit**: Movie Maker mischt den Ton im Hauptthread, genau `mix_rate / fps` Frames je Bild
  (48 kHz, 800 Frames bei 60 Bildern/s). Zwei Läufe ergeben dieselben Abtastwerte (gemessen: größte Abweichung 0) –
  die Prüfung ist exakt, nicht statistisch, und hängt nicht von der Last der Maschine ab (anders als
  `capture_mix.gd`).
- **Nicht ohne Bildschirm**: Godot 4.7.2 bricht Movie Maker mit dem headless-Anzeigeserver ab (`.wav` hat keinen
  Writer, `.avi` stürzt ab). Die Prüfung läuft unter Xvfb mit OpenGL – als Gruppe `audio` von
  `tools/run_render_checks.sh` (Kopfzeile `## render-check-godot:` mit `--write-movie {tmp}/….avi`).
- **Arcade-Bild, Modern-Klang** (`--graphics=arcade --sound=modern --audio-sync`): Der Klang liest den Renderer nicht
  (Regel 4); das billige Bild treibt ihn. Mit dem Modern-Renderer kostet ein Bild unter llvmpipe 380 ms statt 68 ms;
  die Fahrt startet dort nur später (die Vorbereitung hält die Simulation an), der Klang ist derselbe.
- **Aufnahmepunkte**: `AudioEffectCapture` am Ende von `Master` – vor der Gesamtlautstärke, die die Auswertung
  dazurechnet; sie ist eine reine Verstärkung hinter allen Begrenzern, das Signal davor ist also der Fall
  „Gesamtlautstärke 1,0“ –, auf `MMusic` vor und hinter dem Fader (Ducking als Klang gemessen, nicht als Reglerwert),
  am Ende von `MWorld` (Verkehr allein), `MEnv` und `MCar`, vor und hinter dem Begrenzer auf `MMaster`.
- **Jedes Szenario mit frischem Profil**: Das Profil trägt Zufallszustände von Etappe zu Etappe (Motorvarianten und
  langsame Modulation, Drift der Fahrbahnschleifen, Böen, Rufe). Ohne Neuaufbau hing ein Ergebnis von den Szenarien
  davor ab (Abschnitt 17.3); jetzt gibt `--only` genau das, was der ganze Lauf gibt.
- **Messwerkzeug** `tests/race/audio_meter.gd`: BS.1770 (K-Gewichtung als zwei Biquads aus den analogen Prototypen),
  True Peak (4-fach, dasselbe Kaiser-Sinc wie `qc_lib.py`), Goertzel-Spektren auf logarithmischer Achse und ihr
  Frequenzverhältnis, Schroeder-Abklingkurve, Hochpass 4. Ordnung. Gegen `qc_lib.py` an derselben Aufnahme: integriert,
  Kurzzeit höchstens und Median auf 0,001 dB gleich. Unit-Test `test_audio_meter.gd` mit Bezugswerten aus `qc_lib`.
- **Keine Blitzer**: Die Szenarien nehmen die Radare aus dem Plan der Etappe (danach zurück). Eine Testfahrt mit
  150 km/h löste sonst eine Jagd aus, und das Martinshorn lag mittig in jeder Messung (gefunden an einem
  480/640-Hz-Ton im Verkehrsbus, der nach der Vorbeifahrt blieb). Der schlimmste Fall startet seine Jagd selbst.

```
xvfb-run -a -s "-screen 0 640x360x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy \
    --resolution 320x180 --fixed-fps 60 --write-movie /tmp/x.avi -s res://tests/race/check_audio_modern.gd -- \
    --graphics=arcade --sound=modern --audio-sync [--only=vollgas,…] [--cars=kompakt,…] [--out=/abs/ordner]
tools/run_render_checks.sh audio
```

### 17.2 Ergebnisse

Ein Lauf aller Szenarien (11, etwa 15 min auf dieser Maschine):

| Szenario | gemessen | Plan / Grenze |
|---|---|---|
| Vollgas durch die Gänge, 16 s ab dem Stand (Asphalt) | Kompakt −15,5 · Kombi −16,3 · Limousine −16,7 · Sportwagen −15,6 · Gran Turismo −15,8 LUFS | −16 ± 1,5 |
| … danach 6 s Höchsttempo | −14,7 · −14,1 · −15,1 · −14,5 · −14,5 LUFS (230–270 km/h) | −15 ± 1 (AU-R) |
| … Leerlauf vorher | −23,7 · −22,9 · −22,8 · −22,5 · −23,0 LUFS | ≈ −24 |
| kleiner Lautsprecher (Hochpass 4. Ordnung, 180 Hz) | Vollgas −1,5 · −2,0 · −0,3 · −0,1 · −0,2 dB; Leerlauf −31,4 · −24,2 · −31,5 · −26,9 · −30,2 LUFS | höchstens −6 dB; Leerlauf ≥ −40 |
| Ducking (Gran Turismo, Rennmusik) | unter Vollgas −4,5 dB; im Stand 0,0; 1,5 s nach dem Halt 0,0 dB; Musik −24,2 LUFS unter der Mischung −15,7 (8,5 dB) | ≥ 3 dB, zurück auf ≤ 1 dB, ≥ 5 dB darunter (Plan 8) |
| Vorbeifahrt links / rechts (150 gegen 105 km/h) | Seite des Autos vorher 10,9 dB, nachher 5,6 dB lauter; Tonhöhe nachher/vorher 0,870 (−2,4 Halbtöne; das Modell rechnet 0,866 mit dem verdoppelten Doppler `audio.traffic_doppler` = 2) | ≥ 3 dB; 0,80–0,97 |
| Tunnelhall (Rauschstoß, Auto stumm) | Elbtunnel T20 1,61 s; freie Strecke 0,07 s | 0,8–3,5 s; ≤ 0,5 s |
| Tunnel-Lautheit (120 km/h ins Gotthard-Portal) | +3,3 dB; Raum über dem Auto je Sekunde +2,2 … +3,9 dB | +1 … +4 dB; Spanne ≤ 3 dB |
| schlimmster Fall (Gotthard: Gran Turismo 230 km/h, zwei Lkw daneben, Polizei 12 m hinten mit Martinshorn, Rennmusik, Aufprall auf einen Lkw, Tunnelwand, zweiter Aufprall) | True Peak −1,90 dBTP bei Gesamtlautstärke 1,0, −3,84 dBTP bei 0,8; kein Abtastwert auf Vollaussteuerung; −13,1 LUFS; Begrenzer höchstens 2,0 dB, 4 % der Zeit über 1 dB | ≤ −0,5 dBTP |

Höchsttempo auf Beton (Kiel – Hamburg ab km 25) liegt 0,7–1,5 dB höher (−14,0 … −13,1 LUFS) – so gewollt
(AU-C1: Beton ist lauter). Die Prüfung misst auf Asphalt, dem Bezug des Plans. Der Kombi streift bei 235 km/h kurz die
Rüttellinie (Feed `rumble`), daher sein knapper Wert.

### 17.3 Tunnel

Vorher (Werte von AU-C2) machte der Tunnel die ganze Mischung bei 120 km/h **5,3 dB** lauter; im schlimmsten Fall
arbeitete der Begrenzer fast durchgehend. Zerlegt mit Konfigurations-Überschreibungen derselben Fahrt: frühe
Reflexionen 2,5 dB, Hall 1,1 dB, Fahrbahn und Lüfter 1,0 dB (Tunnel ganz trocken: +1,0 dB).

Beim Nachmessen zeigte sich ein zweiter Fehler: Dieselbe Fahrt in den Tunnel kam je nach den Szenarien davor auf
+2,2, +3,7 oder +7,3 dB. Das Auto (`MCar`) war jedes Mal gleich laut, im 6. Gang, mit 2 792/min und gleicher Last;
die Effekte auf `MEnv` hatten Parameter für Parameter dieselben Werte. Der Gewinn von `MEnv` über das Auto schwankte
aber schon innerhalb einer Fahrt von Sekunde zu Sekunde zwischen +1,0 und +7,3 dB, fast nur im Band 125–250 Hz.
Ursache: Die Kammfilter des Halls (Freeverb) haben schmale Resonanzen, und die tiefen Motorordnungen wandern mit der
langsamen Modulation des Motors über sie – mal liegt eine Ordnung auf einer Resonanz, mal nicht. Hörbar wäre das als
Wummern, das im Tunnel kommt und geht. Die Vorgeschichte bestimmt nur, wo die Modulation gerade steht.

| Tunnel-Voreinstellung | Taps | Hall: Raum / Anteil / Hochpass | Mischung im Tunnel | Raum über dem Auto je s | T20 |
|---|---|---|---|---|---|
| AU-C2 | −7 dB | 0,86 / 0,30 / 0,03 | +5,3 dB | – | 1,89 s |
| leiser | −10 dB | 0,86 / 0,22 / 0,03 | +3,7 dB (+2,2 … +7,3 je nach Vorgeschichte) | +1,0 … +7,3 dB | 1,59 s |
| ohne Rückkopplung des Predelay | −10 dB | dasselbe, `pre_fb` 0 | +3,6 dB | +1,1 … +8,2 dB | – |
| Hochpass vor dem Hall | −10 dB | 0,86 / 0,22 / 0,25 | +3,5 dB (nach fünf anderen Fahrten +3,5) | +2,2 … +3,8 dB | 0,97 s |
| **jetzt** | −10 dB | **0,96 / 0,22 / 0,25** | **+3,3 dB** | **+2,2 … +3,9 dB** | **1,61 s** |

Der Hochpass nimmt dem Hall die tiefen Ordnungen; der tiefe Teil des Nachhalls fehlt dann, die Hallzeit fiel auf
1,0 s. Der größere Raum gibt sie zurück, ohne dass das Pumpen wiederkommt. Der Tunnel ist weiter deutlich zu hören
(frühe Reflexionen, 1,6 s Nachhall, Lüfter), aber nicht mehr lauter als nötig: Bei 120 km/h greift der Begrenzer
höchstens um 0,7 dB.

Die Prüfung sichert beides: `tunnel_lautheit` (Mischung +1 … +4 dB, Raum über dem Auto in jeder Sekunde höchstens
3 dB Spanne) und `tunnelhall` (T20 0,8–3,5 s).

### 17.4 Ein ganzes Rennen je Profil

RENNEN_TEXT

### 17.5 Attract-Modus

`check_attract.gd` las mit dem Profil Modern den Arcade-Player, der dann schweigt, und bestand, ohne die Musik je zu
hören: Die Titelmusik spielt mit Modern der `MusicDirector` auf `MMusic`. Jetzt verfolgt die Prüfung den
`MusicDirector` (läuft durchgehend, keine Sprünge zurück außer an der Schleifennaht) und prüft im Demo zusätzlich:
`MSfx` stumm, `MMusic` spielt.

### 17.6 Fallen (gemessen, Godot 4.7.2)

1. **Movie Maker ohne Bildschirm** bricht ab (oben).
2. **Movie Maker mischt mit 48 kHz** (`editor/movie_writer/mix_rate`), nicht mit der Mischrate des Projekts; die
   Prüfung rechnet mit `AudioServer.get_mix_rate()`.
3. **Die Kilometer der Etappenpläne sind gestaucht**: 1 m in der Welt sind 10 m im Plan (die Kamera 9 m hinter dem
   Auto liegt 0,09 Plan-km zurück). Der Elbtunnel (3,3 km) ist bei 230 km/h nach 5 s durchfahren; der schlimmste Fall
   liegt deshalb im Gotthard-Straßentunnel (16,9 km).
4. **Doppler im Spektrum**: 0,17-s-Fenster folgten dem Zündmuster der Schleife, nicht der Tonhöhe (einmal 1,09
   statt 0,87); 0,5-s-Fenster lösen die tiefen Ordnungen um 60 Hz auf.
5. **Freeverb und tonale Quellen**: Die Kammfilter von `AudioEffectReverb` haben schmale Resonanzen; ein Motorton,
   der langsam über sie wandert, wird sekundenweise um mehrere dB mehr oder weniger verstärkt (17.3).
6. **Ein laufendes Bash-Skript nicht ändern**: Bash liest es stückweise (so geschehen mit `run_render_checks.sh`
   während der Tore von AU-C2 – der Lauf brach nach der letzten Datei mit einem Syntaxfehler ab).

### 17.7 Offene Punkte

OFFEN_TEXT
