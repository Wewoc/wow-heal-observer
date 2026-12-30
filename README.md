# HealObserver

*[Deutsche Version](README.de.md)*

A small addon for **WoW Forever** and **Retail** that keeps your healer in view. Set your healer as focus target (`/focus`) or choose them in your group (`/ho watch`), and a window shows their mana, tells you when they drink and warns you when they are attacked. Made for tanks, useful for anyone who waits for another player's mana.

## Features

- **Mana bar** of the watched player, with an optional percentage.
- **Color thresholds:** blue, yellow below 50 %, red below 25 %. Both values can be changed, each color can be switched off.
- **Blinking:** optionally a blue border blinks below the red threshold (off by default).
- **Drinking hint:** blue frame, cup icon and a sound while the focus target drinks.
- **Aggro warning:** blinking red frame and a sound, each can be switched off.
- **Your layout:** drag the window, resize it at the lower right corner, lock it with the lock button.
- The window only appears while there is someone to watch.
- A page under *Options > AddOns* explains the commands.
- English and German.

## Installation

Copy the folder `HealObserver` into `World of Warcraft/_forever_/Interface/AddOns/` (Retail: `_retail_`) and restart the game.

## Usage

| What | How |
|---|---|
| Watch a player | target them and type `/focus` |
| Stop watching the focus | `/clearfocus` |
| Watch a group member without focus | target them and type `/ho watch` |
| End that choice | `/ho watch` without a target |
| Options | `/ho`, `/healobserver` or the gear button |
| Lock or unlock the window | lock button in the upper right corner |

## What the game does not allow

The game (Forever and Retail) hides many combat values from addons ("secret values"). HealObserver can show them but cannot evaluate them. Therefore:

- **No sound at the mana thresholds.** The bar changes color and can blink, but the addon never learns the value.
- **No tracking of mana potions or their cooldown.**
- **Drinking is only detected while you are not in combat.**
- **Real aggro is only known in a fight you are part of.** Outside it, the warning means "the focus target takes damage" and stays for 5 seconds after the last hit, so falling or a damage over time effect triggers it too.

`/ho watch` only finds players of your own group of five.

## Status

Tried in the game on WoW Forever, including a dungeon run: window, mana bar, percentage, all three colors, drinking hint (also with conjured water), moving, resizing, locking, options, both aggro switches, and the aggro warning inside and outside your own combat. New in 0.2.0: switching the thresholds, the blinking and `/ho watch` have been tried outside dungeons; `/ho watch` in a dungeon and the drinking hint for a player chosen with it are not tested yet. On Retail 12.1.7, version 0.2.0 was tried in the game and worked without problems. Other game versions are not supported.

## Releasing (maintainer)

1. Put the CurseForge project id into `addon/HealObserver/HealObserver.toc` as `## X-Curse-Project-ID: <id>` and add the repository secret `CURSEFORGEHO` (CurseForge API token).
2. Raise `## Version:` in the `.toc` and add the chapter `## <version>` to `CHANGELOG.md`.
3. Dry run: *Actions → release → Run workflow*. Nothing is uploaded; look into the artifact `addon-package`.
4. Release: push the annotated tag `v<version>`.

## License

GPL-3.0-or-later, see [LICENSE](LICENSE). Not affiliated with or endorsed by Blizzard Entertainment.
