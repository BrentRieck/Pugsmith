# Changelog

## 1.5.0
- Renamed from InvitePick to Pugsmith. The command is now `/pug` (or `/pugsmith`).
  Settings saved under the old name are not carried over.
- Window redesign: every card shows the player's class, roles, zone and time listed,
  every scoring factor with its points, their full note and the runner-up. Nothing is
  cut off any more.
- Minimap button uses the standard LibDBIcon library when another addon provides it, so
  button managers show it as "Pugsmith".
- Two-part names are shown in full and matched the same way in the list and the party.
- A party member whose name hasn't loaded yet ("Unknown") is no longer recorded as a
  player or mistaken for a leaver.
- Plain "res" in a note no longer counts as a loot reserve ("can res", "fire res").

## 1.4.1
- A build invites only players who listed for that exact dungeon (listings with no
  dungeon information are skipped).
- Players on your in-game ignore list are never picked.
- Second invite cap: 30 per 5 minutes, on top of 10 per 30 seconds.

## 1.4.0
- Tank and healer first: DPS invites wait until a tank or healer has joined.
- Replace a leaver: the window opens with a Replace button when someone leaves.
- Preview mode: see each batch of invites and confirm with one click (`/pug preview`).
- Group full: posts the line-up to party chat, and the button becomes Ready check.
- Taskbar flash and sound when the group is full or a search needs your click.
- Fill statistics in the window and under `/pug stats`.
- Listing notes: shown on picks; options to mark down or skip players who reserve loot,
  and `/pug block` for your own words. Protected notes are detected and reported.
- Players from other realms with the same name are now kept apart.
- Declined / no-answer players come back after 20 minutes instead of never.
- Invites are paced; the picks panel's button now runs the same engine as the window and
  no longer calls Blizzard's search function.
- A refused search is detected straight away and falls back to Blizzard's Refresh.
- Test suite added under `tests/`.

## 1.3.1
- Minimap button.

## 1.3.0
- Standalone window with dungeon picker and Make group.

## 1.2.1
- Fixes: stranded healer slot with tank/healer players, roles forgotten on /reload,
  search fallback stuck on, row badge and panel score disagreeing, doubled no-XP penalty,
  silent failure to attach to the Group Finder, history inflated on /reload.
