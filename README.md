# Alterac Valley Reputation (AV REP)

A lightweight World of Warcraft addon for **WoW Forever** that tracks your road to **Exalted** with your Alterac Valley faction:

- **Horde:** Frostwolf Clan
- **Alliance:** Stormpike Guard

Reputation is the focus. Honor is shown too, as secondary info.

## What it shows

A small, movable frame on your screen:

```
Frostwolf Clan: 15 wins to Exalted (~4:10:00 of AV)
19,114 rep left - avg +1,319 over 8 wins
Last AV: Loss - 12:08 - +412 rep (+260 honor)
Avg: 14:30 per AV - +980 rep - 4,055 rep/h (+349 honor) (4 AVs)
```

- **Wins to Exalted**, based on the average rep of your last 30 wins
- **Estimated play time** to Exalted, based on your rep per hour
- **Current match:** live timer, rep and honor gained so far
- **Last match:** result, duration, rep and honor
- **Averages:** match length, rep per AV, rep per hour and honor per AV (wins and losses)

## Commands

| Command | What it does |
| --- | --- |
| `/avrep` or `/avr` | Show the command list |
| `/avrep hist [n]` | Show your last `n` AVs (default 10) |
| `/avrep stats` | Toggle the averages line |
| `/avrep lock` | Lock/unlock the frame position (drag to move) |
| `/avrep show` / `/avrep hide` | Show or hide the frame |
| `/avrep avg <n>` | Set a starting rep-per-win average (used until your first tracked win) |
| `/avrep add <n>` | Add a win manually |
| `/avrep reset` | Clear all history |

## Installation

**WowUp:** use *Get Addons → Install from URL* and paste this repository's URL.

**Manual:** download the latest zip from [Releases](../../releases) and extract the `AVRep` folder into `World of Warcraft/<game folder>/Interface/AddOns/`.

## Notes

- Matches you leave before the end are not recorded.
- Only wins that gave reputation count toward the "wins to Exalted" average.
- During a battleground the game may hide scoreboard honor from addons. When that happens, honor is calculated from your total honor before and after the match.
- Data is saved per character.

## License

[MIT](LICENSE)

## Releasing (maintainers)

Either push a tag (`git tag v2.0.1 && git push origin v2.0.1`) or go to **Actions → Release → Run workflow** and type the version. The workflow builds `Alterac-Valley-Reputation-AV-REP-vX.Y.Z.zip` and publishes the GitHub release that WowUp picks up.
