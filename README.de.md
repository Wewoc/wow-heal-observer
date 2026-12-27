# HealObserver

*[English version](README.md)*

Ein kleines Addon für **WoW Forever**, mit dem du deinen Heiler im Blick behältst. Wähle ihn als Fokusziel (`/focus`), und ein Fenster zeigt sein Mana, meldet, wenn er trinkt, und warnt, wenn er angegriffen wird. Gedacht für Tanks, nützlich für alle, die auf das Mana eines Mitspielers warten.

## Funktionen

- **Manabalken** des Fokusziels, auf Wunsch mit Prozentwert.
- **Farbschwellen:** blau, gelb unter 50 %, rot unter 25 %. Beide Werte sind einstellbar.
- **Trink-Hinweis:** blauer Rahmen, Tasse und Ton, während das Fokusziel trinkt.
- **Aggro-Warnung:** rot blinkender Rahmen und Ton, beides einzeln abschaltbar.
- **Dein Aufbau:** Fenster ziehen, unten rechts die Größe ändern, mit dem Schloss fixieren.
- Das Fenster erscheint nur, wenn du ein Fokusziel hast.
- Deutsch und Englisch.

## Installation

Den Ordner `HealObserver` nach `World of Warcraft/_forever_/Interface/AddOns/` kopieren und das Spiel neu starten.

## Bedienung

| Was | Wie |
|---|---|
| Spieler beobachten | anwählen und `/focus` eingeben |
| Beobachtung beenden | `/clearfocus` |
| Optionen | `/ho`, `/healobserver` oder das Zahnrad |
| Fenster fixieren oder lösen | Schloss oben rechts |

## Was das Spiel nicht erlaubt

WoW Forever verbirgt viele Kampfwerte vor Addons („secret values“). HealObserver kann sie anzeigen, aber nicht auswerten. Deshalb:

- **Kein Ton bei den Manaschwellen.** Der Balken wechselt die Farbe, das Addon erfährt den Wert aber nie.
- **Kein Tracking von Manatränken und ihrer Abklingzeit.**
- **Trinken wird nur erkannt, während du nicht im Kampf bist.**
- **Echte Aggro ist nur in einem Kampf bekannt, an dem du beteiligt bist.** Außerhalb bedeutet die Warnung „das Fokusziel nimmt Schaden“ und bleibt 5 Sekunden nach dem letzten Treffer stehen. Auch Sturzschaden oder ein Schaden über Zeit lösen sie aus.

## Stand

Auf WoW Forever im Spiel ausprobiert: Fenster, Manabalken, Prozentwert, Farben, Trink-Hinweis, Ziehen, Größe, Fixieren, Optionen und die Aggro-Warnung im Kampf.

Noch nicht ausprobiert: die Warnung außerhalb des eigenen Kampfs, die zwei getrennten Aggro-Häkchen, Rot unter 25 %, Dungeons und herbeigezaubertes Wasser. Andere Spielversionen werden nicht unterstützt.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE). Kein Produkt von Blizzard Entertainment und nicht von Blizzard unterstützt.
