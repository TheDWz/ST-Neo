# Running the original School Tycoon on Windows 10 / 11

Bring your own disc. This kit contains only scripts and notes, no game files.

**Untested on real Windows:** these steps follow from inspecting the game (see
[../docs/formats.md](../docs/formats.md)). Please report what happens.

1. **Get an ISO.** Windows can't mount `.bin/.cue`. Convert it (takes a minute or two):
   ```
   powershell -ExecutionPolicy Bypass -File windows-kit\bin2iso.ps1 -Bin C:\path\to\SchoolV1.bin
   ```
   Got the physical CD instead? Just insert it and skip to step 3.
2. **Mount it:** double-click the `.iso`. It appears as a DVD drive labelled `SchoolV1`.
3. **Install:** run `Setup.exe` from the mounted drive. Install to **`C:\Games\School Tycoon`**, *not*
   `Program Files`. The game writes saves into its own folder, and Windows silently redirects writes
   under `Program Files` to a hidden VirtualStore. If Setup offers DirectX 9.0c from 2004, skip it.
4. **Play:** run **`SchoolTycoon.exe`** directly (make a shortcut). Avoid `School.exe`: it goes
   through the updater to a server that no longer exists. Keep the ISO mounted while playing:
   that's the disc check.

## If something is wrong

| Symptom | Try |
|---|---|
| "Insert School Tycoon CD" | The ISO isn't mounted, or your image has a different label (`bin2iso` warns about this). |
| Crash at start, black screen, bad alt-tab, tiny 800×600/1024×768 picture | [dgVoodoo2](https://dege.freeweb.hu/dgVoodoo2/): copy `MS\x86\D3D8.dll` and `MS\x86\DDraw.dll` from its zip next to `SchoolTycoon.exe`, then use `dgVoodooCpl.exe` for scaling/windowed. It covers both of the APIs this game uses. |
| Same, alternative (needs a Vulkan GPU) | [DXVK](https://github.com/doitsujin/dxvk/releases) (a release whose `x32` folder has `d3d8.dll`): copy `x32\d3d8.dll` and `x32\d3d9.dll` next to the exe. It doesn't cover DirectDraw. |
| No music | The game streams its music through DirectMusic (`Data\Sounds\Music\*.sgt`). If your Windows build lacks DirectMusic, the music stays silent. Not verified either way on 11. |
| Setup refuses to run | Manual install (needs Python 3): `python -I tools\isextract.py <mounted drive> "C:\Games\School Tycoon"`. No registry step: the game finds its files relative to its own exe. |
| `SchoolTycoon.exe` closes immediately | Start it through `School.exe` instead, in case it expects to be launched by the updater. |

Wrappers are optional. Try the plain game first.
