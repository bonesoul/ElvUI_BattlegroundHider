# Changelog

What changed in each version of ElvUI Battleground Hider, newest first. The release workflow uses the
section of the version being released as the notes of its GitHub release and as the CurseForge changelog.

## 1.0.4 - 2026-12-12

### New

- Retail support: the addon now also loads on retail World of Warcraft (interface 120107) next to
  WoW Forever. The same file works on both clients, and it is published for both on CurseForge.

## 1.0.3 - 2026-12-12

### New

- Arenas: `/bghider arena` makes the addon hide ElvUI's party and raid frames inside arenas too, for
  players whose arena frame addon already shows their team. It is off by default, so nothing changes in
  arenas until you turn it on. `/bghider status` shows the setting and whether you are in an arena.

## 1.0.2 - 2026-12-12

### New

- The addon has its own icon in the game's AddOn list.

## 1.0.1 - 2026-12-11

- No changes to the addon. First version uploaded to CurseForge by the release workflow.

## 1.0.0 - 2026-12-11

First release.

- Hides ElvUI's party, raid1, raid2 and raid3 frames inside battlegrounds and gives them back on leaving,
  so they do not duplicate BattleGroundEnemies / BattleGroundEnemiesFixed.
- Runtime only: nothing is written to the ElvUI profile, so a reload, disconnect or uninstall cannot leave
  the frames stuck hidden.
- Changes that are blocked by combat are applied when combat ends.
- `/bghider` commands: `on`, `off`, `status`, `refresh`, `debug`, `restore`, `help`.
- `/bghider repair` finds `"hide"` values another addon left in the ElvUI profile and, with
  `/bghider repair confirm`, resets them to the ElvUI defaults.
