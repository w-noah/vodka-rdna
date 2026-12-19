# Changelog

## v0.1.11

### Added
- `safezone_min_x` / `safezone_min_y`: lower the in-game Safe Zone slider floor independently per axis.

### Fixed
- At 2160-pixel-high non-16:9 sizes, lay out the UI 1% smaller so the pause-map cursor ring stays centred.

## v0.1.10

### Fixed
- Leave resolution, HUD and menus to LarpCity when its own `resolution` setting is not `default`.
- On LarpCity's Series S profile, fit the chosen output inside 1920x1080 without changing its aspect ratio.
- Divert render targets to title memory only when the grown render-target heap reaches its 4 GB cap, avoiding invisible PengVIn Scaleform gradients and highlights at smaller sizes.

## v0.1.9

### Fixed
- On the Xbox Series S profile in VIctory-xmem (and other forks that do not detour `frame_settings_mgr_apply`), v0.1.8 shifted the pause map icons left by `3840 / ui_width`. The Series S map hook now checks at runtime whether `frame_settings_mgr_apply` (`0x1D70C40`) was detoured (CNF's `ui_layout`), using `3840x2160` on CNF and the scaled UI size on VIctory forks so both align cleanly.

## v0.1.8

### Fixed
- On the Xbox Series S profile, the pause map's 3D terrain was drawn far off-screen and its icons/cursor were shifted horizontally (#8). Series S renders its UI and pause map into a separate UI plane using a `(2/3840, -2/2160)` ortho projection that already spans the plane; the UI projection hook (`ui_cave`) now skips Series S, and `pause_map` maps the scaled UI size to `3840x2160` on Series S so both terrain and icons align across ultrawide resolutions.

### Added
- Support for more forks: CNF (larp), PengVIn (`lobomfz/pengvin`) and Mandy. CNF and PengVIn load the DLL through VI-DLL-Loader like the VIctory forks and are patched (128 patches) with no code change; CNF, Mandy, gamingwithhomie's larp fork and PengVIn's `fast` branch are checked in game at 3440x1440 (world, pause menu, map). On PengVIn the pause menu's highlight bar looks see-through until the menu has input focus; identical settings gave both looks, so it is not the mod. See the README table and install notes.

## v0.1.7

### Fixed
- The pause map's cursor ring and blips were shifted off their markers whenever `hud_scale` was set (v0.1.6 with `hud_scale = 1.2`, for example). The pause submenus were scaled with the 4K factor while the rest of the UI used the HUD's factor; they follow `hud_scale` now. Default settings are unchanged.

### Added
- `loading_art` (#6, thanks to exacting-hook, #7): on screens wider than 16:9 the loading screen artwork is no longer zoomed in. The loading screens are Scaleform movies set to NoBorder, which zooms the 16:9 stage until it covers the screen; the mod now shows them as ShowAll (the whole picture, centred) and clips each to its 16:9 stage, since their layers reach past it, so the sides are black bars. `loading_art = fill` keeps the game's zoom.

## v0.1.6

### Fixed
- On VIctory-NVIDIA forks (Darner and others) the mod crashed the game at startup (0xc0000005): the scan read game memory through raw pointers while the host reprotected pages on other threads. Memory is now read with `ReadProcessMemory`, which cannot fault, so a page that vanishes mid-scan just reads as unreadable.
- Large driver DLLs no longer end the patcher: on NVIDIA systems the shader compiler (`nvgpucomp64.dll`) can be bigger than the game and was taken for an unknown build, after which nothing was patched (or worse, with `ignore_gamever = true`, the DLL got patched and the game did not start). Only game executables are accepted now: a known build, an `.xbld` section, or an `.exe` export name.
- On forks that already rewrite the same game code (VIctory's `output_code`, grown pools, redirected screen rects), any byte mismatch made the mod patch nothing at all and the game stayed at 16:9. Already-patched states are accepted now: the existing bytes are replaced instead of refused, and a fork's grown back-buffer pool is kept, never shrunk.
- The DXGI proxy no longer calls a missing export if the system `dxgi.dll` lacks one; it forwards `CreateDXGIFactoryInternal` and `DXGIDeclareAdapterRemovalSupport` too, returning `E_FAIL` when the real export is absent.

### Added
- `disable_upscaling` (replaces `disable_fsr`, which still parses and migrates automatically): `full` turns off all game and VIctory upscaling (FSR, DLSS — including a fork's FSR 4 renderer patch, reverted in memory), `game` only the game's own built-in upscaling. Old ini files migrate on the next start and keep the user's value. Both modes also set `VICTORY_RENDER_SCALE=1`, so a fork whose host renders the title's frames itself (VIctory-xmem's upscaler defaults to 2/3) renders natively too.
- `scale_to_fit` / `stretch_to_fit`: scale or stretch the game window to the monitor whether the game's resolution is smaller or larger than the screen.
- With a resolution set, the mod clears `VICTORY_NATIVE_1440P` and `VICTORY_RENDER_1080P` so fork presets cannot fight the chosen output.
- On Linux/Proton, the mod warns at startup when Wine loaded its builtin `d3d12.dll` instead of vkd3d-proton (typically `WINEDLLOVERRIDES=dxgi=n,b` without `d3d12,d3d12core=n`).

### Changed
- The README now documents both [VI-DLL-Loader](https://github.com/outcome/VI-DLL-Loader) and manual installation, including the xmem-family Proton overrides and fork-specific DLL location.
- Added verified results for VIctory-xmem-RDNA3 and victory-linux-nvidia, and re-verified VIctory-xmem with v0.1.6.
- The README no longer links the taken-down VIctory source and the deleted VIctory-7900XTX fork.

## v0.1.5

### Fixed
- On forks that take more than 3 minutes before loading the game (VIctory-xmem preparing its pipelines), the mod gave up and patched nothing. It now waits up to 30 minutes.
- A hard dark band no longer covers the right side of very wide renders: the game's lighting stopped 4096 pixels from the left (5120x1440 and 7680x1080 with `disable_fsr = true`, or wider than 6144 with upscaling). The mod widens the game's lighting tiles, only for a render that wide; the area is now actually lit, which costs some GPU time.

## v0.1.4

### Fixed false virustotal detections
- A missing version info resource and unused standard-library code caused Bkav Pro (W32.Malware);
- Building the dll with the MinGW toolchain caused Google and Varist (W64/Kryptik.NZP.gen!Eldorado). It is built with the MSVC toolchain now.

### Fixed
- On screens wider than 16:9, the "LOAD SAVED GAME?" prompt is no longer stretched horizontally.
- On-screen prompts (such as a door or TV prompt) are no longer cut off near the edges of the screen with `disable_fsr = true`.
- On 4:3, the controller labels on Settings > Control Scheme no longer overlap the list, and the first tile on the pause menu's Progress tab is no longer cut off.

### Changed
- On screens narrower than 16:9 the UI is laid out at least 3840 wide, so it is a bit smaller than before (16:10 by 10%, 4:3 by 25%).

## v0.1.3

### Added
- **Game version check**: on anything but game v1.0.2.1 the mod logs `uw: invalid game version ...` and leaves the game alone. `ignore_gamever = true` patches anyway (every changed byte is still checked first).

### Fixed
- **Pause-menu map under UI scaling**: the cursor circle, icons and player marker are where they belong, follow panning, and markers are placed under the cursor.
- The map no longer jumps toward the top-left when switching 2D/3D while locked on the player.
- The map cursor ring is no longer offset on 4:3 and 16:10.
- Series S: the pause-menu map terrain is no longer stretched.
- Series S: crash on boot at 3440x1440.

### Known issues
- On-screen prompts can get cut off, then disappear, as they get close to the edge of the screen.
- On 4:3, the controller labels on Settings > Control Scheme overlap the list on the left.
- On 4:3, the first tile on the pause menu's Progress tab is cut off at the left edge.
- Some title cards and the intro cutscene are stretched on ultrawide.
- At 7680x1080, a lighting seam shows near the right edge in some outdoor cutscenes.
- game v1.0.2.1 only.

## v0.1.2

### Added
- **Automatic resolution** (`auto_res`, on by default): while `res_x`/`res_y` are empty, the game runs at your monitor's resolution, so a fresh install needs no setup.
- **Proper UI adjustment**: below 2160p the whole UI is laid out at 4K proportions, so the HUD, minimap, D-pad markers, pause menu, settings and help are the right size and in the right place on 16:9, 21:9, 32:9 and wider.
- **`hud_scale`** (0.8 - 2): makes the UI smaller or larger on top of that (`0.8` = 20% smaller, `2` = twice as large).
- **Native rendering** (`disable_fsr`): turns off the game's built-in upscaling (it renders at 2/3 of the resolution) for a sharper picture.
- **8K and very wide screens**: 7680x4320 (rendered natively) and 7680x1080 work. The output size, back-buffer pool, render-target heap and page pool grow when a resolution, native rendering or a scaled UI needs it.
- **Borderless fit or stretch**: `borderless_fullscreen = true` fits the picture to the monitor keeping its shape (black bars when the shapes differ), `stretch` fills the monitor.
- `CHANGELOG.md`, new README with previews for 21:9, 32:9, 64:9 and 8K.

### Removed
- **`patch_mode`**: the game is always patched in memory and its files are never touched. If an older version patched the game executable on disk, v0.1.2 puts the original back from `<executable>.exe.bak-uw` on its first start. A leftover `patch_mode` line in your ini is ignored.

### Fixed
- **The UI is now nearly flawless below 2160p**: in v0.1.1 the HUD, minimap and menus kept their native-pixel layout and came out oversized on 1440p and 1080p screens. Gameplay HUD, D-pad view, pause menu, settings, help and the boot screen are now laid out as the game intends at 4K. The pause-menu map is the one exception (see Known issues).
- Options missing from an older ini are inserted in their proper place with their comments, not appended at the end.
- Native rendering and large UIs no longer crash in the render-target heap.

### Known issues
- Pause-menu map below 2160p: the cursor circle and icons are drawn offset and don't follow panning. A fix is in progress.
- Some title cards and the intro cutscene are stretched on ultrawide.
- At 7680x1080, a lighting seam shows near the right edge in some outdoor cutscenes.
- game v1.0.2.1 only.

## v0.1.1

### Added
- `patch_mode` option: `memory` (default) leaves the game file untouched, `exe` edits it on disk. Fixes conflicts with tools that check the game exe (e.g. foxhound).
- An existing `uw-options.ini` gets any missing options appended (with comments); your values are never changed.

### Changed
- README: clearer install step (the dll goes next to `victory.exe`).

## v0.1.0

First release: a drop-in `dxgi.dll` for VIctory with any resolution (640x360 - 7680x4320, `res_x`/`res_y`), the real aspect in 3D and cutscenes, borderless fullscreen and an FOV multiplier (`fov_scale`).
