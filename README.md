<h1 align="center">⚒️ Pugsmith</h1>

<p align="center">
  <b>Forge a pick-up group in one click.</b><br>
  A group-building addon for World of Warcraft: Forever.
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-1.5.0-blue">
  <img alt="Interface" src="https://img.shields.io/badge/interface-16001-orange">
  <img alt="Game" src="https://img.shields.io/badge/WoW-Forever-8A2BE2">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-green">
  <img alt="Status" src="https://img.shields.io/badge/status-early%20testing-yellow">
</p>

---

Pick a dungeon, click **Make group**, and Pugsmith scores everyone listed in the Group
Finder, invites the best fit for each open role, and keeps the group filling as people
decline, time out or leave.

> **Early testing.** Pugsmith has built real groups, but it is young. If something looks
> wrong, see [Reporting a problem](#-reporting-a-problem).

📖 **New here? Read the [user guide](GUIDE.md)**: install, your first group, what every
button and card means, and troubleshooting.

## Contents

- [Features](#-features)
- [Install](#-install)
- [Quick start](#-quick-start)
- [How players are scored](#-how-players-are-scored)
- [Options](#%EF%B8%8F-options)
- [Commands](#%EF%B8%8F-commands)
- [Fair play](#-fair-play)
- [Good to know](#-good-to-know)
- [Reporting a problem](#-reporting-a-problem)

## ✨ Features

- **One-click groups.** Tank and healer are invited first; DPS follow once one of them
  joins, so nobody sits in a group that never gets its tank.
- **Scored picks you can read.** Every listed player gets a 0-100 score per role. Hover a
  pick to see each factor and its points.
- **Self-healing builds.** A decline, a timeout (75 seconds) or "already in a group" opens
  the slot again and the next best player is invited without another click.
- **Leaver refill.** When someone leaves a group Pugsmith built, the window opens with a
  **Replace** button.
- **Preview mode.** See each batch of invites and confirm it with one more click.
- **Listing notes.** Notes show on picks; loot reservers can be marked down or skipped,
  and you can block your own words.
- **Liked and avoided lists.** Players you like rise; players you avoid are never picked.
- **Raid support.** Converts to a raid for raid-size activities, with role targets you set.
- **Fill statistics.** How long each role takes to fill and how often invites are accepted.
- **Two ways in.** A standalone window (`/pug`, minimap button) and a picks panel docked
  beside Blizzard's Group Finder, with score badges on its rows.

## 📦 Install

1. Click **Code > Download ZIP** on this page and unzip it.
2. Rename the unzipped folder to exactly `Pugsmith`.
3. Move it into `World of Warcraft\_forever_\Interface\AddOns\`.
4. Check that `AddOns\Pugsmith\Pugsmith.toc` exists, then restart the game.

## 🚀 Quick start

1. Type `/pug` or click the minimap button.
2. Pick a dungeon (dungeons that fit your level are white) and set your own role.
3. Click **Make group**.

From there it works on its own and stops with a sound when the group is full. The button
then becomes **Ready check**.

### The one click it can't do for you

The game only accepts a Group Finder search from a mouse click or key press. When the list
runs out, or is more than four minutes old, the button turns gold and reads **Search
again**, a sound plays and the taskbar icon flashes. Bind "Make group / Search again" to a
key under Key Bindings > AddOns to make that a single key press.

If the game refuses Pugsmith's own search, open the Group Finder's Browse tab, pick the
dungeon and press Refresh. Invites still go out from those results.

## 🎯 How players are scored

Each listed player gets a score for every open role they ticked. It starts at **50**, each
factor adds or takes points, and the result is kept between 0 and 100. Picks are made one
slot at a time, and each pick joins a "virtual group", so later picks are scored against
the group you would actually have.

| Factor | Points | Notes |
|---|---|---|
| **Level fit** | +8 in range | Below range: -5 per level (to -30), softened for long waits. Above: -2 per level (to -10). |
| **Armor mix** | +8 first wearer | -6 for each wearer of that armor type already in the group (to -18). |
| **Class mix** | +3 new class | -6 for each duplicate (to -12). |
| **Utility** | up to +12 | Dispels, crowd control, interrupts, buffs, summons and battle res your group lacks. |
| **Wait time** | up to +8 | Up to +12 for a tank, healer or missing armor type. Peaks at 15 minutes, fades after 40. |
| **Social** | +2 to +8 each | Same zone +3, friend or guildmate +6, liked list +8, grouped before +2. |
| **Listing match** | +5 / +3 / -4 | Listed for your dungeon, mentions it in their note, or listed only for others. |

Each row above has a weight slider (0-200%) in the options. Fixed penalties, each with its
own on/off switch:

| Penalty | Points | When |
|---|---|---|
| **No-XP risk** | -15 | More than 12 levels above the dungeon's lowest level, which cancels XP in Forever. |
| **Loot reserve** | -15 | Their note reserves loot (reserve, HR, SR and similar). |
| **Leaver flag** | -8 | The listing marks them as a leaver. |
| **Unusual role** | -8 | A role their class doesn't normally play. |
| **Loot competition** | -5 | Same armor type and main stat as you. |

**Never picked:** players on your ignore or avoid list, anyone below the dungeon's minimum
level, anyone not listed for the dungeon you picked, notes containing a word you blocked,
and anyone who declined, didn't answer or left in the last 20 minutes. Ties go to whoever
has waited longer.

## ⚙️ Options

Found under **Options > AddOns > Pugsmith**, or `/pug options`.

| Option | Default | What it does |
|---|---|---|
| Tank and healer first | on | Hold DPS invites until a tank or healer has joined. |
| Preview before inviting | off | Show each batch and wait for one more click. |
| Offer a refill when someone leaves | on | Opens the window with a Replace button. |
| Post the line-up when the group is full | on | One line in party chat. |
| Flash the taskbar when it needs you | on | For a full group or a needed search. |
| Whisper players it invites | off | Sends your template with each invite. |
| Mark down notes that reserve loot | on | The -15 penalty above. |
| Never pick players who reserve loot | off | Leaves them out entirely. |
| Carry mode | off | Turns off the no-XP penalty for this character. |

### About listing notes

The game may hand addons a listing's note as a protected string that can be shown but not
read. `/pug debug` tells you which it is on your client. If notes are protected, the
reserve and blocked-word filters cannot work; turn on preview mode and read the note shown
on each pick instead, and use the x to skip a player.

## ⌨️ Commands

| Command | What it does |
|---|---|
| `/pug` | Show or hide the window |
| `/pug make` | Make group, or Search again while running |
| `/pug stop` | Stop building |
| `/pug preview` | Toggle preview mode |
| `/pug block word, word` | Never pick players whose note contains a word (`/pug block clear`) |
| `/pug like Name`, `/pug avoid Name`, `/pug unlist Name`, `/pug lists` | Your liked and avoided players |
| `/pug unhide` | Bring back players you skipped, and ones on cooldown |
| `/pug stats` | Fill times per role and how often invites are accepted |
| `/pug whisper Text` | Set the whisper template (`{dungeon}` and `{role}` are filled in) |
| `/pug carry` | Carry mode: no-XP penalty off for this character |
| `/pug panel` | Show or hide the picks panel beside Blizzard's Group Finder |
| `/pug minimap` | Show or hide the minimap button |
| `/pug options`, `/pug debug`, `/pug reset`, `/pug help` | Options page, diagnostics, defaults, command list |

`/pugsmith` works in place of `/pug`.

## 🤝 Fair play

Pugsmith uses only the game's own addon interface and is written to stay inside Blizzard's
add-on policy:

- Free, with all code readable. No ads, no donation prompts, no data leaves your game.
- It never searches on its own. Every search comes from your click or key press, and a
  result list is only used for four minutes, so it cannot run unattended.
- It only invites players who listed themselves for the dungeon you picked, never anyone
  on your ignore or avoid list, and nobody twice within 20 minutes.
- Invites are capped at 10 per 30 seconds and 30 per 5 minutes.
- It sends no chat by itself except one optional party line when your group is full.
  Whispering invited players is off unless you turn it on, and sends only your own text.

Blizzard can change or disable any add-on function at any time. If a game update blocks
part of this, Pugsmith falls back to showing its picks and leaving the clicks to you
(preview mode does this by choice).

## 💡 Good to know

- English only for now. Invite and decline messages are matched from the client's own
  strings, so tracking works in other languages.
- Class data (which class brings what, at which level) follows Classic. Edit
  `Data/Classes.lua` if Forever differs.
- Pugsmith creates only its own frames. It reads Blizzard's Group Finder and never
  changes it.

<details>
<summary><b>What's in the folder</b></summary>

| Path | Purpose |
|---|---|
| `Core/Init.lua` | Namespace, default settings, small helpers |
| `Core/Core.lua` | Events, update loop, history, slash commands |
| `Core/Invites.lua` | Sending invites, tracking answers, statistics |
| `Core/Auto.lua` | The Make group engine |
| `Data/Classes.lua` | Class armor, roles and utility |
| `Logic/Read.lua` | Reads the party and Group Finder into plain tables |
| `Logic/Score.lua` | Scoring and picking (no game calls) |
| `UI/` | Window, picks panel, row badges, options, minimap button |

</details>

## 🐞 Reporting a problem

Open an issue on this repository. Run `/pug debug` with the Group Finder list loaded and
include its output, plus any "Update error" line from chat.

See the [changelog](CHANGELOG.md) for version history.

## 📄 License

[MIT](LICENSE). Use it, change it, share it.
