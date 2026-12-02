# SpellRankUp

Ein kleines Addon für **WoW Forever**, das deine Aktionsleisten immer auf dem höchsten Zauberrang hält.

*Keeps your action bars on the highest spell rank in WoW Forever. Chat messages are in German for now.*

## So funktioniert es

- **Neuer Rang gelernt:** Jeder Platz mit einem niedrigeren Rang desselben Zaubers bekommt den neuen Rang. Deine Anordnung bleibt, wie sie ist.
- **Ganz neuer Zauber gelernt:** Liegt er noch nirgends, kommt er auf den ersten freien Platz, die Hauptleiste zuerst. Passive Fähigkeiten nicht.
- **Beim Einloggen** werden alte Ränge auf allen Leisten einmal angehoben, auch auf den Leisten 6 bis 8.
- **Im Kampf** dürfen Aktionsleisten nicht verändert werden. SpellRankUp wartet dann bis zum Kampfende.
- **Haltungen und Gestalten** (Krieger, Druide, Schurke) werden berücksichtigt.

## Befehle

| Befehl | Wirkung |
|---|---|
| `/sru jetzt` | Leisten sofort prüfen |
| `/sru wo <Zaubername>` | zeigt, auf welcher Leiste und welchem Platz ein Zauber liegt |
| `/sru umziehen` | holt Zauber von der versteckten Hauptleiste auf die sichtbare (Krieger, Druide) |
| `/sru raenge` | alte Ränge ersetzen an/aus |
| `/sru neue` | neue Zauber auf freie Plätze an/aus |
| `/sru` | Befehlsübersicht |

## Gut zu wissen

- Zauber in Makros werden nicht angefasst. Findet `/sru wo` einen Zauber nicht, liegt er vielleicht in einem Makro.
- Ist keine Leiste mehr frei, meldet SpellRankUp das im Chat.

## Installation

Den Ordner `SpellRankUp` nach `World of Warcraft\_forever_\Interface\AddOns\` kopieren und das Spiel neu starten.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE).
