# Pugsmith user guide

Everything you need to build groups with Pugsmith, from install to troubleshooting.

- [1. Install](#1-install)
- [2. Your first group](#2-your-first-group)
- [3. Reading the window](#3-reading-the-window)
- [4. What the main button says](#4-what-the-main-button-says)
- [5. While a group is building](#5-while-a-group-is-building)
- [6. When someone leaves](#6-when-someone-leaves)
- [7. Choosing who gets picked](#7-choosing-who-gets-picked)
- [8. Raids](#8-raids)
- [9. The panel beside the Group Finder](#9-the-panel-beside-the-group-finder)
- [10. Key bindings](#10-key-bindings)
- [11. Troubleshooting](#11-troubleshooting)
- [12. Questions](#12-questions)

## 1. Install

1. On the repository page, click **Code > Download ZIP** and unzip it.
2. Rename the unzipped folder to exactly `Pugsmith`.
3. Move it into `World of Warcraft\_forever_\Interface\AddOns\`.
4. Check that `AddOns\Pugsmith\Pugsmith.toc` exists.
5. Restart the game. On the character screen, **AddOns** should list Pugsmith.

The first time you log in, Pugsmith prints one line in chat telling you how to open it.

## 2. Your first group

1. **Open the window.** Type `/pug` or left-click the minimap button.
2. **Pick a dungeon.** Click the wide button at the top. Dungeons that fit your level are
   white, the rest are grey, and the mouse wheel scrolls the list.
3. **Set your own role.** The button beside it reads "I'm DPS", "I'm Tank" or "I'm
   Healer". Click it to change. Pugsmith fills the other slots around you.
4. **Click Make group.**

Pugsmith searches the Group Finder for players listed for that dungeon, scores them, and
sends invites. You need to be the group leader or an assistant, or not in a group at all.

When the group is full you hear a sound, the line-up is posted to party chat, and the
button turns into **Ready check**.

## 3. Reading the window

Under the buttons, a status area tells you what is still needed ("Need: Tank, 2 DPS") and
what Pugsmith is doing. Below that is one card for each slot in the group.

| Card | Meaning |
|---|---|
| Green **in group** | Someone already in your group, with their class and role. |
| Gold **invited** | An invite is out. The card counts down the seconds left to answer. |
| A coloured **number** | The best player to ask next for that slot, with their score. |
| Grey **No tank to ask** | Nobody listed for this dungeon is offering that role right now. |

A card for a listed player shows everything Pugsmith knows about them:

- **Name, level and score.** Green is 70 or more, gold is 50 to 69, red is below 50.
- **Who they are.** Class, the roles they ticked, their zone, how long they have been
  listed, and tags for friends, liked players, past groupmates and leavers.
- **Every scoring factor** with its points, plus in green and minus in red.
- **Their note**, in full, if they wrote one.
- **The runner-up** for that slot.

The red **x** on a card skips that player for this session. Shift-click it to put them on
your avoid list for good.

## 4. What the main button says

| Button | What a click does |
|---|---|
| **Make group** | Starts building for the picked dungeon. |
| **Searching...** | Waiting for the game to answer the search. |
| **Search again** | Loads a fresh list. Gold means Pugsmith is waiting for this click. |
| **Invite 3 players** | Preview mode: sends the batch you are looking at. |
| **Replace tank** | Finds someone for the slot a leaver left open. |
| **Waiting on invites** | Every open slot has an invite out. Nothing to do. |
| **Ready check** | The group is full. Starts a ready check. |
| **Lead needed to invite** | You are in a group you cannot invite to. |
| **Paused: chat lockdown** | The game is hiding list data for the moment. |

**Stop** ends the build. Invites already sent stay out.

## 5. While a group is building

Pugsmith keeps working with the window closed. It handles these on its own:

- **A decline, no answer in 75 seconds, or "already in a group".** The slot opens again and
  the next best player is invited. That player is left alone for 20 minutes.
- **Tank and healer first.** DPS invites wait until a tank or a healer has joined.
- **Pacing.** At most 10 invites per 30 seconds and 30 per 5 minutes.

One thing needs you: **searching**. The game only accepts a Group Finder search from a
mouse click or key press. When the list runs out or is more than four minutes old, the
button turns gold and reads **Search again**, a sound plays and the taskbar icon flashes.
Click it, or press the key you bound to it. Shift-click searches again at any time.

## 6. When someone leaves

If a member leaves a group Pugsmith built, the window opens with a gold **Replace**
button. One click searches for a replacement for that role. The leaver is not asked again
for 20 minutes.

## 7. Choosing who gets picked

Open the options with `/pug options`, or under **Options > AddOns > Pugsmith**.

**Change what matters.** Each scoring factor has a slider from 0% to 200%. Set Armor mix
to 0% if you don't care about armor types; raise Wait time to favour players who have
been listed longest. The README has the [full scoring table](README.md#-how-players-are-scored).

**Like and avoid players.**

| Command | Effect |
|---|---|
| `/pug like Name` | They score 8 points higher. |
| `/pug avoid Name` | They are never picked. |
| `/pug unlist Name` | Removes them from either list. |
| `/pug lists` | Shows both lists. |

**Filter on notes.**

- **Mark down notes that reserve loot** (on by default) takes 15 points.
- **Never pick players who reserve loot** leaves them out entirely.
- `/pug block word, word` leaves out anyone whose note contains one of your words.
  `/pug block clear` removes them.

**Look before inviting.** `/pug preview` turns on preview mode: Make group shows who it
would invite and waits for one more click. Use the x on a card to drop someone first.

**Carry runs.** `/pug carry` turns off the no-XP penalty for the current character.

**Say hello.** Tick **Whisper players it invites** to send a short message with each
invite. Set the text with `/pug whisper Your text`; `{dungeon}` and `{role}` are filled in.

## 8. Raids

Raid-size activities are at the bottom of the dungeon list, marked with their player
count. Pugsmith converts your party to a raid once someone has joined. Set how many tanks
and healers a 10- or 20-player raid should have under **Raid role targets** in the
options; DPS fill the rest.

## 9. The panel beside the Group Finder

Pugsmith can also dock a picks panel to the right of the Group Finder's Browse tab and
put score badges on its rows. `/pug panel` shows or hides it. Its **Find & invite** button
does the same as Make group, for the dungeon the Browse tab is filtered to.

## 10. Key bindings

Under **Key Bindings > AddOns > Pugsmith**:

| Binding | Does |
|---|---|
| Make group / Search again | The main button. Bind this one. |
| Show or hide the window | Same as `/pug`. |
| Build for the Group Finder's dungeon | Same as Find & invite. |

## 11. Troubleshooting

| What you see | What to do |
|---|---|
| Pugsmith isn't in the AddOns list | The folder must be named exactly `Pugsmith` and sit directly in `AddOns`, not inside another folder. |
| "Pick a dungeon first" | Click the dungeon button at the top of the window. If the list is empty, close the window and open it again a moment later. |
| "No tank to ask" (or healer, DPS) | Nobody listed for that dungeon offers the role. Search again in a minute. |
| "Lead needed to invite" | Ask your group leader for lead or assist. |
| "Paused: chat lockdown" | The game hides list data at times. It carries on by itself when that lifts. |
| "Pugsmith couldn't start the search itself" | Open the Group Finder's Browse tab, pick the dungeon and press Refresh. Invites still go out from those results. |
| DPS aren't being invited | Tank and healer first is on. They go out once a tank or healer joins, or turn the option off. |
| Someone you skipped should come back | `/pug unhide` |
| The reserve and blocked-word filters do nothing | Run `/pug debug`. If it says notes are hidden from addons, the game is protecting them. Use preview mode and read the notes yourself. |
| Settings are in a mess | `/pug reset` restores the defaults and keeps your lists and history. |
| "Update error (please report it)" in chat | Please report it; see below. |

**Reporting a problem:** run `/pug debug` with the list loaded, and send its chat output
along with any "Update error" line by opening an issue on the repository.

## 12. Questions

**Does it invite people who didn't ask for a group?**
No. It only invites players who listed themselves in the Group Finder for the dungeon you
picked.

**Does it send chat for me?**
One party line when the group is full, which you can turn off. Whispers are off unless
you turn them on.

**Can it run while I'm away?**
No. Searches need your click, and a result list is only used for four minutes.

**Where are my settings kept?**
Settings, liked and avoided lists, and history are shared by all your characters. Your
role, picked dungeon, carry mode and window position are saved per character.

**Does my friend need it too?**
No. Only the person building the group needs Pugsmith.
