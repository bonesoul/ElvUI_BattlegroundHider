# ElvUI_BattlegroundHider

**The companion addon for BattleGroundEnemies, BattleGroundEnemiesFixed and other PvP frame addons that
draw their own party and raid frames.**

Those addons already show your team in a battleground. ElvUI keeps showing its own party and raid frames
on top of them, so you end up with every teammate on screen twice. This addon removes the duplicate: it
hides ElvUI's **party, raid1, raid2 and raid3** frames while you are inside a battleground and gives them
back the moment you leave.

## Who is this for

- You use **BattleGroundEnemies** or **BattleGroundEnemiesFixed** (or a similar battleground frame addon)
  for your allies and enemies.
- You use **ElvUI** for everything else and want its group frames in dungeons, raids and the open world.
- You don't want to switch ElvUI profiles or toggle frames by hand every time a battleground pops.

Everything else (player, target, focus, pet, boss, arena enemy frames, tank/assist, raid pets) is left
alone, and nothing changes in dungeons, raids or the open world.

**Arenas are opt-in.** If your arena frame addon (**sArena**, **Gladius**, **GladiusEx** and similar) also
shows your own team, `/bghider arena` makes the addon
hide the same ElvUI party and raid frames inside arenas. It is off by default, because many arena addons
only show enemies and you still need ElvUI's party frames there.

Built and checked against ElvUI 16.04 on the Forever client (interface 16001).

## How it works

ElvUI controls each group header with a secure state driver:
`RegisterStateDriver(Header, 'visibility', db.visibility)` in `UF:CreateAndUpdateHeaderGroup`.

This addon **never writes to your ElvUI profile**. In a battleground (`IsInInstance()` type `"pvp"`) it
registers its own `'hide'` driver on those four headers, and post-hooks `UF:CreateAndUpdateHeaderGroup` and
`UF:HeaderConfig` so the override is put back whenever ElvUI re-registers its own (profile change, option
change, `Update_AllFrames`, leaving config mode). On leaving, it re-registers the driver with whatever
visibility string the active profile holds.

Since nothing persistent is modified, `/reload`, disconnects, crashes, logging out in a battleground,
profile switches, and disabling or uninstalling the addon cannot leave `"hide"` stuck in a profile.

Protected changes are never made in combat; they are deferred to `PLAYER_REGEN_ENABLED` and the instance
type is re-evaluated at that point.

## Install

Copy this folder to `Interface\AddOns\ElvUI_BattlegroundHider` (the folder name must match the `.toc`).

## Commands

| Command | Effect |
| --- | --- |
| `/bghider` | Short status plus command list |
| `/bghider on` | Enable automatic hiding and apply now |
| `/bghider off` | Disable automatic hiding; frames follow your ElvUI profile |
| `/bghider arena` | Toggle also hiding the frames in arenas (off by default) |
| `/bghider status` | Diagnostics: versions, instance type, combat, per-group state |
| `/bghider refresh` | Re-evaluate and apply now (deferred if in combat) |
| `/bghider debug` | Toggle detailed logging |
| `/bghider restore` | Remove all overrides and disable |
| `/bghider repair` | Review `"hide"` values stuck in the ElvUI profile; `/bghider repair confirm` resets them to ElvUI defaults |
| `/bghider help` | Command list |

## Screenshots

`/bghider` – short status and the command list:

![Output of /bghider: command list](assets/screenshots/help.png)

`/bghider status` – versions, instance type, combat state and the per-group state:

![Output of /bghider status](assets/screenshots/status.png)

`/bghider repair` – checks the ElvUI profile for stuck `"hide"` values:

![Output of /bghider repair](assets/screenshots/repair.png)

## Stale `"hide"` from Eltruism

Eltruism's battleground option wrote `"hide"` into the profile itself. If that is still there, the frames
stay hidden everywhere. The addon warns once at login when it sees this and changes nothing by itself;
`/bghider repair` shows exactly what would be reset, `/bghider repair confirm` applies it.

## Releasing

Releases are built by GitHub Actions (`.github/workflows/release.yml`) on every push to `master`:

1. Bump `## Version:` in the `.toc` on `develop` and add a `## <version> - <date>` section to `CHANGELOG.md`.
2. Merge `develop` into `master` and push.
3. CI builds the zip, creates the `v<version>` GitHub release with the zip attached, and uploads the same
   file to CurseForge (needs the `CF_API_TOKEN` repository secret). The version's section of `CHANGELOG.md`
   becomes the release notes and the CurseForge changelog.

If the version tag already exists, the run is skipped. No zip is committed to the repository.

## Saved variables

`ElvUI_BattlegroundHiderDB` (account-wide): `enabled`, `arena`, `debug`. No ElvUI data is stored.
