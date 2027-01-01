# Ailment

Xathe's Debuffed, renamed Ailment and redrawn with [nui](https://github.com/jintawk/nui). It tracks
the debuffs on your target, and now shows them in a real game window: the frame is in your chosen
window style, the text is in the game's fonts, and each timer has an HP/MP-style gauge. The tracking
bugs found in Debuffed 1.0.0.4 are fixed (list below). Besides spells, it also tracks the debuffs
from job abilities, steps and weapon skills (Angon, Box Step, Armor Break and so on).

**Author:** Valdimar @ Phoenix, from Debuffed by Xathe (Asura)  **Version:** 2.11 (test version)
**Commands:** `//ail`, `//ailment`  **GitHub:** [github.com/Valdimar/Ailment](https://github.com/Valdimar/Ailment)

> Status: untested in game. The window was checked against nui's command format and run
> headless with mocks of Windower and nui, but it hasn't been on a live client yet. If the window
> looks wrong, `//ail ui` says what nui is doing, and `//ail ui text` switches to the text box.

## The window

```
+---------------- Apex Bat ----------------+
| Dia II                             1:45  |
| [================================     ]  |
| Slow                               1:55  |   <- someone else's (yellow)
| [==========================           ]  |
| Sleepga                              8   |   <- red under 10 s
| [====                                 ]  |
| Silence                                  |   <- no known duration: no timer
+------------------------------------------+
```

- **The target's name is in the frame's title.**
- **One row per debuff.** Your own debuffs are white and other people's are yellow (the `colors` in
  the settings, as in Debuffed). Each timer counts down as `1:45`, then just seconds once it's under
  a minute, and turns red in the last 10 seconds. In its last 5 seconds the row **flashes**
  (bright red, then dim, four times a second) so you see it's about to wear off; `//ail flash <s>`
  changes how long, `//ail flash 0` turns it off. The gauge under it shows the time left: green
  above 50%, yellow above 20%, red below that. `//ail bars off` hides the gauges.
- **When a timer runs out** and the game hasn't sent "wears off" yet, the row is greyed and counts
  up (`+0:12`), so you can see how far off the timer was. After a minute of that (or half the
  debuff's duration, if that's longer) it's taken off. `//ail overtime off` shows `--` instead.
  With `//ail hide` on, the row is removed instead.
- **A spell whose status the resources don't know** (or get wrong) is tracked from what the game
  says landed, on mobs only. It has no timer until its first "wears off" teaches one.
- **Spells with no known duration** (Silence in the resources, for one) show without a timer or
  gauge.
- **Resists:** a debuff spell the mob resisted is listed after the debuffs, greyed, with how many
  times so far and `resisted` on the right: `Jettatura (2)`. It goes when that spell lands, or with
  the mob. `//ail resists off` hides them.
- **Immunities:** spells the mob is immune to are listed after the debuffs, greyed, with
  `immune` on the right (see below).
- **Corsair shots** tag the debuffs they boost, keeping the spell and its timer: `Dia III +Light Shot`,
  `Bio II +Dark Shot`, `Burn +Fire Shot x2`. Light and Dark Shot cap after one shot (BG Wiki: +2.73%
  Defense / Attack Down and +1 damage per tick); the elemental shots (Burn, Frost, Choke, Rasp, Shock,
  Drown, and Slow for Earth Shot; Blind for Dark Shot) after two. A shot that fails still boosts (as
  BG Wiki says); only "no effect" doesn't.
- **Steps** show their level (`Box Step lv.3`) on one row that grows with each step. A step first
  seen at a higher level (Ailment loaded mid-fight) gets the time that many steps make.
- **Order:** soonest to wear off first (`//ail sort time`, the default), A to Z (`name`), or as cast
  (`cast`).
- **Which mob:** your target (`//ail target t`, the default), your battle target (`bt`), or your
  target, falling back to your battle target when you have none (`auto`).
- The window only shows when the target has a debuff that passes your filter. `//ail empty on`
  shows it with "No debuffs" instead.
- **`//ail always`** keeps the window up all the time, so you can see (and drag) where it is: with
  no target it's a blank frame titled `Ailment`, and on a target with no debuffs a blank frame with
  the mob's name (or "No debuffs" with `empty` on). `//ail always off` goes back to showing it only
  when there's something to show.

**Docking (needs Nexus 1.1):** Ailment can stick to the side of any other window in the suite
(GearLens, Attainment, GearGrid, PREMAforge, LimbusLedger, Skillchains, GalliMeter, Nexus's panel...):

- **Drag it against another window.** Within a few pixels of one of its edges, Ailment snaps flush
  to it, lining up with its corner when that's close. Let go there and it's docked; chat says to
  what and on which side.
- **Once docked it follows:** when the other window moves or changes size, Ailment moves with it.
  Docked above a window, Ailment grows upward; docked to its left, it grows leftward. If that window
  is hidden or unloaded, Ailment stays where it is and follows again when it's back.
- **Drag it away** from everything and let go to undock it. `//ail lock` keeps it from being pulled
  off by accident (it still follows while locked).
- **By command:** `//ail dock gearlens bottom` (or `top`, `left`, `right`; a window's name or the
  start of it), `//ail dock off`. `//ail dock` alone says how it's docked and lists the windows it
  can dock to. `//ail dock snap off` stops dragging from snapping; `//ail dock gap 4` leaves space
  between the frames (a negative number overlaps them).
- Nexus is what tells Ailment where the other windows are, so docking needs Nexus 1.1 loaded. The
  other addons don't need changing: they already report their windows to Nexus.

**To set the window up without a fight,** `//ail test` shows it for a fake "Test Dummy" with a
few sample debuffs: yours and someone else's, a step with its level, a weapon skill, one about to
wear off (it flashes), one with no timer, and an immunity. The timers count down, and each one starts again shortly after
it runs out, so you can drag, size and restyle the window while watching every kind of row. The
rows go through your filters and sorting like real ones. `//ail test` again stops it, and it
stops by itself after 10 minutes.

**Drag** the window by holding the left mouse button anywhere on it. The spot is saved for each
character. `//ail lock` stops it being dragged. Clicks on the window don't reach the game. It hides
during cutscenes and NPC conversations (`//ail cutscene off` keeps it up), while a game menu is open
out of combat (main menu, items, equipment, trades, shops; `//ail menus off` keeps it up; the game
reports a menu as open while you fight, so it isn't checked while engaged), while zoning, and in
the Mog House (`//ail moghouse off` keeps it up; `//ail test` shows there anyway), the text box too, and it follows the game's UI scale (twice as big on a 4K screen with a 1920 UI)
times `size` percent. With `crisp` on (the default) the scale snaps to whole screen pixels, so the
game's pixel font stays sharp. The first time, it opens where the Debuffed text box was.

Text is ASCII only, because the game font nui uses has nothing else.

## Abilities and weapon skills

Debuffed only tracked spells. Ailment also tracks these (`//ail abilities off` / `//ail ws off`
turn each group off):

| Kind | Tracked | How long |
| --- | --- | --- |
| Job abilities | Angon, Tomahawk, Gambit, Rayke, Shadowbind, Bully, Desperate Flourish | The base duration in Windower's resources (Angon and Tomahawk 30 s). Merits and gear aren't counted |
| Steps | Quickstep, Box Step, Stutter Step, Feather Step | 60 s for the first step, then each step adds 30 s, up to 120 s |
| Weapon skills | Armor Break, Weapon Break, Shield Break, Full Break, Shell Crusher, Infernal Scythe, Tachi: Ageha, Stardiver, Pyrrhic Kleos, Shattersoul, Metatron Torment, Rudra's Storm, Ukko's Fury, Shijin Spiral | From BG Wiki, scaled by your TP where it matters (below) |

- **Abilities** are reliable: the game says when one lands, and on which mob. A miss or "no effect"
  isn't tracked. The ids and statuses are read from Windower's resources by name. An ability
  missing from your resources (or with no status there) is skipped.
- **Weapon skills are a best guess.** The game says the weapon skill hit, but not whether its
  debuff landed, so every hit counts as landed (a miss doesn't). Resisted debuffs last half as
  long, and some are resisted completely, so a row can stay up for a debuff that isn't there.
  The game's "wears off" message removes it when it does wear off.
- **TP:** for your own weapon skills the duration uses your TP just before the weapon skill (the
  highest in the last 3 seconds), between the 1000, 2000 and 3000 TP values. Other people's use the
  1000 TP value, because their TP isn't known. TP bonus gear isn't counted.

  | Weapon skill | Debuff | 1000 / 2000 / 3000 TP |
  | --- | --- | --- |
  | Armor Break | Defense Down | 180 / 240 / 300 s (BG Wiki's page couldn't be read; Weapon Break's numbers) |
  | Weapon Break | Attack Down | 180 / 240 / 300 s |
  | Shield Break | Evasion Down | 180 / 240 / 300 s |
  | Full Break | Defense, Attack, Evasion and Accuracy Down | 180 / 360 / 720 s |
  | Shell Crusher | Defense Down | 180 / 360 / 540 s |
  | Infernal Scythe | Attack Down | 180 / 360 / 540 s |
  | Tachi: Ageha | Defense Down | 180 s |
  | Stardiver | Critical Hit Evasion Down (+5% critical hit rate against it) | 60 s |
  | Pyrrhic Kleos | Evasion Down | 60 / 120 / 180 s |
  | Shattersoul | Magic Def. Down (MDB -10) | 120 s |
  | Metatron Torment | Defense Down (only with Abaddon Killer or Bravura) | 120 s |
  | Rudra's Storm | Weight | 60 s |
  | Ukko's Fury | Slow | no timer (BG Wiki gives no duration) |
  | Shijin Spiral | Plague | no timer (5-8 ticks) |

- **One row per effect.** Angon, Armor Break, Shell Crusher and Tachi: Ageha all give Defense
  Down, and the mob only has one Defense Down, so the latest one replaces the row.
- The whitelist and blacklist take these names too (`//ail blacklist add Tomahawk`). Steps go by
  the step's name without the level.

The ability and weapon skill lists are the `JA_NAMES`, `STEP_NAMES` and `WS_TABLE` tables near
the top of the tracking code in `Ailment.lua`, if you want to add one.

## Nexus

Ailment carries `nexus_client.lua`, so when **Nexus** (the manager for the nui addons) is loaded it
reports in by itself. Nexus then decides which window is drawn on top where two overlap (the lower
one, so its frame title isn't covered), and its panel can show, hide, lock and unlock Ailment.
Nothing is sent anywhere while Nexus isn't loaded, and the text box mode isn't affected. See
Nexus's README.

- Nexus's **Hide** runs `//ail show off`: `//ail hide` was already Debuffed's command for removing
  expired timers, so it stays that.
- **Keep the Nexus lines** (marked in `Ailment.lua`) and the file `nexus_client.lua` when changing
  Ailment. Ailment 1.0 lost them, which is why it stopped reporting.

## Stun

- **The Stun spell** shows with its timer from the resources.
- **Stunning weapon skills** (Flat Blade, Brainshaker, Shoulder Tackle, Leg Sweep, Smash Axe,
  Tachi: Hobaku) only stun sometimes, and **the game doesn't say when their stun lands**: the hit's
  "additional effect" carries the skillchain instead. All it says is "<mob> is no longer stunned"
  when the stun ends (11-13 s after Leg Sweep in a Sortie log). So a hit shows a **`Leg Sweep (stun?)`**
  row with a 10 s timer (BG Wiki: up to 10 s unresisted), and:
  - if the mob acts (swings, casts, uses a TP move), it wasn't stunned or the stun is over: the row
    goes. A TP move or spell the stun **interrupted** doesn't count (the game sends that right after
    the stun lands), and an action in the first second after the hit doesn't either (it was already
    on its way);
  - when "no longer stunned" arrives, the row goes and its real time is learned under the caster
    (`Leg Sweep stun`), so the next one's timer is right;
  - if the game does name the stun, the `?` goes.

  `//ail stunguess off` stops these rows.
- **Shield Bash, Weapon Bash and Violent Flourish** are tracked when the game says they stunned.
- **Any hit's additional effect** that the game names is tracked the same way: a weapon that stuns
  or paralyzes on melee or ranged hits shows as `Stun (melee)`, `Paralysis (ranged)` and so on.
- **A mob that acts isn't stunned any more**, so its Stun row goes when it swings, casts or uses a
  TP move.
- Stuns are short, so they don't flash: a debuff no longer than twice the flash time doesn't.
- `//ail debug` lines now show each hit's additional effect, so a stun the game reports in a way
  Ailment doesn't know yet can be found.

## More debuffs, and rows that clear by themselves

Added in 1.3, after Nsane's [Debuffing](https://github.com/Nsane-FFXI/Debuffing) addon:

- **Blue Magic.** Many Blue Magic debuffs come with the damage, and Windower's resources often
  give the spell no status. Ailment carries Debuffing's table of the Blue Magic debuffs (Sweeping
  Gouge, Tenebral Crush, Tourbillion: Defense Down; Barbed Crescent: Accuracy Down; Paralyzing
  Triad, Embalming Earth, Subduction, Entomb, Silent Storm, Cruel Joke, the sleeps and stuns...)
  with their statuses and times.
- **More "landed" messages:** a debuff reported as "receives the effect of" or "is <status>"
  (including the magic burst and extra-target versions) is tracked too.
- **Absorb spells** (Absorb-STR ... Absorb-ACC) put a stat-down on the mob: 90 s, cleared by its
  "wears off" under either of its ids.
- **Avatar blood pacts** that debuff are tracked (the game names the status). Yours count as
  yours (white); a few have known times, the rest no timer until a "wears off" teaches one.
- **A mob that acts is awake:** when a mob swings, starts a TP move or a spell, or finishes a TP
  move, its Sleep, Lullaby, Petrification and Terror rows go (the game sends no "wears off" when
  damage wakes it).
- **Mobs that erase debuffs:** a mob move that wipes its debuffs clears all its rows, and a move
  after which "<status> effect disappears" removes that one.
- **Threnody:** a new Threnody replaces the old one (each element is a different status, so they
  used to stack).
- **Main-job Dancer:** your own steps last 80 s, +50 s per step, up to 140 s (others' and
  subjob steps stay 60 / +30 / 120).

## Debug mode

If a debuff doesn't show up, `//ail debug` logs everything the game sends about you and your
target, and what Ailment did with it, in chat and in a log file of its own in `data/debug/`, named
with the date, the time it started and your zone (`ailment_2026-12-16_20-05-41_Outer_RaKaznar_U2.log`):

```
[ws/ability] you: Stardiver -> Apex Bat | msg 185 param 5000 | tracked Stardiver (1:00)
[ws/ability] you: Savage Blade -> Apex Bat | msg 185 param 9000 | nothing tracked (weapon skill not on Ailment's list)
[message] Apex Bat -> Apex Bat | msg 206 param 298 (critical hit evasion down) | removed Stardiver
```

- Each line has the kind of action, who did it, what it was, the target, the game's message id
  and param, and the result: `tracked` (with the timer, and `learned` if it came from a learned
  time), `removed`, `boosted` (a Corsair shot), or `nothing tracked` with the reason
  when it can tell (a weapon skill or ability not on the list, a spell with no status).
- The log file also has the text of each game message.
- It covers your own actions, anything that hits your target or a mob Ailment is tracking, and
  "wears off" / death messages for those. `//ail debug all` adds melee hits, ranged attacks,
  mob TP moves and "starts casting" lines, and everyone else's actions (much busier).
- **For a busy run (Sortie, a big alliance): `//ail debug file`.** It logs every action, like
  `all`, but only to the file: chat stays quiet apart from one line when it starts and stops.
- When debug stops, chat gets a **summary of what landed but wasn't tracked** this session (the
  game named the status on a mob, but Ailment had no row for it), with counts, plus your own
  weapon skills that aren't on the list. That's the list to send back.
- When a mob's own action takes a row off (a swing ends Sleep, a TP move ends a `(stun?)` row),
  that's logged too, as `[melee] Apex Bat acts: melee attack | removed Leg Sweep (stun?)`, even in
  plain `//ail debug`.
- `//ail debug` again (or `//ail debug off`) stops it. It's off whenever the addon loads.

Send the log lines for whatever didn't show, and the missing ability, weapon skill or message can
be added.

## Learned durations

The game never tells your client how long a debuff on a mob will last, so Windower only knows each
debuff's base duration. Merits, job points, gear and Saboteur make real times longer. Ailment
learns them from what it sees:

- **When the game says a debuff wore off**, the time from the cast to that message is remembered
  for that spell or ability, **under the caster's name**: you, your other characters, and anyone
  you play with. Each person's gear stays much the same from fight to fight, so after one of their
  debuffs wears off once, their next one gets an accurate timer. Until then it uses the base time.
- The **longest** time seen is kept, because a resisted cast lasts half as long. A time far from
  the base (under 60% or over 4 times) is ignored as a mistake.
- **Saboteur** is learned separately, as `Paralyze (Saboteur)`, so a doubled time isn't used for a
  normal cast. Ailment sees your own Saboteur, and a **party member's** from the buff list the
  game sends for your party (not for the rest of an alliance, and not for trusts).
- Steps and weapon skills aren't learned (their times depend on how many steps and on TP).
- `//ail learned` lists yours and names the other casters it has times for; `//ail learned Anajinn`
  lists theirs. `//ail learned clear` forgets yours, `//ail learned clear Dia II` one of yours,
  `//ail learned clear Anajinn` all of Anajinn's. `//ail learn others off` learns only your own;
  `//ail learn off` goes back to base durations for everyone.

## Your other characters

If you play more than one character on this PC and each runs Ailment, they share what they know
(`//ail share`, on by default):

- **One shared file.** All your characters use the same `data/memory.lua`, so each one's learned
  times and immunities are there for the others. Saving merges with what the others saved (the
  longer time wins), and each window reads the file again every 30 seconds.
- **Live times.** When one of your characters lands a debuff, it tells the others how long it will
  last: its own learned time, with its own Saboteur, and its real TP for a weapon skill (the others
  would otherwise assume 1000 TP). Its row on your other characters then uses that time.
- **Live learning.** A time one character learns, and an immunity one finds, reach the others
  straight away.
- A debuff whose time came from another of your characters isn't learned again by the others:
  that character learns it itself, with the right Saboteur and gear.
- This uses Windower's messages between game windows on one PC. Characters on another PC can't be
  reached, but their debuffs are still learned under their names like anyone else's.
- `//ail share off` stops sending and listening. With `//ail debug` on, each time received from
  another character and each time learned shows as a line.

## Immunities

When a mob **completely resists** a spell (the game's immunity message), Ailment remembers that
spell for that mob's name. From then on, targeting any mob with that name lists the spell as
`immune`, so you don't waste a cast. A plain resist or an Immunobreak doesn't count.

- If the spell later lands on a mob with that name, it's taken off the list.
- The list is shared by all your characters, live while they're logged in.
- `//ail immune` shows what's known for your target, `//ail immune clear` forgets your target's,
  and `//ail immune clear all` forgets every mob's. `//ail immune off` hides them.
- Your filters apply: a blacklisted spell isn't listed.

Learned durations and immunities are saved in `data/memory.lua` (every few seconds when something
changes, and when you zone, log out or unload). It's safe to delete.

## Install

1. Copy the `Ailment` folder into `Windower4/addons/`. From GitHub, **Code > Download ZIP** gives a
   folder called `Ailment-main`: rename it to `Ailment`. It's a separate addon from Debuffed, so
   unload Debuffed (`//lua u debuffed`, and take it out of your `init.txt` or autoload) so the two
   don't both run.
2. The DLL comes with it: `libs/_ailment.dll`, ready to use. Building it yourself is optional (see
   below).
3. In game: `//lua load ailment`.

The first time it loads, Ailment copies `addons/Debuffed/data/settings.xml` into its own `data/`
folder. That brings over your whitelist and blacklist, colours, and each character's text box spot.
Debuffed's files aren't changed.

**Without the DLL** Ailment still works: it uses Debuffed's text box and says so in chat.

**Update check:** a few seconds after you log in, Ailment reads the version of `Ailment.lua` on
GitHub and says in chat whether you're up to date, an update is out (in a different colour), your
copy is newer than GitHub, or it couldn't check. `//ail reload` checks again. Updating never touches
your `data/` folder (settings, learned durations, debug logs).

## Building the DLL

Optional: the repo and the zip ship `libs/_ailment.dll` already built (from this `plugin/` source,
by Valdimar). Build it only if you'd rather make your own.

nui is a C++ library compiled into this addon's own DLL. The source is in `plugin/`:
`AilmentModule.cpp` plus `plugin/nui/`, an unchanged copy of nui **1.3.1** (your other nui addons
use 1.2.10; they share one hook either way). You need MinGW-w64 for **32-bit** Windows, because
the game is 32-bit.

1. MSYS2 is already installed (from EmpyForge). If `mingw-w64-i686-gcc` isn't, open
   **MSYS2 MINGW32** and run `pacman -S mingw-w64-i686-gcc`.
2. Unload the addon if it's loaded (`//lua unload ailment`), because the game locks a loaded DLL.
3. Double-click `plugin/build.bat` (it expects MSYS2 in `C:\msys64`; set `MSYS2_ROOT` otherwise),
   or in MSYS2 MINGW32 run `sh /c/path/to/Windower4/addons/Ailment/plugin/build.sh`.

It prints `built libs/_ailment.dll` (about 730 KB). Other nui addons (GearLens, Attainment,
PREMAforge) can run at the same time.

## Commands

| Command | Does |
| --- | --- |
| `mode` | Switch between blacklist and whitelist mode |
| `timers` | Show or hide the timers (and their gauges) |
| `hide` | Remove a debuff when its timer reaches 0 (on/off) |
| `sort time\|name\|cast` | Order of the rows |
| `target t\|bt\|auto` | Which mob to watch |
| `abilities [on\|off]` / `ws [on\|off]` | Track job abilities and steps / weapon skills (both on by default) |
| `blacklist\|whitelist add\|remove <name>` | Add or remove a spell, ability or weapon skill. `*` and `?` work, and upper/lower case doesn't matter |
| `list` | Show the mode and both lists |
| `stunguess [on\|off]` | A stunning weapon skill's hit shows `(stun?)` until the mob acts or the stun ends (on) |
| `overtime [on\|off]` | After a timer runs out, count up (`+0:12`) until it wears off (on), or show `--` |
| `flash <0-60>` | Flash a debuff in its last seconds (default 5; 0 turns it off) |
| `learned [<character>]` | Learned durations: yours (and who else has some), or another caster's |
| `learned clear [<spell>\|<character>]` | Forget yours (all, or one spell), or all of a caster's |
| `learn [on\|off]` / `learn others [on\|off]` | Learn real durations (on by default) / for other people's debuffs too (on) |
| `share [on\|off]` | Share times, learned times and immunities with your other characters on this PC (on) |
| `resists [on\|off]` | Show resisted debuff spells on the target, with a count: `Jettatura (2)` (on) |
| `immune` / `immune clear [all]` / `immune on\|off` | Immunities known for your target / forget them (or every mob's) / show or hide them |
| `test [on\|off]` | Show the window for a fake mob with sample debuffs, to place and size it without a fight (stops by itself after 10 minutes) |
| `interval <seconds>` | How often the window refreshes (default 0.1) |
| `show [off]` / `toggle` | Turn the window on (or off), or flip it on/off |
| `lock [on\|off]` / `unlock` | Stop the window being dragged, or allow it again |
| `dock [<window> [top\|bottom\|left\|right]]` / `dock off` | Dock to another nui window (or drag it there) / undock; alone: how it's docked and what it can dock to (needs Nexus 1.1) |
| `dock snap [on\|off]` / `dock gap <n>` | Snap when dragged near another window (on) / space between the frames (0) |
| `cutscene [on\|off]` | Hide in cutscenes and NPC conversations (on) |
| `moghouse [on\|off]` | Hide in the Mog House (on) |
| `menus [on\|off]` | Hide while a game menu is open, out of combat (on) |
| `always [on\|off]` | Keep the window up all the time, blank when there's nothing to show (off) |
| `bars [on\|off]` | The time gauges |
| `empty [on\|off]` | Show the window with "No debuffs" when nothing is tracked |
| `size <50-300>` | Window size in percent (default 100) |
| `width <100-600>` | Window width (default 180; it grows when the mob's name or a debuff's name needs it) |
| `scale ui\|one\|<n>` | `ui` (default) the game's window size, `one` 1:1 screen pixels, or a number like `1.5`. `scale` alone shows the current value |
| `crisp [on\|off]` | Snap the scale to whole screen pixels |
| `pos <x> <y>` | Window position in UI pixels |
| `mouse window\|ui` | Which pixels Windower's mouse event reports (see below) |
| `debug [all\|file\|off]` | Log what the game sends and what Ailment tracks, in chat and a new file in `data/debug/` each time (`all`: every action; `file`: every action, to the file only). Off prints what landed but wasn't tracked |
| `reload` / `unload` | Reload or unload the addon (`r` / `u` for short) |
| `help` | The command list, in the chat log |
| `ui` | How it's drawing now, and nui's status (what to report if it looks wrong) |
| `ui text` / `ui nui` | Switch to the text box, or back to the game window |

Abbreviations from Debuffed still work: `m`, `t`, `i`, `h`, `b` / `blist` / `black`,
`w` / `wlist` / `white`, `a` / `+`, `r` / `-`.

**Mouse pixels:** your nui addons treat Windower's mouse position as window pixels (learned from
jintawk's Chronicle), and Ailment does the same by default. nui 1.3's own documentation says
Windower reports UI pixels instead. The two only differ if you changed the launcher's UI Scale. If
dragging grabs the window in the wrong place, try `//ail mouse ui`.

## Settings

`data/settings.xml` keeps all of Debuffed's settings and adds `sort`, `target`, `abilities`,
`weaponskills`, `learn`, `learn_others`, `share`, `resists`, `immune`, `flash`, `overtime`, `stunguess`, and a `<nui>` block:
`ui`, `visible`, `always`, `dock`, `dock_snap`, `dock_gap`, `locked`, `scale`, `size`, `crisp`, `width`, `spacing`, `bars`, `empty`,
`hide_in_cutscene`, `hide_in_menus`, `hide_in_mog_house`, `mouse` and `pos` (`-1` means "where the text box is").

## Fixed from Debuffed 1.0.0.4

- **`hide` never worked.** The time left was clamped at 0 and then checked for `< 0`, so expired
  debuffs were never removed. They are now (and spells with no known duration aren't removed
  straight away either, which they would have been with a plain fix).
- **Area spells only counted the first target.** Sleepga, Diaga, Breakga, Horde Lullaby and the like
  now go on every mob they land on, including the extra-target messages (264, 277, 278).
- **Corsair shots were wrong.** Light Shot raised Dia a tier (up to a "Dia IV" players don't have) and Dark
  Shot did nothing. Both now tag the spell they boost, as do the elemental shots (2.4).
- **Stale debuffs on respawns.** A mob that died out of range of the death message kept its
  debuffs, and the next mob from the same spawn point (same id) showed them. Mobs at 0% HP or dead
  are cleared every 2 seconds, and mobs that are gone with everything long expired are dropped.
- **An unknown spell id** (a monster spell missing from the resources) raised a Lua error. It's
  skipped now.
- **Rows jumped around**, because they came out in Lua's table order. They're sorted now.
- **Your colour on login:** your character id was read at login before the game had it, so your
  own debuffs could show in the "others" colour until a reload. It's read again when it's missing.
- `interval` with no number silently set 0.1; it now says what it needs. `hide` was missing from
  the help text. Wildcard matching for the lists ignores upper and lower case.
- Timers read `1:45` instead of `105`.

## What it doesn't know (same as Debuffed)

- Until a caster's debuff has worn off once, its timer uses the base duration. A partial resist (half duration) isn't known in advance,
  and NMs can have shorter durations than normal mobs. The "wears off" message always removes a
  debuff at the right time.
- Weapon skill debuffs are assumed to land on every hit (see above).

## Files

| File | What |
| --- | --- |
| `Ailment.lua` | Tracking, filters, commands, the text box (Xathe's Debuffed, fixed and extended) |
| `nexus_client.lua` | Reports to Nexus when it's loaded, and hears where the other windows are for docking (Nexus 1.1's copy, unchanged) |
| `update_check.lua` | Says in chat when a newer version is on GitHub |
| `ail_debug.lua` | `//ail debug`: the log of actions, messages and what was tracked |
| `memory.lua` | Learned durations (per caster) and immunities, saved in `data/memory.lua` and merged with your other characters' saves |
| `ui_nui.lua` | The nui window: layout, drag, scale, hiding, falling back to the text box |
| `layer.lua` | nui's command builder (from nui's `example/`, with rounding that works in any Lua version) |
| `libs/_ailment.dll` | The nui DLL, built (32-bit) |
| `plugin/` | The DLL source (`AilmentModule.cpp`, `exports.def`, `nui/`) and build scripts |

## Version history

- **2.11** - Fix: a long mob name ran off the left of the frame ("Slaughterous Scorpion"). The game's window draws
  its title ending near the right edge, and the window wasn't made wide enough for that; now a title always starts
  at least 24 px in from the left edge.
- **2.10** - Resisted debuff spells are listed greyed with a count, `Jettatura (2)`, until one lands
  (`//ail resists`). Fix (Dynamis log): a step first seen at level 5 showed 1:00; it now gets the time five steps
  make (2:00).
- **2.9** - Fix: the window stayed up while zoning (into the Mog House, for one): Windower keeps the old player
  while the next zone loads. Zoning now starts at the zone-out packets and ends once your character is in the new
  zone. Also hides in the Mog House (`//ail moghouse`), since there's nothing to track there.
- **2.8** - Fix: 2.7 hid the window for the whole fight, because the game reports a menu as open while you're
  engaged. The menu check is skipped while engaged. `//ail ui` now says whether the game is hiding the window
  and why (zoning, cutscene, menu), with the player status and the game's menu flag.
- **2.7** - Hides while a game menu is open (`//ail menus`), as well as in cutscenes and NPC conversations
  (`//ail cutscene`, now a command) and while zoning. The text box hides too (before, only the game window did).
- **2.6** - Fix (Dynamis log): `Leg Sweep (stun?)` rows vanished while the mob was still stunned. A stun interrupts
  the TP move or spell the mob was readying, and the game's "interrupted" packet was taken as the mob acting. It
  no longer is, and a fresh stun row ignores the mob for its first second. Debug now logs when a mob's action
  removes a row.
- **2.5** - On GitHub ([Valdimar/Ailment](https://github.com/Valdimar/Ailment)), with the addon's files at the top of
  the repo. An update check says in chat on login whether a newer version is out. No change to tracking.
- **2.4** - Corsair shots, after a look at Nsane's Debuffing and BG Wiki: Light / Dark Shot don't raise Dia / Bio
  a tier (Debuffed's old rule, which made "Dia IV"), they boost the spell that's on, once. Rows now keep their
  spell and timer and get a tag (`Dia III +Light Shot`), elemental shots tag their debuffs (up to `x2`), and a
  failed shot still counts.
- **2.3** - Leg Sweep and the other stunning weapon skills: the game never says their stun landed (1.8 waited
  for a line that doesn't come), so a hit shows `Leg Sweep (stun?)`, gone when the mob acts, learned when
  "no longer stunned" arrives (`//ail stunguess`).
- **2.2** - Fix (Walk of Echoes log): new mobs showed old mobs' debuffs (long-expired Elegies counting up),
  because the game gives a new spawn the id of a mob that's gone. Now a mob that's away for 10 s loses its
  rows, one that comes back at full HP starts clean, and a timer that ran out without a "wears off" is
  dropped after a minute of counting up (or half its duration if longer).
- **2.1** - Each `//ail debug` writes its own log file, named with the date, start time and zone, instead of one
  file per day (a Sortie run and a Peach Power run the same night were in one file).
- **2.0** - Debug: the "on" line says which Ailment version is logging, and a message only gets a status name
  when it's about one (no more "skill rises... (paralysis)").
- **1.9** - Fixes from a Sortie debug log: Light Shot / Dark Shot raised Dia / Bio a tier even when the shot
  missed (Dia II became Dia IV after two misses, and a fresh Dia II was then refused as weaker). Rows are only
  kept for mobs (a mob's Ukko's Fury or Sleepga on you was kept, never shown). Debug lines name pet abilities
  and don't tag a "status" on messages that have none.
- **1.8** - Stun: the spell, stunning weapon skills and abilities (only when the game reports the stun,
  since they're a chance), any hit's additional effect, and a stun ends when the mob acts. Short
  debuffs don't flash. Debug lines show additional effects.
- **1.7** - Fix: docked windows sat about 8 units apart (16 pixels at 2x) instead of touching. The boxes
  Nexus passes on include room around each frame and above it for the title; docking now lines up the
  frames themselves.
- **1.6** - `//ail help` (and a nui error) go to the chat log instead of the Windower console.
- **1.5** - Docking: drag Ailment against any other nui window in the suite and it snaps and docks, then
  follows that window (`//ail dock`). Needs Nexus 1.1, which tells it where the other windows are.
- **1.4** - `//ail always`: the window stays up all the time, blank when there's no target or nothing
  to show, so you can see where it is.
- **1.3** - From Nsane's Debuffing: Blue Magic debuffs (status and time), more "landed" messages
  (267, 269, 270, 272, 279), Absorb spells, avatar blood pacts, Sleep / Lullaby / Petrification /
  Terror end when the mob acts, mob moves that erase debuffs (all, or one by "effect disappears"),
  a new Threnody replaces the old one, main-job Dancer step times, and an expired timer counts up
  (`+0:12`, `//ail overtime`).
- **1.2** - `//ail debug file`: every action to the log file, chat stays quiet (for Sortie and
  other busy runs). Turning debug off lists what landed but wasn't tracked. A spell whose debuff
  the game names but the resources don't (or name differently) is now tracked from the game's
  message, on mobs (before, it was dropped).
- **1.1** - Nexus support is back: an Ailment 0.9 made in another chat had it, but this line of
  versions (0.9 and 1.0) didn't, so Nexus listed Ailment as not reporting. `//ail show off` hides
  the window (Nexus's Hide uses it). An unknown command now gives one line instead of the whole
  help list (Nexus's `//ailment nexus hello` filled chat with it).
- **1.0** - Version number only; the same as 0.9.
- **0.9** - Learned durations for everyone, under each caster's name (`//ail learned <name>`,
  `//ail learn others`). Saboteur seen on party members. Your characters on one PC share live
  times (with their own Saboteur and TP), learned times and immunities (`//ail share`), and
  saves of `data/memory.lua` merge instead of overwriting each other.
- **0.8** - Weapon skills: Stardiver (Critical Hit Evasion Down, 60 s), Pyrrhic Kleos, Shattersoul,
  Metatron Torment, Rudra's Storm, Ukko's Fury and Shijin Spiral. `//ail debug`: logs what the game
  sends about you and your target and what Ailment did with it (chat and `data/debug/`).
- **0.7** - Learned durations: your own debuffs' real times, from cast to "wears off" (Saboteur
  learned separately; `//ail learned`, `//ail learn`). Debuffs flash in their last 5 seconds
  (`//ail flash`). Immunities: spells a mob completely resisted are listed as `immune` for mobs with
  that name (`//ail immune`). The test window shows a flashing row and an immune one.
- **0.6** - Fixes: a long mob name no longer runs past the frame (the window grows to fit it); the
  timer column is sized for the longest a timer gets (12:00 for Full Break at 3000 TP), so a long
  name and timer can't overlap and the width doesn't change as timers count down; the window is
  only redrawn when something visibly changes (gauges move in whole pixels), about half as often.
- **0.5** - The target's HP row and `//ail hpbar` are gone; the window starts with the debuffs.
- **0.4** - Fix: every action message from the game (summoning trusts, for one) raised a Lua error
  (`"unpack" is not defined for strings`), so "wears off" and death messages weren't handled.
  0.1-0.3 dropped Debuffed's `packets` library as unused, but it was what loaded `pack`.
- **0.3** - `//ail reload` and `//ail unload`. Version numbers start here (the builds before were
  numbered 1.0-1.2).
- **0.2** (was 1.2) - `//ail test`: a fake mob with sample debuffs, to set the window up without
  fighting.
- **0.1** (was 1.0 and 1.1) - Debuffed 1.0.0.4 renamed Ailment (`//ail`), nui window, settings
  imported from Debuffed, fixes above. Job abilities, steps and weapon skills tracked
  (`//ail abilities`, `//ail ws`).

## Credits

- Debuffed by Xathe (Asura), BSD 3-Clause (the licence is at the top of `Ailment.lua`).
- The Blue Magic table, blood pact times, erase moves, Absorb time and Dancer step times come
  from [Debuffing](https://github.com/Nsane-FFXI/Debuffing) by Nsane.
- Drawing: [nui](https://github.com/jintawk/nui) by jintawk (BSD 3-Clause, see
  `plugin/NUI-LICENSE`). The art is read from your own game install, and none of it ships with
  the addon.
