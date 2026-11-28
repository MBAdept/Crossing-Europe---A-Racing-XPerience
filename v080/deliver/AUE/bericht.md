# AU-E – Gesamtabstimmung des Modern-Klangs im Spiel (Bericht der Leitung)

Stand: BERICHT_STAND. Zweig wip-v080-welle6 (origin wip/v080-welle6). Gehört hat es niemand – alles ist gemessen;
das Urteil über den Klang liegt bei dir. Hörproben liegen in diesem Ordner.

## Kurzfassung

- **Eine neue Prüfung im echten Spiel**: `tests/race/check_audio_modern.gd` fährt elf Szenen in der echten
  Rennszene (Rennsitzung, Verkehr, Polizei, Unfälle) und nimmt den Ton mit Movie Maker bildgenau auf. Zwei Läufe
  ergeben dieselben Abtastwerte; jede Zahl unten ist also eine exakte Messung, kein Zufall.
- **Der Pegelplan stimmt im Spiel**: Vollgas, Höchsttempo, Leerlauf, Ducking der Musik, Musik unter dem Auto, die
  Vorbeifahrt links und rechts mit Doppler, der schlimmste Fall (≤ −0,5 dBTP) – alles im Plan (Abschnitt 2).
- **Zwei Fehler gefunden und behoben**, beide im Tunnel:
  1. Der Tunnel machte alles 5,3 dB lauter (jetzt 3,3 dB).
  2. Der Tunnelhall **pumpte**: Die tiefen Motortöne trafen schmale Resonanzen des Halls, der Raum über dem Auto
     schwankte von Sekunde zu Sekunde um bis zu 6 dB – hörbar als Wummern, das kommt und geht. Jetzt gleichmäßig
     (Schwankung 1,7 dB), die Hallzeit bleibt bei 1,6 s.
- **Ein ganzes Rennen je Klangprofil** (Kiel – Nürnberg, Arcade und Modern) aufgenommen und ausgewertet
  (Abschnitt 4).
- **Attract-Modus**: Seine Prüfung hörte mit Modern die Musik gar nicht – jetzt schon.
- Stücke 4 und 5 der Rennmusik gibt es nicht: Laut Vertrag nur, wenn alles andere fertig ist, und der Platz reicht
  dafür nicht (Abschnitt 6).

## 1. Zum Anhören (dieser Ordner)

HOERPROBEN

## 2. Gemessen: der Pegelplan im Spiel

ERGEBNISSE

## 3. Tunnel: leiser und ohne Pumpen

TUNNEL

## 4. Ein ganzes Rennen je Profil

RENNEN

## 5. Unabhängige Prüfung

PRUEFUNG

## 6. Prüfungen und Offenes

TORE

Offen:
- **Hören** – alles oben ist gemessen, nicht gehört. Wenn dir im Tunnel, beim Ducking der Musik oder bei den
  Pegeln von Auto, Verkehr und Umgebung etwas nicht gefällt: Die Werte stehen in der Konfiguration
  (`audio.modern.env`, `duck`, `ambience`, `traffic`).
- **Rennstücke 4 und 5**: nicht gebaut (Vertrag: nur wenn alles andere fertig ist; für zwei weitere Stücke fehlen
  etwa 0,9 MB im Musikbudget). Wenn du mehr Abwechslung im Rennen willst, sag es – dann suche ich Platz oder wir
  nehmen eines.
- **Windows (Wine) mit dem Motor-Thread** prüft QA3.
