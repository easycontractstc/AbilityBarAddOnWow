# AbilityBarAddOnWow

A World of Warcraft add-on for **WoW: Forever** (interface `16001`).

## Development setup (dev PC)

- Repo lives at `C:\Dev\AbilityBarAddOnWow`, outside OneDrive.
- It is linked into the game with a directory junction:
  `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\AbilityBarAddOnWow` → `C:\Dev\AbilityBarAddOnWow`.
  Edit the files here, then type `/reload` in game to load the changes.
  To recreate the link (PowerShell):

  ```powershell
  New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\AbilityBarAddOnWow" -Target "C:\Dev\AbilityBarAddOnWow"
  ```

- Lua errors are caught by BugGrabber and shown by BugSack.
- Editor: VS Code with the **Lua** (sumneko) and **WoW API** (Ketho) extensions (recommended in `.vscode/extensions.json`).

## Using it

The add-on shows a compact **enemy bar** (health and cast bar) with your rotation abilities
attached to it. It appears when you target an enemy.

1. Unlock the bar: right-click the minimap button (or `/abb unlock`). It appears in the
   middle of the screen with empty **+** slots.
2. Drag spells (spellbook), macros (macro window) or items (bags) onto the slots. Each
   ability can be on the bar once; dropping one that's already there moves it.
   While the bar is unlocked (or while you hold Shift on a locked bar, out of combat),
   pressing a button to drag it never casts it. Entering combat restores normal clicks.
3. Drag the grey enemy bar to where you want it.
4. Lock it (right-click the minimap button again, or `/abb lock`). Abilities are saved per
   character and per spec.

**Settings window:** left-click the minimap button, type `/abb`, or open
Settings → AddOns → AbilityBar. Tabs: General, Appearance, Priority, Nameplate, Templates.

**Up to 40 buttons, in rows or columns** (Appearance tab): set the number of buttons, how
many go in one row (or column), and whether they're arranged in rows or columns. Buttons fill
from the top-left like text: rows left to right then downwards, columns top to bottom then
rightwards. The priority list
scrolls when there are more than 15 abilities. These three settings belong to the active
template, so each template can have its own shape (say, one row of 12 for PvE and three
columns for PvP); the template tab re-arranges the buttons when switching, even in combat.

**Bar templates** (Templates tab): keep several main-bar setups per spec, e.g. PvE,
Dungeon, PvP, each with its own abilities, order and per-ability switches. Create one as a
copy of the current bar or empty, rename, delete. A small tab above the left end of the
bar switches templates **even in combat** (left-click next, right-click previous): its
secure script rewrites what the buttons cast, which WoW allows for secure click scripts.
Nameplate abilities are shared by all templates.

**Interrupt alert.** While your target casts something interruptible, any interrupt on the
bar or the nameplate buttons that's ready (Pummel, Shield Bash, Kick, Counterspell, or any
spell whose description mentions interrupting; macros count via `#showtooltip`) gets a
pulsing red glow.

**Pre-selected enemy.** As you approach and face a mob, the game pre-selects it ("soft"
targeting). The bar shows for that enemy too, before you actually target it, and the enemy
bar shows its name, health and casts. Your real target always takes priority. Turn off in
the General tab or with `/abb soft off`.

**Proc countdown.** Overpower, Revenge (5 s) and Victory Rush (20 s) show the seconds left to
use them at the top of the button: bright green, orange under 3 s, red under 1.5 s. The window
starts from the dodge/block/parry (any stance) or when the game reports the ability usable.
Toggle in the Appearance tab or `/abb proctimer`.

**After a kill** the bar stays for a few seconds (default 8) instead of vanishing.

**Priority and next-ability glow.** In the Priority tab, order your main-bar abilities
(top = most important). This glow priority is separate from where buttons sit: rearrange
the bar by dragging while unlocked and the priority stays the same. Each template keeps
its own priority, and it can be changed even in combat. The **Template** buttons at the top
of the Priority tab pick which template you're editing (priority and per-ability
switches), without switching the bar to it. During a
fight the highest-priority ability that's ready (off cooldown, affordable, usable, in range)
gets a gold glow, so you always know what to click next. Being short on rage doesn't skip
it (the glow waits) unless you turn "Wait for rage" off. Buttons can't slide over or swap
in during combat (WoW freezes clickable buttons), so an ability on cooldown leaves its slot
in place; "Hide abilities while on cooldown" makes it invisible meanwhile. Per ability, "Only if missing" makes
it count only while your debuff from it (e.g. Rend) isn't on the target. "Pop-in"
makes an ability invisible until the game says it's usable (Overpower, Revenge, Execute).

**Queued abilities.** Heroic Strike and Cleave (also Maul and Raptor Strike) wait for your
next weapon swing. From your click until the swing lands, the button holds a steady gold
glow, while the pulsing next-ability glow moves on to what to click next.

**Any stance** (per ability, for your own stance-dance macros): the game reports
stance-bound abilities as unusable in the wrong stance; with this on they're never greyed
for the stance, and the glow/pop-in use the real trigger instead: Overpower for 5 s after
the target dodges, Revenge for 5 s after you block/dodge/parry (or the game's proc glow),
Execute while the target is below 20% health (hidden in combat; the game applies it). The glow works even though the
game hides cooldowns from add-ons in combat: each glow sits in a chain of frames whose
opacity the game sets from the hidden cooldown state.

Buttons show a cooldown sweep with time remaining and turn see-through while on cooldown
or unusable. They turn red when the target is out of range and blue when you lack
mana, rage or energy. The enemy cast bar is orange when the cast can be interrupted and grey when it can't.

**Stance at a glance.** Your current stance is shown in its color (Battle yellow,
Defensive blue, Berserker red; druid forms and others get their own colors): a frame
around the enemy bar, an outline around the power bar, the icon beside the buttons, and an
always-on indicator (round icon with a colored ring) that stays on screen even when the bar is hidden.
Unlock the bar to drag the indicator. Each is switchable in the settings window (General tab).

**Nameplate abilities (optional).** A second, separate set of abilities (for a warrior,
say Charge, Intercept or interrupt macros) shown beside your target's nameplate; your main
bar stays where it is. To switch target: click an enemy's nameplate (normal WoW
targeting), then click the ability beside it. Spells and macros run unchanged on your
target. Turn it on in the settings window (or `/abb plates on`), unlock the bar, and drag
abilities onto the second row of **+** slots that appears under the enemy bar. Nameplates
the game hides from add-ons (some dungeons, PvP) don't get buttons.

Why not one click: on Forever's engine an add-on can't switch your target to a nameplate's
enemy (tested every route: macros with nameplate units, `TargetUnit` from a secure button,
mouseover tricks). Only your own click on a nameplate targets it. During combat the buttons
beside other nameplates are invisible but can't be removed, so clicking that empty spot
uses the ability on your current target.

Forever runs on the modern (Midnight) engine, which hides enemy health and cooldown numbers
from add-ons during combat. The add-on passes them straight to the game's own bars and
cooldown timers, which can still display them.

**Your settings are kept across updates.** Settings live in WoW's `WTF` folder, not in
the add-on folder, so installing a new version never replaces them; new options are only
added with their defaults, and nothing you've set is overwritten. As a safety net the
add-on also keeps automatic backups (the last 5) of your settings and of each character's
abilities: on the first load of a new version, and before "Reset size & position",
"Remove all abilities", deleting a template or restoring a backup. `/abb backups` lists
them; `/abb restore settings <n>` or `/abb restore abilities <n>` brings one back. Each PC
has its own `WTF` folder, so settings don't travel between computers.

## In-game commands

| Command | What it does |
| --- | --- |
| `/abb` | Open the settings window |
| `/abb help` | List commands with current values |
| `/abb minimap` | Show or hide the minimap button |
| `/abb lock` / `unlock` | Finish or start setting up |
| `/abb side top\|bottom\|left\|right` | Which side of the enemy bar the buttons sit on |
| `/abb size <16-80>` | Button size |
| `/abb spacing <0-40>` | Space between buttons |
| `/abb buttons <1-40>` | Number of buttons |
| `/abb perrow <1-40>` | Buttons per row (or column); fewer stacks extra rows/columns |
| `/abb orientation rows\|columns` | Arrange the buttons in rows or in columns |
| `/abb fade <0-100>` | Opacity of buttons on cooldown or unusable |
| `/abb width <80-600>` / `height <8-40>` | Enemy bar size |
| `/abb scale <50-200>` | Overall scale |
| `/abb show hostile\|any` | Show for attackable enemies only, or any target |
| `/abb power on\|off` / `powertext on\|off` / `powerheight <2-24>` | Rage/energy/mana bar above the buttons (game's own bar texture), with the amount inside it |
| `/abb glow on\|off` / `glowrange on\|off` | Gold glow on the highest-priority ready ability (order set in the Priority tab) |
| `/abb waitrage on\|off` | Glow stays on your top ability while you build rage (default on) |
| `/abb hidecd on\|off` | Abilities disappear while on cooldown (their slot stays in place) |
| `/abb linger <0-15>` | Seconds the bar stays after your target dies (default 8; 0 = hide at once) |
| `/abb queued on\|off` | Steady gold glow on Heroic Strike / Cleave while queued for the next swing |
| `/abb interrupt on\|off` | Red glow on ready interrupts while your target casts something interruptible |
| `/abb fadein on\|off` | Faded cooldown icons fill back in gradually as the cooldown runs out (default on) |
| `/abb auras` | For "Only if missing" abilities: is your debuff on the target (or hidden by the game)? |
| `/abb stance on\|off` | Current stance/form icon at the left end of the buttons |
| `/abb stanceframe on\|off` | Enemy bar frame in your stance's color |
| `/abb stanceoutline on\|off` | Power bar outline in your stance's color |
| `/abb indicator on\|off` | Always-on stance indicator (unlock the bar to move it) |
| `/abb indicatorsize <16-80>` | Size of the stance indicator |
| `/abb tooltips on\|off` | Ability tooltips while locked (always shown while unlocked) |
| `/abb plates on\|off` | Nameplate abilities (second set, beside your target's nameplate) |
| `/abb platecount <1-6>` / `platesize <14-48>` | How many nameplate abilities, and their size |
| `/abb plateside below\|above\|left\|right` | Which side of the nameplate its buttons sit on |
| `/abb plateoffset <-40-60>` | Distance between the nameplate and its buttons |
| `/abb reset` | Default size and position (keeps abilities and all other settings) |
| `/abb backups` | List the automatic backups of your settings and this character's abilities |
| `/abb restore settings\|abilities <n>` | Restore a backup (reloads the UI) |
| `/abb clear` | Remove all abilities for this spec |

Settings can't be changed during combat (WoW's rule for clickable buttons).

## Releasing

1. Commit and push your changes to `main`.
2. Tag a version and push the tag:

   ```powershell
   git tag v0.1.0
   git push origin v0.1.0
   ```

3. The **Package and release** GitHub Action builds `AbilityBarAddOnWow-v0.1.0.zip` with the
   BigWigs Packager and attaches it to a GitHub Release. Tags containing `alpha` or `beta`
   (e.g. `v0.2.0-beta1`) are marked as pre-releases.

On the play-only PC, install the release through WowUp, or download the zip from
GitHub Releases and extract it into `_forever_\Interface\AddOns`.

## Files

| File | Purpose |
| --- | --- |
| `AbilityBarAddOnWow.toc` | Add-on manifest: interface version, metadata, files to load |
| `Compat.lua` | Wrappers that pick the modern or classic-style game function, whichever exists |
| `Core.lua` | Namespace, saved variables, events, out-of-combat queue, startup |
| `EnemyBar.lua` | The movable anchor plus the enemy health and cast bars |
| `Buttons.lua` | Clickable spell/macro/item buttons, drag and drop, cooldown and range display |
| `PowerBar.lua` | Rage/energy/mana bar above the buttons |
| `Priority.lua` | Priority list (Priority tab), next-ability glow, debuff tracking |
| `Interrupt.lua` | Red interrupt alert during interruptible enemy casts |
| `Templates.lua` | Bar templates and the in-combat template tab |
| `AnyStance.lua` | "Any stance" option: reactive triggers, rage check, Execute health gate |
| `Stance.lua` | Stance visuals: icon beside the buttons, colored frames, always-on indicator |
| `PlateButtons.lua` | Nameplate abilities: buttons beside your target's nameplate |
| `Layout.lua` | Positions everything and controls when the bar is visible |
| `Options.lua` | Settings window and its entry in Settings → AddOns |
| `Minimap.lua` | Minimap button and the minimap add-on menu entry |
| `Commands.lua` | `/abb` command and actions shared with the window and minimap button |
| `.pkgmeta` | BigWigs Packager settings |
| `.github/workflows/release.yml` | Builds release zips when a `v*` tag is pushed |
