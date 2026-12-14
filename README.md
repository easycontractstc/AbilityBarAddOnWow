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

## In-game commands

- `/abb` shows the list of commands
- `/abb version` shows the version
- `/abb debug` turns debug messages on or off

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
| `Core.lua` | Entry point: namespace, saved variables, events, slash commands |
| `.pkgmeta` | BigWigs Packager settings |
| `.github/workflows/release.yml` | Builds release zips when a `v*` tag is pushed |
