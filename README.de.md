# HealObserver

*[English version](README.md)*

Ein kleines Addon für **WoW Forever** und **Retail**, mit dem du deinen Heiler im Blick behältst. Wähle ihn als Fokusziel (`/focus`) oder in deiner Gruppe (`/ho watch`), und ein Fenster zeigt sein Mana, meldet, wenn er trinkt, und warnt, wenn er angegriffen wird. Gedacht für Tanks, nützlich für alle, die auf das Mana eines Mitspielers warten.

## Funktionen

- **Manabalken** des beobachteten Spielers, auf Wunsch mit Prozentwert.
- **Farbschwellen:** blau, gelb unter 50 %, rot unter 25 %. Beide Werte sind einstellbar, jede Farbe ist abschaltbar.
- **Blinken:** auf Wunsch blinkt unter der roten Schwelle ein blauer Rahmen (anfangs aus).
- **Trink-Hinweis:** blauer Rahmen, Tasse und Ton, während das Fokusziel trinkt.
- **Aggro-Warnung:** rot blinkender Rahmen und Ton, beides einzeln abschaltbar.
- **Dein Aufbau:** Fenster ziehen, unten rechts die Größe ändern, mit dem Schloss fixieren.
- Das Fenster erscheint nur, wenn es jemanden zu beobachten gibt.
- Eine Seite unter *Optionen > Addons* erklärt die Befehle.
- Deutsch und Englisch.

## Installation

Den Ordner `HealObserver` nach `World of Warcraft/_forever_/Interface/AddOns/` (Retail: `_retail_`) kopieren und das Spiel neu starten.

## Bedienung

| Was | Wie |
|---|---|
| Spieler beobachten | anwählen und `/focus` eingeben |
| Fokus aufheben | `/clearfocus` |
| Gruppenmitglied ohne Fokus beobachten | anwählen und `/ho watch` eingeben |
| Diese Auswahl beenden | `/ho watch` ohne Ziel |
| Optionen | `/ho`, `/healobserver` oder das Zahnrad |
| Fenster fixieren oder lösen | Schloss oben rechts |

## Was das Spiel nicht erlaubt

Das Spiel (Forever und Retail) verbirgt viele Kampfwerte vor Addons („secret values“). HealObserver kann sie anzeigen, aber nicht auswerten. Deshalb:

- **Kein Ton bei den Manaschwellen.** Der Balken wechselt die Farbe und kann blinken, das Addon erfährt den Wert aber nie.
- **Kein Tracking von Manatränken und ihrer Abklingzeit.**
- **Trinken wird nur erkannt, während du nicht im Kampf bist.**
- **Echte Aggro ist nur in einem Kampf bekannt, an dem du beteiligt bist.** Außerhalb bedeutet die Warnung „das Fokusziel nimmt Schaden“ und bleibt 5 Sekunden nach dem letzten Treffer stehen. Auch Sturzschaden oder ein Schaden über Zeit lösen sie aus.

`/ho watch` findet nur Spieler deiner eigenen 5er-Gruppe.

## Stand

Auf WoW Forever im Spiel ausprobiert, auch in einem Dungeon: Fenster, Manabalken, Prozentwert, alle drei Farben, Trink-Hinweis (auch mit herbeigezaubertem Wasser), Ziehen, Größe, Fixieren, Optionen, beide Aggro-Häkchen und die Aggro-Warnung im und außerhalb des eigenen Kampfs. Neu in 0.2.0: die abschaltbaren Schwellen, das Blinken und `/ho watch` sind außerhalb von Dungeons ausprobiert; `/ho watch` im Dungeon und der Trink-Hinweis bei einem so gewählten Spieler sind noch nicht getestet. Auf Retail 12.1.7 wurde Version 0.2.0 im Spiel ausprobiert und lief ohne Probleme. Andere Spielversionen werden nicht unterstützt.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE). Kein Produkt von Blizzard Entertainment und nicht von Blizzard unterstützt.
