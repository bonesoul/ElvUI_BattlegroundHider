<p align="center">
  <img src="assets/logo.png" width="160" alt="ElvUI Battleground Hider logo">
</p>

<h1 align="center">ElvUI Battleground Hider</h1>

<p align="center">
  <b>Stop seeing your team twice.</b><br>
  Hides ElvUI's party and raid frames in battlegrounds, so BattleGroundEnemies is the only one on screen.
</p>

<p align="center">
  Brought to you by <a href="https://wowtrack.gg/"><b>wowtrack.gg</b></a>
</p>

<p align="center">
  <a href="https://www.curseforge.com/wow/addons/elvui-battleground-hider"><img src="https://img.shields.io/curseforge/dt/1868413?label=CurseForge%20downloads&color=f16436" alt="CurseForge downloads"></a>
  <a href="https://github.com/bonesoul/ElvUI_BattlegroundHider/releases/latest"><img src="https://img.shields.io/github/v/release/bonesoul/ElvUI_BattlegroundHider?label=latest" alt="Latest release"></a>
</p>

---

## The problem

You run **ElvUI**. You also run **BattleGroundEnemies** or **BattleGroundEnemiesFixed**, because its
battleground frames are better. The gates open and every teammate is on your screen twice: once in
BattleGroundEnemies, once in ElvUI's raid frames.

## The fix

Install this addon. That's it.

- **In a battleground:** ElvUI's party and raid frames are hidden. Your battleground addon has the screen.
- **Everywhere else:** ElvUI's frames are back, exactly as your profile has them.
- **No setup:** no profile switching, no macros, nothing to toggle when the queue pops.

## Made for

| You use | In | What to do |
| --- | --- | --- |
| **BattleGroundEnemies**, **BattleGroundEnemiesFixed** or a similar battleground frame addon | Battlegrounds | Nothing. It works out of the box. |
| **sArena**, **Gladius**, **GladiusEx** or a similar arena frame addon that also shows your team | Arenas | Type `/bghider arena` once. |

Arenas are opt-in because many arena addons only show enemies, and then you still need ElvUI's party frames.

## Why this one is safe

Other addons solve this by writing `"hide"` into your ElvUI profile and changing it back later. If you
reload, disconnect or log out at the wrong moment, the change-back never happens and your raid frames are
gone everywhere.

**This addon never writes to your ElvUI profile.** It hides the frames at runtime only, so:

- a `/reload`, disconnect, crash or logout inside a battleground cannot leave your frames stuck hidden,
- switching ElvUI profiles keeps working,
- uninstalling it leaves no trace.

It is also light: it reacts to zone changes only, with no polling and no per-frame updates, and it waits
for combat to end before touching protected frames.

## Install

- **CurseForge:** [ElvUI Battleground Hider](https://www.curseforge.com/wow/addons/elvui-battleground-hider)
- **Manual:** download the zip from the [latest release](https://github.com/bonesoul/ElvUI_BattlegroundHider/releases/latest)
  and extract it into `Interface\AddOns`.

Requires ElvUI. Works on **retail** World of Warcraft (interface 120107) and **WoW Forever** (interface 16001), built against ElvUI 16.04. One download covers both.

## Commands

You don't need any of these for normal use.

| Command | Effect |
| --- | --- |
| `/bghider` | Short status plus this list |
| `/bghider on` / `off` | Turn automatic hiding on or off |
| `/bghider arena` | Also hide the frames in arenas (off by default) |
| `/bghider status` | Diagnostics: versions, instance type, combat, state of each group |
| `/bghider refresh` | Re-evaluate and apply now |
| `/bghider debug` | Toggle detailed logging |
| `/bghider restore` | Remove all overrides and disable |
| `/bghider repair` | Find and fix `"hide"` values another addon left in your ElvUI profile |

## Screenshots

`/bghider` – the command list:

![Output of /bghider: command list](assets/screenshots/help.png)

`/bghider status` – what the addon sees and what it is doing to each group:

![Output of /bghider status](assets/screenshots/status.png)

`/bghider repair` – checks your ElvUI profile for stuck `"hide"` values:

![Output of /bghider repair](assets/screenshots/repair.png)

## Raid frames already missing everywhere?

That is usually a `"hide"` value another addon (for example Eltruism's battleground option) left in your
ElvUI profile. This addon warns you once at login when it sees one and changes nothing by itself.

1. `/bghider repair` shows exactly which values would be reset.
2. `/bghider repair confirm` resets only those to the ElvUI defaults.

## FAQ

**Does it hide my player, target or focus frame?**
No. Only the party, raid1, raid2 and raid3 group frames. Player, target, focus, pet, boss, arena enemy,
tank and assist frames are left alone.

**Does it change anything in dungeons, raids or the open world?**
No.

**I entered a battleground in combat. Will it still work?**
Yes. Protected frames cannot be changed in combat, so the addon applies the change the moment combat ends.

**Can I turn it off for a while?**
`/bghider off`, and `/bghider on` to bring it back.

## For developers

<details>
<summary>How it works</summary>

ElvUI controls each group header with a secure state driver:
`RegisterStateDriver(Header, 'visibility', db.visibility)` in `UF:CreateAndUpdateHeaderGroup`.

In a battleground (`IsInInstance()` type `"pvp"`, plus `"arena"` when the arena option is on) the addon
registers its own `'hide'` driver on the four headers, and post-hooks `UF:CreateAndUpdateHeaderGroup` and
`UF:HeaderConfig` so the override is put back whenever ElvUI re-registers its own (profile change, option
change, `Update_AllFrames`, leaving config mode). On leaving, it re-registers the driver with whatever
visibility string the active profile holds.

Protected changes are never made in combat; they are deferred to `PLAYER_REGEN_ENABLED` and the instance
type is evaluated again at that point.

Saved variables: `ElvUI_BattlegroundHiderDB` (account-wide) holds `enabled`, `arena` and `debug`. No ElvUI
data is stored.

</details>

<details>
<summary>Releasing</summary>

Releases are built by GitHub Actions (`.github/workflows/release.yml`) on every push to `master`:

1. Bump `## Version:` in the `.toc` on `develop` and add a `## <version> - <date>` section to `CHANGELOG.md`.
2. Merge `develop` into `master` and push.
3. CI builds the zip, creates the `v<version>` GitHub release with the zip attached, and uploads the same
   file to CurseForge (needs the `CF_API_TOKEN` repository secret). The version's section of `CHANGELOG.md`
   becomes the release notes and the CurseForge changelog.

If the version tag already exists, the run is skipped. No zip is committed to the repository.

</details>

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

---

<p align="center">
  ElvUI Battleground Hider is brought to you by <a href="https://wowtrack.gg/"><b>wowtrack.gg</b></a>.
</p>
