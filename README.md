# vodka-rdna

[![Discord](https://img.shields.io/badge/Discord-join-5865F2?logo=discord&logoColor=white)](https://discord.gg/UbvZsSkxz)
[![QQ group](https://img.shields.io/badge/QQ%20group-1137057759-12B7F5?logo=tencentqq&logoColor=white)](#community)

**English** · [简体中文](README.zh-CN.md)

[VODKA](https://github.com/skuza-oss/vodka) made to run on **AMD Radeon cards**. VODKA is skuza's fast fork of `larp`, the Xbox Series compatibility layer, and it supports NVIDIA only: on AMD it crashes while compiling shaders. This fork fixes that. It runs the Xbox Series version of the game on a Windows PC from **your own copy**.

> **This repository contains no game files, game assets, saves, caches, or proprietary SDK binaries.** Twelve replacement shaders in `shaders/replace`, also built into `vodka.exe`, come from VODKA and are derived from translations of the game's own shaders. You need your own copy of the game. The project is independent of the game's developer and publisher, and of VODKA's author.

## DualSense support in this fork

This fork carries the whole PS5 pad stack of [dualsense-ps5-parity](https://github.com/Chris346logo/dualsense-ps5-parity) 1.3 on top of vodka-rdna:

- Adaptive triggers and light bar: the PS5 effect objects the title applies through the pad class, 26 of 26 byte for byte
- Haptics: the title's `Haptics_PS5_Gain` with a 1.3 kHz Kaiser-window low pass (385 taps, 48 kHz), plus the R2 throttle notch, adaptive limiter, the PS5 motor split curve and vehicle engine haptics
- Pad speaker: PS5's Pad mix group with selector 6 (phone, incoming call, police radio)
- SDL-owned pad reports in parallel (`SDL_SendGamepadEffect`); the touchpad pans and pinches the map with one and two fingers

Builds are published on [this fork's releases](https://github.com/w-noah/vodka-rdna/releases) as `vodka-rdna-win64.zip` with `SHA256SUMS.txt`, and the launcher's updater reads only those. The neural rendering `vodka-nr-win64.zip` is published there too; extract it beside `vodka.exe`.

## Status

**Early, and tested on one card.** On an RX 7900 XTX (RDNA 3) the game starts, compiles all of its shaders, loads into the world and renders correctly, and ran for seven minutes without a fault.

- Not tested on any other card. RX 6000 and RX 9000 cards may need more work.
- The very first start, while pipelines were still being made as the world appeared, once ended with the driver resetting the card (`0x887A0006`). Starts after that ran clean. If it happens to you, start it again.
- The release has VODKA's launcher (`vodka-launcher.exe`), set to update only from this fork's releases, and `play.ps1` for starting from the command line: see [Quick start](#quick-start).
- Based on VODKA v0.6.1.

## Quick start

1. **Download** `vodka-rdna-win64.zip` from the [newest release](https://github.com/w-noah/vodka-rdna/releases) and extract it to a folder of its own, outside your game folder. To check the download, compare `Get-FileHash -Algorithm SHA256 .\vodka-rdna-win64.zip` with `SHA256SUMS.txt` from the same release.
2. **Update your AMD driver** (Adrenalin) if it is old.
3. **Start `vodka-launcher.exe`**, point it to your game folder, let it fetch the runtimes, and press **Play**. Use FSR, not the DLSS options. Or, from the command line instead: **open PowerShell in the extracted folder** (Shift + right-click the folder, "Open PowerShell window here") and run, with your own game folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\play.ps1 -Game 'D:\Games\YourGameFolder'
   ```

   When an update is available, the launcher shows the release notes in its update banner.

   The game folder is the one that holds `MicrosoftGame.config` and the executable it names. It is remembered, so later starts need only `.\play.ps1`.
4. **The first start**
   - It downloads VODKA's replacement shaders from [VODKA's own v0.6.1 release](https://github.com/skuza-oss/vodka/releases/tag/v0.6.1), and Microsoft's Direct3D 12 runtime and AMD FidelityFX from their publishers (`get-runtimes.ps1`, which checks each file against a pinned SHA-256; the launcher does the same on its Runtimes page). This repository and its releases hold no shader pack: only twelve of these shaders, with a fix for RDNA 4, are built into `vodka.exe` and used on AMD cards in place of the downloaded ones (`LARP_GUARDED_SHADERS=0` turns that off).
   - The release's `play.ps1` and the launcher keep the shaders in `shader-replace` beside `vodka.exe`.
   - Then the game window opens and compiles shaders and pipelines at the start screen. That took about 10 minutes on a Ryzen 7 9800X3D; expect up to 25. Press A (or Enter) at the start screen; the game goes on when the compiling is done.
   - If the game closes during this first start, run `play.ps1` again. What was compiled is kept, and later starts take under a minute.

**Options** of `play.ps1`:

| Option | Meaning |
| --- | --- |
| `-Console series-s` | The Series S profile: less card memory, for cards with 8 GB. Default `series-x`. |
| `-Resolution 2560x1440` | The output size. Default: the game's own (4K on Series X). |
| `-FrameRate 60` | The frame rate cap. Default 60. |

Upscaling, frame generation and the other settings are in the in-game **F10** menu and in `settings.ini` (see the guide below). On AMD use FSR; the DLSS options need an NVIDIA card. The launcher and `play.ps1` share one place for saves and settings, `%APPDATA%\app.vglalala.vodka-rdna\data` (or a `data` folder beside the game's exe, if there is one), and for caches, `%APPDATA%\app.vglalala.vodka-rdna\cache`.

**If something goes wrong**, open an [issue](https://github.com/w-noah/vodka-rdna/issues) with your card, driver version and `crashes.log` from the title's folder in that `data` folder.

**Or let your own AI work on it first.** The release's `vodka-rdna-fix` folder is a skill for an AI assistant: it collects the logs of each try, checks the usual causes, searches the game's ~400 `LARP_*` switches (most of them are in no menu) and tests them one at a time in the launcher. What it can't fix, it leaves as a ready-made issue and a zip of logs for us.

- Claude Code, Codex and other agents that run commands: copy the folder to your skills folder (Claude Code: `%USERPROFILE%\.claude\skills\vodka-rdna-fix`), or tell the agent "read `<release folder>\vodka-rdna-fix\SKILL.md` and follow it", and describe the problem.
- A chat app: upload `SKILL.md` and `switches.md`, describe the problem, and run the commands it gives you in PowerShell.
- Step by step, and which logs to send without an AI: `vodka-rdna-fix\HOW-TO-USE.md`.

## Community

- Discord: [discord.gg/UbvZsSkxz](https://discord.gg/UbvZsSkxz)
- QQ group: **1137057759**

## Performance on AMD

RX 7900 XTX, Ryzen 7 9800X3D, 32 GB. Series X, 1920×1080 output, no upscaler set, ray tracing on, 60 fps cap, frame generation off, warm caches. Each round is 120 s in the opening scene with the camera turning, after a 30 s settle, with every frame time recorded (`LARP_FRAMETIMES`). Measured on 2026-12-11.

| Round | Avg fps | 1% low | 0.1% low | Longest frame |
| --- | ---: | ---: | ---: | ---: |
| 1 | 41.1 | 36.5 | 34.9 | 29.0 ms |
| 2 | 41.1 | 36.3 | 34.2 | 29.8 ms |
| 3 | 42.5 | 37.7 | 36.1 | 28.8 ms |
| **Mean** | **41.6** | **36.9** | **35.1** | |

No frame took longer than 30 ms in any round. These figures are not comparable with VODKA's own NVIDIA figures below, or with other forks' published ones: the card, scene and settings differ.

## What was wrong on AMD, and what changed

VODKA never checked for an AMD card, so none of the workarounds larp's AMD builds carry were in it, and one of its own changes crashed AMD's driver.

- **The shader-compile crash** (`amdxc64.dll+0xe8f875`, every start). VODKA v0.4.7 gave every loaded view's size query a handle of its own. AMD's compiler crashed on three ray tracing resolve shaders built that way. Now only a buffer's size query gets one, as larp has it.
- **AMD workarounds, on when the card is AMD's** (from larp's AMD builds):
  - fences before the ray tracing structure builder's atomics (`LARP_BVH_FENCES`);
  - uniform descriptor indices read from the first lane in pixel shaders (`LARP_HEAP_FIRST_LANE`);
  - coherent UAVs across group barriers (`LARP_COHERENT_VIEWS`);
  - killed pixels leave at the kill (`LARP_NO_LIVE_QUADS`);
  - of those, every pixel goes on past the kill and the killed ones are discarded at the end, so foliage has no stepped outlines against the sky (`LARP_KILLS_GO_ON`, larp #3535; off by default on RX 6000 cards, where `all` turns it on; it also takes a list of shader hashes);
  - plain integer forms in place of bit-field and wide-multiply operations (`LARP_PLAIN_INTS`);
  - 32-lane forms for programs that do not translate for 64 lanes;
  - at most 8 pipeline workers, and the breakable-glass prepass left out (`LARP_AMD_GLASS_PREPASS=1` makes it).
  Each switch takes `0` or `1`; none changes anything on an NVIDIA card.
- **View heaps of 1,000,000 views** (`LARP_UNCAPPED_VIEWS=1` for the larger heap). The replacement shaders have that heap's slots built in; with the larger heap on AMD, larp's AMD builds found the world black.
- **Tools**: `LARP_FRAMETIMES=<file>` writes every time between presents; `LARP_PREPARE_ONLY` and `LARP_PREPARE_SAVE` find a shader the driver's compiler crashes on.

### Testing indirect lighting dispatches

For GPU hangs around indirect lighting work, set `$env:LARP_GUARD_RT_DISPATCH = '1'` before launch. This routes 21 selected compute programs through the existing GPU argument clamp. It adds a compute pass and can drop invalid or over-budget work. Check the log for `RT lighting dispatch guard recorded` and compare the same save with the variable unset. This diagnostic option is off by default and does not address invalid memory references.

For hangs inside indirect mesh draws (seen on RX 7900 XT), set `$env:LARP_GUARD_MESH_INDIRECT = '1'` before launch. Indirect mesh draws then go through the same clamp: a record over 65,535 groups runs empty and y and z are cut to 1. Check the log for `indirect mesh guard recorded`. Off by default.

Indirect argument and count-buffer ranges are checked against their source buffers before host execution. To disable this check for compatibility, set `$env:LARP_REJECT_INDIRECT_RANGES = '0'` before launch; pointer arithmetic overflow is still rejected.

## Requirements

- **An AMD Radeon card** with Direct3D 12, Shader Model 6.6 and hardware ray tracing. Tested on an RX 7900 XTX only. On NVIDIA, use [VODKA](https://github.com/skuza-oss/vodka) itself.
- Windows 10 or 11 x64 and an x86-64-v3 CPU with AVX2. On an AMD Zen 5 CPU (Ryzen 9000) the launcher starts `vodka-znver5.exe`, built for it with AVX-512; Settings → Advanced → Zen 5 Optimized Build turns that off.
- Microsoft Direct3D 12 Agility SDK 1.620.2 beside the executable, and AMD FidelityFX for FSR.
- Your own copy of the Xbox Series version of the game.

## Using it (from vodka's guide)

For starting the game, see [Quick start](#quick-start) above. The guide below is VODKA's own: file names such as `vodka-win64.zip` are VODKA's release's (here `vodka-rdna-win64.zip`), and the launcher updates from vodka-rdna's releases, not VODKA's. The NVIDIA parts (DLSS, Streamline, MFG-Unlocker, Reflex) do nothing on an AMD card; use FSR.

For a per-user Windows installation, download `VODKA-Setup.exe` and `SHA256SUMS.txt` from the same release. Compare the installer hash using `Get-FileHash -Algorithm SHA256 .\VODKA-Setup.exe` before running it. Choose a dedicated VODKA folder.

For a portable installation, download `vodka-win64.zip` and `SHA256SUMS.txt` from the same release. Compare the listed hash with the output of `Get-FileHash -Algorithm SHA256 .\vodka-win64.zip`, then extract the ZIP to a writable folder outside your game directory.

### GUI launcher

Keep `vodka-launcher.exe` beside `vodka.exe` and open it. Point it to your game folder, install the verified runtimes (including NVIDIA Streamline and built-in **MFG-Unlocker** for RTX 20/30/40 DLSS Frame Generation), customize your theme in **Settings → Game & Paths** (synced live to the in-game `F9` performance HUD, `F10` menu, and Compiling Pipelines banner via `LARP_OVERLAY_THEME`), remap controls in **Settings → Keybinds**, adjust your quick graphics settings on the Play screen, and hit **Play**. Settings auto-save directly to `settings.ini` and the launcher config, and the launcher automatically checks GitHub Releases for SHA-256-verified updates. The launcher uses Microsoft Edge WebView2.

**Settings → Advanced → Custom Environment Variables** includes diagnostic presets with their exact environment values and an explanation beside each button (below it on smaller windows). Click again to remove a preset; the two DRED modes are alternatives. These options are for troubleshooting and can reduce performance or change rendering.

### Command line

Open PowerShell in the extracted folder. This example downloads VODKA's replacement shaders (into `shader-replace`; `vodka.exe` needs them), the Direct3D runtime, DLSS, Streamline, MFG-Unlocker (for RTX 20/30/40 DLSS Frame Generation), FidelityFX, and SDL3. Use `-Components D3D12` for the Direct3D runtime alone. The downloader verifies pinned SHA-256 digests and saves upstream license terms beside them.

```powershell
.\scripts\get-runtimes.ps1 -Components Shaders,D3D12,DLSS,Streamline,MFG,FSR,SDL3
$env:LARP_DLSS_PATH = Join-Path $PWD.Path 'dlss'
$env:LARP_STREAMLINE_DIR = Join-Path $PWD.Path 'streamline'
$env:LARP_MFG_UNLOCKER = Join-Path $PWD.Path 'mfg\MFGUnlocker.dll'
$env:LARP_FSR_PATH = Join-Path $PWD.Path 'fsr'
$env:LARP_RESOLUTION = '1920x1080'
$env:LARP_FRAME_RATE = '60'
.\vodka.exe run 'F:\Games\Xbox Series Title\title.exe' --execute --console series-s
```

Run `.\vodka.exe config` to see the active data and cache paths. On Windows they default to `%LOCALAPPDATA%\larp\data` and `%LOCALAPPDATA%\larp\cache`. Set `LARP_DATA_DIR` and `LARP_CACHE_DIR` to use other locations outside the source checkout.

### Selecting the FSR frame generation provider

Set `$env:LARP_FSR_FG_VERSION = '3.1'` before launching to try a different interpolation provider without changing the FSR upscaler. The first matching version in the FidelityFX list wins. You can also specify an exact version such as `3.1.6`. Check the frame generation context line in the log for the version actually used.

This option does not enable frame generation. Enable FSR 2× in F10 to test it. If the requested provider is unavailable or refuses creation, the runtime logs a warning and uses the SDK default. Unset the variable or set it to `default` to restore automatic selection.

### Keeping the HUD separate at 4K with FSR frame generation

If the minimap or text distorts when the camera moves at 3840×2160, try `$env:LARP_4K_UI_PLANE = '1'` before launching. Enable FSR 2× as usual. The game renders the interface separately so the presenter can draw it over both the interpolated scene and the original scene. The log reports `FSR 4K: submitted generated scene with UI composited after interpolation` on the first successful submission. If the expected plane is missing, FSR skips interpolation for that frame.

This option reserves an additional 64 MiB for the title's back buffers at 3840×2160, plus the presenter's copy of the overlay. It stays active for the session even if you toggle FG off. Unset the variable and restart to restore the stock layout. Other output sizes keep their existing layout.

### Native DLSS Frame Generation on RTX 20/30/40/50 (Built-in MFG-Unlocker)

On NVIDIA RTX GPUs (including RTX 20/30/40 series), the launcher integrates [Universal MFG-Unlocker v1.7.3](https://github.com/dashdogy/MFG-Unlocker) directly alongside NVIDIA Streamline so you get **native DLSS Frame Generation (2×–4×) + NVIDIA Reflex** with much higher visual quality than FSR Frame Generation:

```ini
upscaler = dlss
upscaler_mode = quality
frame_generator = dlss
frame_generation = 2x
reflex = on
```

`upscaler_mode` takes `native` (DLAA: full resolution, Series X only), `ultra quality`, `quality`, `balanced`, `performance` or `ultra performance`.

FSR is also available for both upscaler and frame generator (`frame_generator = fsr`, `frame_generation = 2x`). The benchmark figures below count native rendered frames with frame generation disabled.

### Optional frame pacing

Frame-start pacing is on by default. Set `$env:LARP_EVEN_PACING = '0'` before launch to disable it. The selected cap stays in effect.

The original manual FSR scheduler has a separate option, `$env:LARP_FG_PACE_MADE = '1'` (off by default). It checks the first generated frame's GPU fence before scheduling the original frame. A late fence can delay the second presentation, so compare latency and displayed frame times as well as FPS.

### Adaptive pacing for manual FSR 2× (experimental)

For FSR frame generation at 2×, set these variables before launch and restart the game.

```powershell
$env:LARP_FSR_FG_PROXY = '0'
$env:LARP_FG_PACING = 'adaptive'
```

The manual path uses a separate DXGI queue for back-buffer copies and presentation. It estimates the interval between completed generated frames and delays the original frame's flip by roughly half that interval. One original may be pending. This can change latency. Compare displayed frame intervals in PresentMon under the same workload. The layer's own Present timestamps can be close together even when the display intervals are steady.

The adaptive queue requires the native swap chain with AMD's proxy, XeSS FG and Streamline inactive. It takes precedence over `LARP_FG_PACE_MADE` for manual FSR 2×. Disabling the AMD proxy can also change the selected FSR runtime version. Keep the same proxy and version settings for both tests. To restore the original scheduler, set `LARP_FG_PACING=default` or remove that variable and restart.

The queue is selected when the swap chain is created. It also owns back-buffer copies in menus and while FG is switched off in-game. Restart with the default pacing mode to restore the original queue.

### Neural Rendering (DLSS 5) on AMD (experimental)

Runs NVIDIA's DLSS 5 neural rendering network on the output of FSR or XeSS, on **RX 7000 and RX 9000** cards. Off by default. The network's D3D12 port is [DLSSNR-AMD](https://gitlab.com/mochizuki0323/DLSSNR-AMD) by mochizuki0323; this fork adds `vodka_nr.dll` around it (`native/nr`).

**No model is shipped.** The weights are NVIDIA's: you make them from an `nvngx_dlssnr.dll` of your own, version 310.9.16 or 310.8.0.

1. Download `vodka-nr-win64.zip` from the [release page](https://github.com/w-noah/vodka-rdna/releases) (1.4.2-pre.4 or later; the launcher's updater does not fetch it) and extract it beside `vodka.exe`, so that there is `nr\vodka_nr.dll`.
2. In that folder, run:

   ```powershell
   .\nr\dlssnr_extract_model.exe 'D:\path\to\nvngx_dlssnr.dll' .\nr\dlssnr-amd
   ```
3. Set **Upscaler** to FSR or XeSS and turn on **Neural Rendering (DLSS 5)**, in the launcher or the F10 menu. The menu's status line says what it costs, or what is missing.

| Setting (`settings.ini`) | Variable | Values |
| --- | --- | --- |
| `neural_rendering` | `LARP_NEURAL_RENDERING` | `off` (default), `on` |
| `neural_rendering_scale` | `LARP_NEURAL_RENDERING_SCALE` | `100%`, `75%`, `50%`: the network's resolution |
| `neural_reuse` | `LARP_NEURAL_REUSE` | `off`, `1`, `2`, `3`: frames rebuilt after each one the network runs on |

`LARP_NR_PATH` names another folder than `nr`. Turning it off gives its card memory back. What the network cannot run on stays as the upscaler made it.

**What it costs**, as GPU time a frame outside the game (RX 7900 XTX, 1920×1080, `nr_bench.exe`, 2026-12-18; the method and 1440p/4K are in [native/nr/BENCH.md](native/nr/BENCH.md)):

| Network | Mean | Card memory |
| --- | ---: | ---: |
| 100% | 9.4 ms | 826 MB |
| 75% | 5.6 ms | 649 MB |
| 50% | 3.3 ms | 489 MB |
| 100%, 1 reused frame | 5.7 ms | 1461 MB |
| 100%, 3 reused frames | 3.3 ms | 1461 MB |

Start with **75%**. Frame reuse trades card memory for frames per second too, but its frames are uneven (about 10 ms, then 1 ms) and fast motion looks worse.

**In the game**, at 1920×1080 native with FSR on an RX 7900 XTX, one run each over remote desktop, so a first impression and no more (2026-12-18):

| Network | Average FPS |
| --- | ---: |
| Off | 52 |
| 100% | 35 |
| 100%, 1 reused frame | 41 |
| 100%, 3 reused frames | 46 |

**Colours:** an earlier note here said frame reuse made the picture bluer. That came from comparing separate runs whose camera pointed elsewhere. On one fixed picture, reuse changes the average colour by about 1% at most, and switching it during one run in the game showed no shift either (2026-12-18).

**With XeSS:** one 90-second run at 1920×1080 native, 100%, averaged 37 FPS with no errors.

**Not tested yet:** frame generation with the network, upscaling from a lower resolution with it, frame reuse after XeSS, other scenes, and any card but the RX 7900 XTX.

### PC Setup

The launcher's **PC Setup** page (opened once on first start) checks the usual causes of crashes and low frame rates: pagefile, NVIDIA shader cache profile, which GPU runs `vodka.exe` on PCs with two GPUs, hardware-accelerated GPU scheduling, driver version, game files, controller remappers, overlays, RAM and disk space, plus settings for your card's VRAM. **Apply all recommended** fixes them in one go (pagefile and GPU scheduling ask for administrator approval and a restart). Coming from LarpCity? The same page finds your LarpCity saves and imports them, backing up VODKA's own saves first.

### Mods

`.dll` and `.asi` mods in a `mods` folder beside `vodka.exe` load before the game starts (ported from LarpCity). `.asi` files beside ViceHook (`vicehook.dll`) are left to it. `LARP_MODS_DIR` adds another folder, `LARP_NO_MODS=1` turns loading off. Mods run with full access to your PC: only use ones you trust.

### Ultrawide (built-in VI-Ultrawide)

Turn on **Ultrawide** in the launcher's Graphics page (or set `LARP_ULTRAWIDE=1`) to play at your monitor's own resolution: 21:9, 32:9 or any other shape, with the HUD and menus laid out for it and the loading art fitted. It is [VI-Ultrawide](https://github.com/outcome/VI-Ultrawide) by **outcome**, built into `vodka.exe` (no `dxgi.dll` needed). Its options (a fixed `res_x`/`res_y` instead of the monitor's, `fov_scale`, `hud_scale`, `disable_upscaling`, ...) are in `ultrawide\uw-options.ini` beside `vodka.exe`, created on the first start with it on. Off by default; 16:9 players need nothing.

**16:10 monitors:** pick a 16:10 size in the launcher's Resolution list (3840x2400, 2560x1600, 1920x1200, 1680x1050 or 1280x800), or set `LARP_RESOLUTION` to one. The title's own mode list is 16:9 only, so these sizes start VI-Ultrawide's resolution, aspect and UI patches at the size you picked, with or without the Ultrawide toggle. `uw-options.ini` is not used with a 16:10 Resolution; VODKA sizes the back buffers and memory pools for the 16:10 output itself. Going back to a 16:9 size or Auto later is fine: a 16:10 size the game saved is put back to the 16:9 size inside it when the patches are not on.

The built-in port includes VI-Ultrawide **v0.1.11**. With Ultrawide on, `safezone_min_x` defaults to **0.5**, including in older files where it is missing or blank, so **Display → Safe Zone** can bring the HUD toward a centered 16:9 area on a 32:9 screen. This is VODKA-RDNA's default, not upstream's: set `safezone_min_x = 0.93` to retain the game's horizontal floor. Explicit values are preserved. `safezone_min_y` stays at the game's floor unless set; both options accept 0.1–0.93. Restart the game after editing the options.

### Native PC Keyboard & Mouse Controls

VODKA ships with native 1:1 raw mouse aiming, context-aware per-seat driving/boat/aircraft controls, surgical native RAGE actions (`H` headlights, `G` quick throw/detonate, `X` swap camera shoulder, `Ctrl` underwater dive, `RMB` drive-by aim without braking, scroll-wheel weapon switching, 0 ms minigame right-stick detection), PC keyboard key-cap / PlayStation button prompts, and a live in-game **`F10 → Controls`** editor (ported from `CNF-Mouse-Keyboard`, `Night6767/NativeKeyboardandMouse`, `Darner`, and `larpcity/larp`, GPL-3.0-or-later).

> **In-game preset:** Set the game's in-game controller scheme (**Pause → Settings → Controls**) to **`Classic`** (the game's stock default on fresh saves) so `Shift` = Sprint, `Ctrl` = Crouch, `Space` = Jump/Handbrake, `R` = Reload, `Q` = Cover, and PC key-cap prompts match out of the box.

- **Live hotkeys:** `F5` Force On-Foot toggle · `F6` cursor lock/unlock · `F7` First-Person View · `F8` cycle vehicle camera auto-center (`auto` 1.5 s / `off` / `on`) · `[` / `]` live AimSensitivity · `F9` performance HUD · `F10` settings & live Controls · `Alt+Enter` borderless fullscreen toggle.

On game build 1.0.2.1, the camera menu also has a first-person prompt. Set `LARP_NO_FIRST_PERSON_PROMPT=1` before launch to disable the native prompt hooks and use the original F7 and F10 first-person controls instead.

### Deferring upscaler changes

If changing upscaler or render scale in F10 causes a device reset during play, try `$env:LARP_DEFER_UPSCALER_RESET = '1'` before starting the game. F10 still saves both choices, but marks them for the next launch. Restart to apply them. Frame generation and unrelated live options keep their usual behavior.

Leave this variable unset for normal live switching on supported setups. This workaround only avoids the in-session resize. It cannot prevent device loss during other GPU work.

### Post-Processing & Screen Effects

In **Settings → Graphics → Post-Processing & Screen Effects** (also in `settings.ini` and the in-game `F10` menu), you can toggle:

- **Motion Blur** (`motion_blur`) — camera and object motion blur.
- **Depth of Field** (`depth_of_field` / `LARP_DEPTH_OF_FIELD=0`) — *experimental*; disables depth-of-field blur so everything stays in focus.
- **Vignette** (`vignette` / `LARP_VIGNETTE=0`) — *experimental*; disables final-pass corner darkening (re-translates only the ~13 composite shaders on next launch).
- **Aim & Speed Vignette** (`aim_vignette` / `LARP_AIM_VIGNETTE=0`) — *experimental, build 1.0.2.1*; disables the extra dark vignette and exposure shift while aiming or driving fast.
- **Dark Screen Edges** (`dark_edges` / `LARP_DARK_EDGES=0`) — *experimental, partial*; disables the dark top/bottom/side screen gradients in both the composite and local-exposure grid.
- **Heat Haze** (`heat_haze` / `LARP_HEAT_HAZE=0`) — *experimental*; takes the built-in zero-heat-haze skip path in `PS_EarlyComposite_HeatHaze_*` and `CS_*ApplyDiffusionInScattering_HeatHaze`, removing heat shimmer distortion while keeping sky and atmospheric scattering intact.

All five shader/hook toggles default to **On** (leaving the title's look and full shader cache untouched until toggled off).

## vodka's own measurements (NVIDIA)

These are vodka's figures on an RTX 3070, kept for reference. For AMD, see [Performance on AMD](#performance-on-amd).

Measured on an **RTX 3070 8 GB** + **Ryzen 5 7600 (6C/12T)**, Xbox Series S preset, **1920×1080**, **DLSS Quality (Preset K)**, **Hardware Ray Tracing ON**, **Native / Frame Generation OFF**, 8 subrender workers, warm caches:

### VODKA v0.4.0 vs LarpCity `v1.2.6-rc.2` (Back-to-Back Warm Runs, `-NoCardTimes`)

| Benchmark | **VODKA v0.4.0** | LarpCity `v1.2.6-rc.2` (`06c7b857`) | Gain |
| --- | ---: | ---: | ---: |
| **City — Median (120 s open world)** | **`30.4 fps`** (`33.0 ms`) | `25.4 fps` (`39.4 ms`) | **+19.7%** (`+5.0 fps` / `-6.4 ms`) |
| **City — Matched Draws (`8.4k–9.1k`)** | **`29.8 fps`** | `26.0 fps` | **+14.6%** (`+3.8 fps`) |
| **City — 1% Low (p99 frametime)** | **`23.4 fps`** (`42.8 ms`) | `20.4 fps` (`49.1 ms`) | **+14.7%** (`+3.0 fps`) |
| **City — CPU Frame Prep** | **`3.9 ms`** | `6.3 ms` | **-38.1%** (`-2.4 ms`) |
| **Prologue — Median (best of 2 `rc.2`)** | **`47.0 fps`** | `43.2 fps` | **+8.8%** (`+3.8 fps`) |
| **Prologue — 1% Low (p99 frametime)** | **`36.2 fps`** | `33.0 fps` | **+9.7%** (`+3.2 fps`) |
| **Prologue — Peak VRAM** | **`6,122 MB`** | `6,414 MB` | **-292 MB** |

### Deterministic Prologue Cutscene (Historical Progression, `-NoCardTimes`)

| Metric / Draw Band | Original `cnf` v2 (`ce75e9b`) | **VODKA v0.2.2** | **VODKA v0.3.0 (Fat LTO + PGO)** | Gain vs `cnf` v2 |
| --- | --- | --- | --- | --- |
| **Overall Median FPS** | `40.20 fps` (`25.60 ms`) | `49.70 fps` (`20.10 ms`) | **`49.70 fps`** (`20.10 ms`) | **+23.6%** (`-5.50 ms`) |
| **Overall Mean FPS** | `36.34 fps` | `45.59 fps` | **`47.11 fps`** | **+29.6%** |
| **500–2000 draws** (interior / close-ups) | `43.80 fps` (`23.90 ms`) | `52.50 fps` (`19.10 ms`) | **`55.20 fps`** (`18.10 ms`) | **+26.0%** (`-5.80 ms`) |
| **3000–4500 draws** (heavy outdoor / water) | `27.60 fps` (`36.20 ms`) | `35.90 fps` (`27.80 ms`) | **`38.60 fps`** | **+39.9%** |
| **4500–7000 draws** (peak complexity) | `31.50 fps` (`31.70 ms`) | `35.90 fps` (`27.80 ms`) | **`36.90 fps`** | **+17.1%** |
| **Time to World Entry** | `60.5 s` | `52.4 s` | **`42.4 s`** | **-29.9%** (`-18.1 s`) |
| **Peak VRAM** | `7511 MB` | `7428 MB` | **`6415 MB`** | **-1096 MB** |

### Apples-to-Apples Same-Path `v0.2.2` → `v0.3.0` Progression (`LARP_CARD_TIMES=1`, `-Fast`)

| Build (same binary path & warm cache) | Overall Median | Mean | 1% Low | CPU Prep Median | `500–2000` draws | `3000–4500` draws |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **VODKA v0.2.2** baseline | `38.70 fps` (`26.00 ms`) | `39.67 fps` | `25.40 fps` | `6.20 ms` | `49.50 fps` (`22.00 ms`) | `30.20 fps` |
| **VODKA v0.3.0 (Fat LTO + PGO)** | **`50.00 fps`** (`20.00 ms`) | **`47.14 fps`** | **`33.40 fps`** | **`3.00 ms`** | **`55.70 fps`** (`18.40 ms`) | **`37.60 fps`** |
| **Net `v0.3.0` Gain vs `v0.2.2`** | **+11.30 FPS (+29.2%)** | **+7.47 FPS** | **+8.00 FPS (+31.5%)** | **-3.20 ms (>2×)** | **+6.20 FPS (-3.60 ms)** | **+7.40 FPS (+24.5%)** |

### Open-World City Stress Test (`v0.3.0`, 15 s warmup + 120 s measurement, `-NoCardTimes`, 7000+ draws)

- **Overall:** **`33.00 fps` median** (`30.30 ms`), **`32.96 fps` mean**, **`48.4 s` world entry**, **`5867 MB` peak VRAM** (with NVIDIA DXCache trimmer reclaiming up to **~3.0 GB** of system RAM working set and `sendprep` gaining up to **1.29 ms/frame** of CPU/GPU overlap).
- **By draw band:** `3000–4500`: **`37.70 fps`** · `4500–7000`: **`33.10 fps`** · `7000+`: **`32.00 fps`** (`31.30 ms`).

In addition to Sprints 1–8 (which cut D3D12 command-list submissions from **152.5 to 78 lists/frame** and stripped >28,000 static DXIL instructions while keeping bit-exact unfused `SV_Position` invariance), `v0.3.0` adds Fat LTO + Prologue/City PGO (`x86-64-v3`), `RaytraceVBuffer` release-counter removal & `RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES` across 81 compute RT shaders, VRAM `LiveSlab` + `PREFER_FAST_TRACE` DXR acceleration, lock-free descriptor & region hot paths, 8 GB VRAM size-segregated heaps + `ownedslab` + `placeline`, split `sendprep` submissions, the complete **Gimzzy v3.0.0** audio-crackling and RAM/VRAM leak fix pack, and `larp-shader` exact mesh output counts & native f16/interp fixes. See the [changelog](CHANGELOG.md) for full details.

### Offline shader prewarming

To prepare shaders and recorded game pipelines before launching (also used by **Prepare Shaders** and automatic first-start preparation in the GUI launcher):

```powershell
.\vodka.exe prepare-shaders 'F:\Games\Xbox Series Title' --pipelines
```

Pipeline replay runs alongside shader preparation with a shared worker limit. Lazy mode prepares the recorded startup compute and previously used graphics pipelines; full mode prepares the full list. Replay needs a recorded pipeline list from a previous game run or the release and the game's settings. If either is unavailable, shader preparation continues and reports that pipelines were not prepared. Keep the same executable, GPU, driver, settings and cache for play. The game may still load cached pipelines at startup and compile new ones during play.

If the list or settings are missing, play once to record them, then run **Prepare Shaders** again. Automatic preparation runs only on a first start or when the release ships a new pipeline list, so an unavailable replay never blocks or repeats on Play. Set `LARP_PREPARE_PIPELINES=0` to skip pipeline replay and keep shader translation.

## Diagnosing long frames

Keep the shader cache when updating. The first launch can take longer while VODKA refreshes the pipeline manifest. It loads previously used pipelines and shadow casters while there is enough free RAM and Windows commit space.

Launcher updates keep compatible shader and pipeline entries and merge newly shipped pipeline lists. To restore clear-on-update behavior, set `LARP_CLEAR_SHADER_CACHE_ON_UPDATE=1` in the launcher's environment before updating; only the cache's `shaders/` and `pipelines/` directories are cleared.

The log reports frame intervals of 65 ms or more after startup. Search for `hitch: frame interval` and `DLSS frame generation: paused`. Times are in milliseconds. The preparation, wait and presentation counters can overlap, so adding them can overstate the delay.

Optional environment variables for troubleshooting are listed below. Restart the game after changing one.

| Variable | Effect |
| --- | --- |
| `LARP_HITCH_MS=100` | Log frames of 100 ms or longer. Set to `0` to disable these reports. |
| `LARP_THIN_PRIORITY=demand` | Default. List translator threads run at normal priority and are raised only while the game waits on them. `above` keeps them raised all the time (the behavior before this change); `normal` never raises them and restores the Windows power policy. |
| `LARP_THIN_BOOST=highest` | Raise an awaited translator above the game's own threads instead of level with them. |
| `LARP_DSTORAGE_YIELD_MS=4` | While the game waits on list translators, decompression workers pause up to this many milliseconds (20 at most) between reads. Off by default. |
| `LARP_HEAP_PASS_HELPERS=0` | Remake heap buffer views on the pass's own thread only. A number sets the helper thread count (default: half the CPU cores, 2–6). |
| `LARP_VIEW_STRIPES=0` | Use one lock for all buffer views instead of striped locks. |
| `LARP_BG_ECORES=0` | Disable background efficiency-core placement on hybrid CPUs. |
| `LARP_IN_WORLD_PIPELINE_WORKERS=2` | Limit pipeline workers after startup to two, capped by the startup worker count. |
| `LARP_LAZY_PIPELINES=1` | Skip replay of the full pipeline list. Compute, bake, cull and previously used graphics pipelines still load at startup. Leave Lazy Pipeline Compilation off for the smoothest first visit to a scene. |
| `LARP_PIPELINE_BANNER=startup` | Show compilation progress only during startup. The launcher's hide option still takes precedence. |
| `LARP_KEEP_GRAPHICS_PIPELINES=base` | Keep extra base pipelines in RAM. `all` adds quad variants. Both can increase startup time and memory use. Extra retention stops below 4 GiB of physical or commit headroom. Leave unset for selective preloading. |
| `LARP_RR_PREWARM_SR=0` | Skip early creation of the fallback upscaler on high-memory GPUs. |
| `LARP_DLSS_KEEP_SR=0` | Release Super Resolution while Ray Reconstruction is active to conserve VRAM. A transition can take longer. |

Scheduling, pipeline retention and long-frame diagnostics incorporate work from [recompdev/Tequila v0.1.0](https://github.com/recompdev/tequila/tree/b1bafc74a939a183e36f98b175cb277c15a50b1f) under the GNU GPL.

## Build from source

Install Rust via rustup, Visual Studio Build Tools with the C++ x64 workload and Windows SDK, and an x64 DirectX Shader Compiler. This checkout specifies its Rust toolchain in `rust-toolchain.toml`. The packaging script looks for DXC in `DXC`, the Windows Kits, the Vulkan SDK under `C:\VulkanSDK`, and PATH, in that order. Set `DXC` explicitly if you need a specific compiler version.

```powershell
.\scripts\build-release.ps1
```

The script builds `vodka.exe` with `-C target-cpu=x86-64-v3` and `vodka-znver5.exe` with `-C target-cpu=znver5` (in `<TargetDir>\znver5`; `-NoZen5` leaves it out), and writes `dist\vodka-rdna-win64`, its ZIP, and `dist\SHA256SUMS.txt`. The replacement shaders are not part of it, but for the twelve built into the executables (`apps/larp/src/guarded.rs`): `scripts\shader-pack.sha256` lists VODKA v0.6.1's, which the launcher and `play.ps1` download. Use `-TargetDir` to choose the Cargo output location or `-SkipBuild` to repackage an existing compatible release build. To run a source build, extract the resulting ZIP outside the checkout and follow the quick start.

For a launcher build, install Node.js, pnpm, and WebView2. In `launcher\`, run `pnpm install` and `pnpm tauri build`. The packager bundles the launcher as `vodka-launcher.exe` when available.

For releases, build from the intended release commit with `.\scripts\build-release.ps1` without `-SkipBuild`, then open `vodka-launcher.exe` from the generated package and check that the navigation wordmark and Windows window title say VODKA-RDNA. Publish the verified package and its matching `SHA256SUMS.txt` through the usual release process. Merging a branding change alone does not update an installed launcher; users receive it after a release containing it is installed or offered by the updater.

## License and credits

vodka-rdna is licensed under **GPL-3.0-or-later**, as VODKA is. Third-party source retains its upstream notices. Publish each binary release alongside equivalent access to the complete corresponding source for that exact build at no additional charge, including its build scripts, shader sources, and launcher sources when applicable. See [LICENSE](LICENSE) and [GPLv3 section 6](https://www.gnu.org/licenses/gpl-3.0.html#section6).

- **VODKA**, by skuza and contributors, is what this fork is: everything here but the AMD changes above is theirs. [skuza-oss/vodka](https://github.com/skuza-oss/vodka).
- **larpcity/larp**'s AMD builds and **iceboerg00/larp-amd** provided the AMD workarounds ported here. [larpcity/larp](https://github.com/larpcity/larp).
- **DLSSNR-AMD**, by mochizuki0323 (MIT), is the neural rendering network on AMD cards that `vodka_nr.dll` is built from; its RDNA 3 kernels build on **mauri870**'s DLSSNR-RDNA3 and **TheAutomatic**'s work, and its HDR handling is **RenoDX**'s (MIT). [DLSSNR-AMD](https://gitlab.com/mochizuki0323/DLSSNR-AMD).
- **VIctory**, by Marvisak and contributors, provides the original Xbox Series compatibility layer. [VIctory](https://github.com/Marvisak/VIctory).
- **XCL**, by ivall and contributors, served as a reference for title behavior. The resulting fixes were written in VIctory's code. [XCL](https://github.com/ivall/xcl).
- **Darner**, by TrustNo1 and contributors, provided mouse and keyboard bindings, 1:1 mouse look, map and menu hooks, and post-processing shader/hook strips (`depth_of_field`, `vignette`, `aim_vignette`, `dark_edges`, originally by way of VIda and ZiZc3's VI-Patch) ported from `v2026.12.04.01`. Darner also provided the benchmark baseline.
- **larp (CNF build)** and its contributors provided the direct source base for this fork.
- **Community Enhanced larp** (`gamingwithhomie/larp`) and its contributors provided several ported correctness, stability, performance, and screen-effect toggles (save recovery, indirect-record validation, BC7 dictionary decoding, GPU buffer sync/readback, `Wait32BitValueX` mask, Chapter 1 hang fix, upload deduplication, VRAM/RT/query optimizations, and PR #591 screen-effect wiring). [gamingwithhomie/larp](https://github.com/gamingwithhomie/larp).
- **VI-Ultrawide**, by outcome, provides ultrawide and any-resolution support with a scaled HUD (v0.1.9, built in as `crates/larp-ultrawide`). [outcome/VI-Ultrawide](https://github.com/outcome/VI-Ultrawide).
- **Universal MFG-Unlocker** (`dashdogy/MFG-Unlocker`), downloaded on demand with pinned SHA-256 verification by the launcher and `scripts/get-runtimes.ps1`, unlocks native Streamline DLSS Frame Generation on RTX 20/30/40 GPUs. [dashdogy/MFG-Unlocker](https://github.com/dashdogy/MFG-Unlocker).
- **OceanDrive**, by SpaYco and contributors (GPL-3.0), provided async depth-tested geometry / depth-only / shadow / quad-mask PSO compilation, slow PSO stall diagnostics, Series S native TAAU upscaler fallback, and automatic NVIDIA shader-heap profile setup. [OceanDrive](https://oceanport.site/SpaYco/OceanDrive).
- **Upstream `larpcity/larp`** contributors (GPL-3.0-or-later) provided dozens of ported CPU/GPU/DXR/shader/correctness improvements integrated across `v0.3.0`–`v0.4.0` (including `#930`, `#1017`, `#1092`, `#1127`, `#1140`, `#1400`, `#1403`, `#1418`, `#1432`, `#1436`, `#1437`, `#1444`, `#1447`, `#1459`, `#1465`, `#1477`, `#1526`, `#1549`, `#1585`, `#1640`, `#1679`, `#1684`, `#1700`, `#1712`, `#1713`, `#1716`, `#1717`, `#1719`, `#1735`, `#1755`, `#1769`, `#1774`, `#1818`, `#1820`, `#1837`, `#1860`, `#1864`, `#1874`, `#1965`, `#2458`, `#3096`, `#3121`, `#3145`, `#3251`, `#3531`). [larpcity/larp](https://github.com/larpcity/larp).
- **GIMZZY** (`GimzzyLarpSrcV3.0.0`, GPL-3.0-or-later) provided the audio crackling fix suite (MMCSS `"Pro Audio"` + `THREAD_PRIORITY_TIME_CRITICAL`, x86_64 MXCSR FTZ+DAZ denormal flushing, 60 ms XMA decoded-ahead lead buffer, pooled XMA/Opus buffers, non-blocking refill, 50 ms dry-hold), RAM/VRAM leak & settle-hitch cures (`drivercache` NVIDIA DXCache working-set trimmer, `sweepfree`, `cardwait`, placed-view shape ring & descriptor normalization), GPU overlap/RT improvements (`sendprep`, `placeline`, `cullfirst`, `LARP_RT_FAST_TRACE`), and `larp-shader` passes (`meshexact`, `interphigh`, `f16native`).
- **DropItLikeItsHot** (`RicerBoy/DropItLikeItsHot`, GPL-3.0-or-later), **MiniXS** (`Androtim/MiniXS`, GPL-3.0-or-later), and **Boxon** (`CaullenOmdahl/Boxon`, GPL-3.0-or-later) provided `LARP_FILLED_LEVELS` (`#764`), the `descriptor::remake` / `with_host_or_pending` fixes (`#469`/`#471`), 64-way address-striped `watch.rs` + 4 KiB dirty tracking + 2 MiB `cold_skip` + hybrid `frame.rs` spin-sleep + dynamic MMCSS `"Games"` worker boost (`MiniXS #482`).
