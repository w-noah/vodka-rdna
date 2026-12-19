# Changelog

## 1.4.2-ds.1 — DualSense Parity 保持 parity 1.3（上游 v1.4.2 正式版全量并入，含 NR 神经渲染）

> 本 fork 版 **1.4.2-ds.1**：上游 v1.4.2-pre.2 之后的 pre.3、pre.4 与正式版 v1.4.2 全部并入（AMD 着色器提速、RDNA 4 ray-query 崩溃修复、十二个替换着色器内建进可执行文件、画质修复、Prepare Shaders 预编译游戏管线、FSR 4/3.1 版本选项、XeSS 帧生成在非 N 卡默认、VI-Ultrawide 0.1.11、native/nr 神经渲染），DualSense Parity 保持 parity 1.3 不变（SDL 独占手柄、扳机/灯条/扬声器/PadHaptics、R2 notch、自适应限速、PS5 震动曲线、引擎触觉、触摸板地图手势）。
>
> 上游换了着色器翻译器与十二个替换着色器，更新后请先在启动器里跑一次 **Prepare Shaders**，否则第一次进游戏会明显变慢。
>
> 神经渲染需要另下本版附带的 `vodka-nr-win64.zip`（解到 `vodka.exe` 旁），模型仍要自己用 `dlssnr_extract_model.exe` 从本机的 nvngx DLL 提取，包内不含任何 NVIDIA 文件。


## 1.4.2-pre.2 — CPU-sized compile workers, launcher CPU display, memory savings from the jaxe fork, RX 9000 memory tuning

Everything merged into main after 1.4.2-pre.1.

- **Compile workers sized by CPU model (#236)**: a new CPU profile (`larp_core::cpu`) reads the CPU's vendor, family and model, core design (Zen 1 to Zen 5, Intel Skylake to Arrow Lake), performance and efficiency cores and SMT (`GetLogicalProcessorInformationEx`), and rates its compute in Zen 3 core equivalents. Pipeline workers (while the game runs, at the start menu, and in play) and `prepare-shaders` / `translate` threads now come from it instead of the logical processor count alone:
  - A hybrid Intel CPU leaves 4 performance-core threads to the game and compiles on the rest.
  - In play, background compiles are capped by compute (1 to 4; 2 on a 6-core Zen 3, as before), with one more on a hybrid with 4 or more efficiency cores.
  - Shader preparation uses every thread on a CPU fast enough per core, three quarters on an older one.
  - Every count stays at 24 or fewer; the RAM cap (#239) and the limit of 8 on AMD cards still apply.
  - A CPU it does not recognise keeps the old counts, and `LARP_CPU_PROFILE=off` forces them. `LARP_IN_WORLD_PIPELINE_WORKERS` and `LARP_PIPELINE_WORKERS` still override.
- **Launcher shows the CPU (#236)**: Play shows the CPU model, its compute class (entry-level, mid-range, high-end or enthusiast) and figure beside the GPU, with the core design and P/E cores in the tooltip, and the session log records them. Simplified and Traditional Chinese labels.
- **Memory savings from the jaxe fork (#233)**:
  - **Packed small copies** on AMD cards with under 17 GiB budget: copies of 192 KiB or less go four to a 256 KiB heap instead of one committed buffer each (`LARP_PACK_COPIES=1/0`).
  - **Residency priorities**: under VRAM pressure Windows evicts streamed textures and upload memory first, render targets and UAV buffers last (`LARP_RESIDENCY_PRIORITY=0` turns it off).
  - Alias-pool host copies share memory on cards up to 16 GB (was 10 GB).
  - The pager no longer scales down categories of 64 MiB or less (that stopped the map from finishing loading), and on cards under 10 GB its automatic target stays at a quarter of the card's memory or more (at most 1536 MiB).
  - **Memory saver** on PCs with 24 GiB of RAM or less: idle loose copies are let go after 5 s / 3 s instead of 10 s / 5 s (`LARP_MEMORY_SAVER=1/0`).
  - **BCPack decoded in 256-block strips** into a fixed 8 KiB buffer, no longer the whole mip's records (1.5–2× its size). Output is byte-identical; the decoded-texture cache rebuilds once.
- **Tiered kept-mip store (#233, opt-in)**: `LARP_SMART_TRIM=1` frees at most max(heaps/4, 256 MiB) per trim and drops textures of 256 KiB or less last; `LARP_VIEW_RESIDENCY=1` drops fine textures unseen for 60 frames while keeping coarse bands, probe and small textures. With both off the store behaves as before.
- **RX 9000 memory tuning on by default (#233)**: on an RDNA 4 card, Play sets `LARP_SMART_TRIM=1` and `LARP_VIEW_RESIDENCY=1`; the player's own environment or custom variables still win. PC Setup has a "Memory tuning (RX 9000)" row.

## 1.4.2-pre.1 — Zen 5 build, cache-v06 packfiles, VRAM paging-stall guards, menu input during startup compile, Photo Mode screenshots

Everything merged into main after 1.4.1.

- **Zen 5 build (#207)**: the release now carries `vodka-znver5.exe` (`-C target-cpu=znver5`, AVX-512) beside `vodka.exe` (`x86-64-v3`). The launcher starts it only on an AMD family 1Ah or later CPU that has every feature `znver5` needs, with OS support; Intel, Zen 4 and a Zen 5 with AVX-512 off get `vodka.exe`. **Settings → Advanced → Zen 5 Optimized Build** (on by default) turns it off. Shader preparation, PC Setup, the GPU preference fix and bug reports use the program Play starts. The updater stops cleanly before writing anything while either build runs.
- **cache-v06 packfiles (#217)**: translated shaders and pipeline blobs are stored in two files per store (`shaders/shaders.{data,index}`, `blobs/blobs.{data,index}`) instead of tens of thousands of loose files, so starts no longer list or open every file and an antivirus scans far fewer. Old loose entries are taken in once by a background thread, and until that finishes a lookup still reads the loose file, so the first start after updating does not recompile. Data is synced before the index names it, a torn or damaged record is cut off or remade, and a second process (the launcher preparing shaders while the game runs) opens the packs read-only. A put never waits for a disk sync. `LARP_CACHE_PACK=0` keeps the old file-per-entry layout.
- **VRAM paging stalls on 8–10 GB cards (#213, #214)**:
  - Waits for a texture to be paged into VRAM now go in 50 ms beats, end on device removal, and are counted and logged as paging stalls. On a card at or past its target, a stall raises the streaming pressure at once and the next sweep releases every empty card heap (`LARP_PAGING_SHED=0` turns this off). The trim is done at frame start, outside the wait's locks.
  - A panic in a texture read worker no longer leaves later textures waiting forever: the read is marked done with no copy, and the drain warns past 2 s.
  - Over the card's target, fragmented streaming heaps are compacted from 192 MiB of slack (was 384 MiB) with the default 128 MiB block, and a scan that moves nothing waits eight frames before the next.
- **Warm-start preload capped by card memory (f48ed069)**: preloaded pipelines stop once the card's use passes six tenths of its budget; the rest load on demand. After long sessions this kept 8–12 GB cards from moving the world into system memory and losing the device (`0x887A0006`) when FSR frame generation started on a warm start. The launcher's safe-next-start marker is now taken when Play reads it, so one safe start no longer keeps frame generation off on every later start.
- **Menu input during startup compilation (#193)**: the first menu takes controller, keyboard and mouse input while pipelines compile, when the render-phase wait is installed (the world still waits for its pipelines). Ported from VODKA v0.6.3. `LARP_MENU_INPUT_HOLD=1` restores the old hold.
- **Bounded GPU constant buffer pool (#173)**: small constant copies start in 256 KiB slabs, and unused slabs are shared across command lists once their GPU work is finished, with at most 32 MiB kept spare. Adapted from [VODKA v0.7.2](https://github.com/skuza-oss/vodka/commit/60e4ffd275b137d62f52967b6cead63df72a98d3).
- **Photo Mode screenshots (#175)**: taking a picture saves the next presented frame as a full-size PNG in `Pictures\VODKA Screenshots`, without the layer's overlay, instead of "Screenshot not saved". 8-bit (SDR) frames only for now.
- **XeSS frame generation on Auto (#212)**: XeSS frame generation counts as present only when `libxess_fg.dll` and `libxell.dll` are actually in the XeSS folder, so Auto no longer picks it on a machine without the files.
- **FSR Ray Regeneration probe (#208)**: with `LARP_RAYREGEN=1` the start loads AMD's denoiser (`amd_fidelityfx_denoiser_dx12.dll`), creates a test context and logs whether it runs on this card (RDNA 4 only). Nothing is denoised yet.
- **Other**: the second owned add-on toggle is now "Add-on Pack" and starts off once (the old setting is not carried over); remaining game-specific names removed from the code and docs; four tests that failed on Windows dev machines fixed; CI also sweeps fork PRs for review.

## 1.4.1 — RT hang fixes, 8–10 GB VRAM paging, weapon-draw stutter fix, FSR/XeSS frame generation, hardware presets, Mods/Script Hooks and Diagnostic Mode

The release build of 1.4.1-pre.4: the same code, with the launcher at version 1.4.1. It brings together everything in 1.4.1-pre.1 to 1.4.1-pre.4 below:

- **Ray tracing**: no more random RT page-fault hangs (`0x887A0006`) or first-frame AMD RT build hangs; warm-start Frame 0 `STATUS_NO_MEMORY` crashes are guarded by a low-4 GiB address reservation (pre.1).
- **8–10 GB cards**: texture streaming can shed more VRAM when over the OS budget, and slab and idle heaps are trimmed sooner, so over-budget slideshows and multi-second hitches recover (pre.1).
- **RDNA 2/3 shader and upscaler fixes**, FSR frame generation HUD-less 4-frame ring, FSR/XeSS improvements, hardware-gated graphics presets, Mods & Script Hooks manager, automatic shader sync, Diagnostic Mode with crash minidumps (pre.2).
- **No green frame after skipped intro movies**, Auto picks XeSS frame generation on AMD, FSR frame generation pauses at speed, and demand-boosted list translators (pre.3).
- **No stutter when drawing a weapon in gunfights**, striped view locks on by default, and an optional indirect mesh guard for RX 7900 XT hangs (pre.4).

## 1.4.1-pre.4 — Weapon-draw stutter fix in gunfights and an indirect mesh guard

- **No more stutter when drawing a weapon in gunfights**: a burst of buffer views written at once (drawing a weapon, the start of a firefight) used to be remade one at a time under the heap pass's lock, stalling the frame. When a pass has 64 or more views to remake, helper threads (half the CPU cores, 2–6) now remake them alongside the pass's own thread. `LARP_HEAP_PASS_HELPERS=0` turns this off; a number sets the thread count. Striped view locks are now on by default (`LARP_VIEW_STRIPES=0` restores the single lock), and the change log between passes holds 32,768 entries, so a large burst no longer falls back to scanning every slot.
- **Indirect mesh guard** (`LARP_GUARD_MESH_INDIRECT=1`, off by default): indirect mesh draws go through the GPU argument clamp first — a record over 65,535 groups runs empty, y and z are cut to 1, and the list's budget bounds the rest. For diagnosing RX 7900 XT hangs inside indirect mesh draws. Check the log for `indirect mesh guard recorded`.

## 1.4.1-pre.3 — Green intro-frame fix, XeSS FG on Auto for AMD, FSR FG pause at speed, and demand-boosted translators

- **Green frame after skipped intro movies**: before a Bink movie is skipped, its first frame is now decoded into the buffer, so the game no longer draws one all-zero (green) frame. Motion-blur scaling under frame generation now uses the requested multiplier, so entering the game no longer re-applies settings.
- **Frame generation while driving**:
  - **Auto picks XeSS on AMD**: with Frame generator on Auto, Intel XeSS frame generation is chosen when Streamline's files are absent and `libxess_fg.dll` + `libxell.dll` are in `xess\`. AMD hardware presets and One-Click Best Settings now use Auto. FSR 3.1 frame generation smears a driven vehicle's shadow and rear bumper into a trail; XeSS's does not.
  - **FSR pauses at speed** (`LARP_FG_PAUSE_SPEED=N`, default 10 ≈ 36 km/h; `0` turns it off): above that camera speed FSR frame generation shows only the game's own frames, and resumes once the speed stays under 70% of it for 30 frames.
  - **`LARP_FSR_FG_DEBUG=1`** draws FSR's debug view (motion vectors, optical flow, disocclusion) in place of generated frames.
- **Fewer hitches while the game waits on list translation**:
  - **Demand translator priority** (`LARP_THIN_PRIORITY=demand`, the new default): translator threads run at normal priority and are raised only while a game thread waits on them. `LARP_THIN_PRIORITY=above` restores the old always-above-normal behaviour; `LARP_THIN_BOOST=highest` raises one level higher.
  - **Decompression yields to translators** (`LARP_DSTORAGE_YIELD_MS=N`, off by default, 20 at most).
- **Sparse residency check** (`LARP_SPARSE_CHECK`, on by default): before each submit, logs a `sparse check:` error if a ray-tracing buffer block in use is not mapped, to diagnose RX 9070 XT hangs. Diagnostic only.

## 1.4.1-pre.2 — RDNA 2/3 shader & upscaler fixes, FSR FG HUD-less ring, hardware presets, Mods/Script Hooks, OG shader sync, and Diagnostic Mode

- **GPU, Shader & Upscaler Fixes**:
  - **RDNA 2 non-uniform descriptor index fix & cache key**: adds `LARP_HEAP_NONUNIFORM` (default-on for `0x3e28ebd6128bd351` on RDNA 2) and includes RDNA 2 and effective `LARP_KILLS_GO_ON` policy in shader-cache and pipeline-manifest keys.
  - **RX 7600M XT (`0x73F0`, Navi 33) classification**: treats `0x73F0` as RDNA 3 rather than RDNA 2 so it stays in `glass_safe_device`.
  - **FSR Frame Generation proxy HUD-less 4-frame ring**: rotates `proxy_hudless` across 4 buffers (`PROXY_HUDLESS_RING = 4`) so frame `N+1` never overwrites frame `N`'s HUD-less copy while the async proxy present thread is still interpolating.
  - **FSR aliased-resource barrier ordering & version pinning**: resolves aliased host resources before recording `COMPUTE_READ` transitions in `fsr::dispatch`, and adds `LARP_FSR_VERSION` (e.g. `3.1` / `4.0`) to pin a specific FidelityFX upscaler provider.
  - **XeSS improvements**: forwards the reactive/responsive mask, adds the Ultra Quality Plus (`<= 1.35x`) preset, and hooks XeSS output into post-upscale sharpening.
  - **Sampler MIP bias**: prevents double-biasing DLSS when `LARP_MIP_BIAS` is explicitly set.
  - **Portable face-rig replacement guard**: restricts `CS_FormulaOperation` (`0aa7934094794dbf`) replacement to AMD + Wine/RADV + Wave64 with matching portable heap slots.
  - **DCC/HTILE SRV layout preservation & off-lock slab drop (#78)**: preserves DCC/HTILE compression on SRV layouts (opt-in via `LARP_KEEP_SRV_LAYOUT=1`) and drops replaced `ownedslab` heaps off-lock.
  - **Long-run memory telemetry**: logs `placed_textures`, `placed_hosted`, `idle_lists`, `pooled_allocators`, `loose_windows`, and `ram_mb` in `cardmem` summaries.
- **Launcher, Mods, Presets, Diagnostics & Controls**:
  - **Hardware-gated Graphics Presets & AMD driver check**: adds `Low` / `Medium` / `High` / `Ultra` presets gated by VRAM & RAM (with manual override), plus AMD Adrenalin driver version detection (minimum baseline `26.11.2`).
  - **Mods & Script Hooks manager**: adds launcher UI & runtime support (`LARP_SCRIPT_HOOKS`, loaded with `LOAD_WITH_ALTERED_SEARCH_PATH`) to manage `.dll`/`.asi` mods and folder-isolated script hooks.
  - **Automatic OG VODKA shader sync**: launcher and `play.ps1` / `get-runtimes.ps1` sync the latest replacement shaders from `skuza-oss/vodka` with SHA-256 verification and offline local fallback.
  - **Diagnostic Mode & Crash Minidumps**: adds launcher Diagnostic Mode (`LARP_DIAGNOSTIC`, `LARP_CRASH_LOG`, `LARP_CRASH_DUMP_DIR`), enables `TRACE` logging in release builds when requested, writes backtraces, loaded module lists, and Windows minidumps (`MiniDumpWriteDump`), and marks diagnostic env vars as runtime-only in the pipeline manifest.
  - **PC Setup & Pipeline defaults**: adds Windows Defender exclusion check/apply and cache drive storage-tier detection (NVMe / SATA / HDD); enables `lazy_pipelines` by default and adds configurable `pipeline_workers`.
  - **Controls default & presets**: defaults keyboard bindings to Classic with one-click switching to Standard, adds fallback save paths for `bindings.ini`, and updates Chinese/English F10 menu and launcher translations.

## 1.4.1-pre.1 — RT crash/hang fixes, warm-start 32-bit VA guard, 8–10 GB VRAM paging fixes, and performance/controls updates

- **Fix random RT GPU page-fault hangs (`0x887A0006`) on Series X / high-FPS runs (#30, #84, #43, #42, #33)**: defer in-place TLAS `HEAP_SLOTS` hold swaps (`SwapShown`) until the rebuilding command list completes on the GPU, keep `prev_holds`/`prev_span` alive while a rebuild is pending, and hold replaced/evicted `Structure`s from `put()`/`gone()` on the command list so BLAS heaps are never freed while still traced.
- **Fix deterministic first-frame AMD RT build hangs (`0x887A0006`, #84)**: restore global UAV barriers before RT index/position decoders, on `InstanceWait::PriorWork`, before AS builds when no prep pass preceded them, and after AS builds when `title_scratch` is used, preventing AMD's strict scoped-barrier execution from racing on title vertex/instance/scratch buffers.
- **Fix warm-start Frame 0 `0x80000003` (`STATUS_NO_MEMORY`) crashes at `larp-image+0x19f4f58` (#86, #75)**: reserve a zero-commit `MEM_RESERVE | PAGE_NOACCESS` virtual-address guard below 4 GiB at launch before mods/D3D12/AMD drivers fragment the low 4 GiB range, releasing and retrying automatically if an `ADDRESS_32BIT` `XMemVirtualAlloc` call fails; log failed `XMemVirtualAlloc` calls at `warn` level with the OS error.
- **Reduce 8–10 GB VRAM over-budget slideshow & multi-second hitches (#69, #52, #35, #32, #88)**:
  - Allow adaptive texture streaming pressure (`cardmem`) to step past `CARD_OVER_MOST` (2) up to level 4 when VRAM actually exceeds the OS budget (`used > budget`), so cards already running `texture_detail = 1 level down` can still shed VRAM and recover automatically once back under budget.
  - Tighten owned-copy slab slack (`ownedslab`) to 16 MiB on `<10 GiB` cards and stop growing new 16 MiB slab heaps while `used >= target()`.
  - Track idle age on `Kind::CardTilesFixed` as well as `Kind::Card` heaps and trim empty card heaps after 1 s whenever VRAM exceeds the OS budget.
- **Controls, Launcher & Performance (merged since v1.4.0)**:
  - Default controller bindings + Standard/Classic presets (#81, #68).
  - Launcher Custom Environment Variables UI and diagnostic presets (#82).
  - Auto-enabled `GPU_UPLOAD` direct fed heap, task-graph join wakeup, adaptive wait polling (#79), and DirectStorage adaptive staging / sharded texevent pool (#80).

## 1.4.0 — RX 9000 hang fix, safe AMD Fast-FP recovery, launcher bindings fix, even pacing, and Chinese F10 menu

- **RX 9000 (RDNA 4) no longer hangs on the first world frame (#76)**: full fast float math (`FAST_FP` `0x1f`, `FAST_MUL_LEGACY`) stays on by default on RX 9070 XT / 9070 / 9060 XT (Navi 48 `0x7550`–`0x755F`, Navi 44 `0x7590`–`0x759F`), fixing the `Gather_Classified_0` (`c7feccae4e01e454`, `0x887A0006`) hang (#65, #56, #60, #61, #67, #70–#73) and dark squares on sky edges (#58). `LARP_AMD_FAST_FP=1` forces full fast math on any AMD card; `LARP_AMD_FAST_FP=0` forces NaN/Inf-safe math on any AMD card, RDNA 4 included.
- **Safe AMD Fast-FP (`0x19`, no `nnan`/`ninf`) on RX 6000 / RX 7000**: re-enables `FAST_FP` by default (`shader_opt=16127`) to recover the ~8–15% GPU performance lost in v1.3.0–v1.3.3 (1-op `f16` conversions, `med3 -> saturate`, fast trig, `FMad`, `v_rcp_f32`, and `opt.rs` float folds) while stripping LLVM `nnan` (`0x02`) and `ninf` (`0x04`) flags and keeping `FAST_MUL_LEGACY` off so `amdxc64.dll` preserves NaN/Inf guards and avoids black shadow patches (#22, #23, #38).
- **Launcher: "Select an existing .ini file" on Play (#66, #76)**: if a saved `bindings.ini` path is missing (e.g. after a fresh install over the same folder), default bindings are recreated there or the automatic location is used instead of blocking launch.
- **Default performance & visual tuning**:
  - `LARP_EVEN_PACING=1` enabled by default (`LARP_EVEN_PACING=0` disables) for steadier frame pacing.
  - `LARP_NO_AIM_VIGNETTE=1` (aim and speed vignette off by default; `aim_vignette=on`, `LARP_AIM_VIGNETTE=1`, or `LARP_NO_AIM_VIGNETTE=0` re-enables).
  - `LARP_COPY_SLAB=1` explicitly configurable (`LARP_COPY_SLAB=0` disables) and on by default.
  - Unbuffered file I/O remains the default (`LARP_FILES_BUFFERED` off).
- **Chinese in-game F10 menu & overlay font support**: adds Chinese localization and CJK glyph rendering for the F10 settings panel and launcher language wiring.

## 1.3.3 — RX 9070 XT / RX 7000 `0x887A0006` world-entry GPU hang fixes

- **Exclude 5 device-removing pixel shaders from `kills_go_on` by default on AMD**: `b37565055f2f7d3b` (reproduced in multiple RX 9070 XT `0x887A0006` logs on v1.3.0–v1.3.2), `35dff73759428365`, `43fc2af1f70920f1`, `59b1ba494f18c894`, and `c10e7d95d8266d2a` now exit immediately at discard (`without_live_quads`) instead of keeping killed lanes alive, while all other pixel shaders keep `kills_go_on` so tree canopies stay artifact-free.
- **AMD non-uniform descriptor joins (`larp-amd` PR #419)**: stops `split_join` from widening scalar descriptors joined after per-lane skips on AMD hosts, keeping handles non-uniform per lane to prevent `amdxc64.dll` compiler crashes and RX 9000 world-entry device removals.

## 1.3.2 — Core ray-tracing, Ultra GI reflection, and 4K indirect lighting fixes (from VODKA v0.7.0)

- **Local ray-traced shadow artifacts**: adds `WaveWide` rules for `CS_RTConstantCostShadowsTileClassificationNormalCones` (`0x2620_6188_6907_2a85`) and `CS_TraceShadowRays_ScreenSpaceOnlyFullRes` (`0xeb9a_057a_81d1_8c42`) plus idle-LDS read guarding, fixing grainy columns and square blocks in local RT shadows.
- **Ultra GI striped reflections**: widens LDS reflection caches (1,536 → 4,608 bytes) for `CS_TemporalResolve2_Opaque_FrameStatistics` (`71883e40620a567a`) and `TemporalResolve1_Alpha` (`34992f2b65a789a5`) to eliminate 8-pixel dark vertical/horizontal stripes on full-resolution reflections.
- **Native 4K indirect lighting coverage**: increases indirect dispatch splitting (`SPLIT = 4`) so `FinalGather` covers up to 32,767 full-rate 16×16 tiles (full native 4K).
- **Ray query `tmin` clamp**: clamps non-positive `tmin` to `+0.0` before validation/trace (`rayquery::clamp_tmin`) so validation and hardware trace agree.
- **Heap CBV loop-hoist safety**: prevents `opt.rs` from hoisting `cbufferLoadLegacy` on view-heap handles out of slot-type guard branches.

## 1.3.1 — Native AMD FSR Frame Generation Proxy, HUD-less UI capture, and RADV facial animation fix

- **Native AMD FidelityFX Frame Generation Swap Chain Proxy**: ports AMD's native FFX swap chain proxy from `larp-amd` (enabled by default on AMD hosts; `LARP_FSR_FG_PROXY=0` disables) so FSR Frame Generation presents, paces, and composites UI planes and F9 panels through AMD's proxy (#57).
- **No more HUD/minimap/text ghosting under FSR Frame Generation**: ports HUD-less colour capture (`hudless.rs`) from `larp-amd` and fixes deferred `target_views` lookup during `pending_replay` so FSR FG receives clean scene frames before the title's UI composite (#57).
- **RADV facial animation on wave64**: fixes facial animation corruption on RADV wave64 (#51 by @lucasreis1).

## 1.3.0 — AMD lighting, ray-tracing, stability and RDNA 2 startup fixes

- **Direct sunlight and shadow blocks on AMD**: rewrites negated conditional branches so AMD's compiler no longer miscompiles the shadow-tile classifier (#34, #38, #47, #48, #49); enables `R32_UINT` classifier tile flags on AMD by default (`LARP_CLASSIFIER_UINT=0` disables; stays off on NVIDIA) to eliminate rectangular shading blocks and white blocks.
- **Black shadow chunks on AMD**: disables `FAST_FP` and `FAST_MUL_LEGACY` on AMD hosts by default (`LARP_AMD_FAST_FP=1` re-enables) to prevent fast-math NaN/Inf from spreading through indirect lighting (#22, #23, #38).
- **Ray-tracing updates and reflections/shadows**: keeps `ALLOW_COMPACTION` on in-place TLAS/BLAS updates on AMD as D3D12 requires (#46, #48), and folds repeated branch tests behind "not found" joins (`larp-amd` PR #1026) so AMD's compiler no longer breaks ped/animal RT skinning (`dd24ff46af3ae6ee`, #23).
- **RX 9070 XT / RX 6800 XT GPU hangs (`0x887A0006`)**: ports `larp-amd` PR #209 to hold freed buffer/view descriptor slots in `slotfree` in release builds until in-flight GPU work finishes, and guards `ResourceHeap` `cbufferLoadLegacy`/`rawBufferLoad` via `t255` (`SLOT_STRIDE_CBV`) so null/texture slots never fault on RDNA (#30, #33, #42, #43, #47).
- **RDNA 2 startup precompile hang at the last 3 pipelines**: restricts `glass_safe_device` (`cad3ecfdcdcf2a7d`) to RDNA 3 (`0x7440..=0x74FF`), excluding RDNA 2 (`0x73A0..=0x743F`) where `amdxc64.dll` faults during startup precompile (#41, #47).

## 1.2.3 — reflection and ray-tracing fixes

- **Square blocks in car paint and glass reflections**: the two screen-space reflection pre-passes run as the console runs them (from SousaTrashBin/larp).
- **Ray-traced shadow and occlusion rays** keep their range check consistent with what the GPU traces when it flushes tiny values to zero (larp #4550, via SousaTrashBin/larp).
- **Shadow draws wait for their shaders** if pipeline compiling is set to skip (`LARP_SHADOW_WAIT=0` turns it off).

## 1.2.2 — car glass and a streaming crash

- **Car glass no longer black or flickering on RX 6000/7000.** The breakable-glass pass was left out on every AMD card because AMD's compiler crashes on it on RX 9000; it is now made on RDNA 2 and RDNA 3 (tested on an RX 7900 XTX) and left out only on other AMD cards (`LARP_AMD_GLASS_PREPASS=1`/`0` overrides).
- **No more `Breakpoint (0x80000003)` from failed file reads on PCs short of memory**: reads Windows refuses for want of a resource (`0x800705AA`) are retried for up to ~2 s instead of failing.

## 1.2.1 — frame generation at full speed, safer first start

- **FSR frame generation no longer costs real frame rate.** Generated pictures present without waiting for vsync, and a late pacer shows only the newest picture (ported from Project ReVIve). On an RX 7900 XTX with FSR FG 2x the game went from ~42 fps to its 60 fps cap with 120 evenly spaced pictures a second (8.3 ms). `LARP_FG_PACE_MADE=1` adds ReVIve's GPU-completion pacing (off: it held the title at ~43 fps here).
- **First Play on a fresh install prepares shaders first** (in testing: in the world in ~40 s instead of 10–15 minutes of compiling there).
- **Safe start after a GPU reset**: the next Play runs once with frame generation and Anti-Lag 2 off, without touching your settings (idea from port-gellhorn).
- **Skip Intro Movies** now also skips the intro movie (`LARP_SKIP_INTRO`; `LARP_SKIP_BINK`), from MiniXS.
- **Zip Logs for a Report** in the launcher console: logs, settings and specs in one zip on the Desktop, user names removed from paths. Nothing is uploaded.

## 1.2.0 — VODKA 0.6.1 base, frame generation and AMD hardening

- **Based on VODKA 0.6.1** (nightclub lighting, fewer texture streaming stalls when aiming, and the rest of 0.5.6–0.6.1). Replacement shaders now come from VODKA's v0.6.1 release.
- **Frame generation**: the picture is drawn into the back buffer's real size (fixes it showing in a corner when the output is smaller than the monitor); old pictures are dropped on a size or mode change; a hitch guard and a reset on camera cuts; three swap-chain buffers by default (`LARP_SWAP_BUFFERS`). Ported from iceboerg00/larp-amd, port-gellhorn and larp-nomesh-patch.
- **AMD hardening**: tile mappings wait for copies in flight (`LARP_TILES_AFTER_COPIES`), a crash inside the AMD shader compiler skips that pipeline instead of closing the game (`LARP_COMPILER_GUARD`), ray tracing held for the first frames on AMD (`LARP_RT_HOLD_FRAMES`) — from larp-amd and port-gellhorn.
- **Ray queries read committed hit data only after a committed triangle hit** (DXR spec; #13 by slashkeyvalue). Opt-in: restart-only upscaler changes (`LARP_DEFER_UPSCALER_RESET`, #10), HUD kept apart from FSR FG at 4K (`LARP_4K_UI_PLANE`, #12) by lalatarkas.
- Launcher: clearer crash hints for AMD (the `0x887E0003` / "D3D12 XDXR Error" case says to reinstall the Direct3D 12 runtime); NVIDIA-only Frame Warp hidden from the Picture page.
- Prepare Shaders can store the game's own shaders for a shipped pipeline list (`pipelines-list/`); no list is shipped yet.

## 1.1.1 — the AMD GPU crash fix, sharper textures, ultrawide

- **GPU crash fixed** (`0x887A0006` "GPU will not respond", seconds after the world loads and every few minutes in play): ray-tracing passes are skipped until the structures they read are built (ported from SousaTrashBin/larp 747eec1). A cold start that crashed 11 of 11 times now runs (3 of 3). `LARP_DROP_UNBUILT_RT=0` restores the old behaviour.
- **Sharper textures under FSR**: the game's upscaler texture bias now reaches the GPU (it was dropped, so textures were 1-2 mip levels blurrier), and anisotropic samplers filter at 16x on AMD (Sousa 6827d49, a46b0a1).
- **Clearer picture by default**: Series X profile on cards with 11 GB or more; the AMD preset is FSR Ultra Quality with sharpening 0.3.
- **No dark outlines above trees** (larp PR #3535; on for AMD except RX 6000).
- **Frame generation**: no more 5 fps lock (Anti-Lag 2 pauses while frame generation runs); no crash in AMD's frame generation library after a GPU reset.
- **Ultrawide**: 5120x1440, 3840x1600, 3440x1440 and 2560x1080 in the Resolution list; the Ultrawide toggle no longer crashes at start.
- AMD stability fixes (sparse unmaps after copies, barrier scopes, ray-tracing index sizes). Contributions: FSR FG version choice (#6), even frame pacing (#7), RT dispatch guard (#8), all opt-in.

## 1.1.0 — AMD Anti-Lag 2

- **AMD Anti-Lag 2** (`anti_lag` in F10 and settings.ini, `LARP_ANTI_LAG`, launcher option; on by default on Radeon, Adrenalin 24 or newer): the driver delays each game tick so input is read as late as the card allows. A port of AMD's Anti-Lag 2 SDK (MIT); frame generation presents are marked; paused while XeSS frame generation uses Intel XeLL.

## 1.0.0 — vodka-rdna: first release (AMD Radeon)

Based on VODKA 0.5.5 (published first as 0.5.5-rdna.2). Everything below is vodka-rdna's own; VODKA's notes follow.

### AMD
- The shader-compile crash on AMD (`amdxc64.dll`) is fixed: a size query gets a handle of its own only for a buffer, as larp has it.
- larp's AMD workarounds are on for an AMD card: BVH fences, coherent views, no live quads, plain integer forms, a 32-lane retry, at most 8 pipeline workers, the breakable-glass prepass left out.
- `prepare-shaders` now leaves out that glass prepass and keeps to 8 workers on AMD too.

### Launcher
- Updates come from vodka-rdna's releases; pre-release numbers compare as numbers (rdna.10 after rdna.9).
- Its own settings folder (`%APPDATA%\app.vglalala.vodka-rdna`), so it never picks up VODKA's `vodka.exe`.
- AMD first: "Install all" fetches VODKA's shaders, D3D12, FSR and SDL3; the recommended preset is FSR Quality with frame generation off; no Fluxer or Ko-fi links.
- The replacement shaders are not in this repository or its release: the launcher and `play.ps1` download VODKA v0.5.5's from VODKA's own release and check every file (`scripts/shader-pack.sha256`).
- `play.ps1` uses the launcher's save and cache folders and no longer leaves its settings in the PowerShell window.

### Fixes
- A queue waiting on a fence could hold its work forever (`WAITING_LEN` was not updated).
- A fence signal waiting behind in-flight work kept a pointer to the fence without a reference: a crash if the game released it first.
- Host command lists reused from the pool now match their queue's type (compute lists on the async compute queue).
- A pipeline asked for during play could wait for a worker that was never woken.
- A dynamic view run across the search start is found.
- XeSS frame generation chosen without Intel's runtime no longer runs FSR frame generation in its place.
- Save migration leaves a folder alone unless every file in it is an old container's.
- A `settings.ini` that could not be read is no longer overwritten by one F10 change.
- `LARP_TEST_NO_SITES` is part of the shader cache key (the cache is rebuilt once).

## 0.6.1 - Nightclub lighting and aiming stutter

- Fixed bright blocks in nightclub fog by restoring the original lighting shader. Updates also ignore the affected file left by 0.6.0 ([#663](https://github.com/skuza-oss/vodka/issues/663), [#675](https://github.com/skuza-oss/vodka/issues/675)).
- Reduced texture loading stalls that can cause frame drops when aiming or during gunfights ([#680](https://github.com/skuza-oss/vodka/issues/680)). Thanks to [iPixzl](https://github.com/iPixzl/larp/tree/ba78cbcbebeb9a236ac6ce1632a5e6ca3cdfb484) for the texture streaming work adapted for VODKA.
- Keep your shader cache. Only pipelines that used the affected shader need to rebuild.

## 0.6.0 - Frame pacing, streaming and cutscene transitions

### Rendering and memory
- VODKA keeps DLSS Super Resolution available while Ray Reconstruction runs. When the first upscale uses Ray Reconstruction and the GPU has enough spare memory, VODKA prepares the fallback early. This reduces the risk of a pause when a cutscene needs Super Resolution. The renderer still checks that lighting and surface data are current.
- Fixed a startup race that could discard previously used graphics pipelines. Lazy Pipeline Compilation now prepares compute pipelines and previously drawn graphics during loading to reduce the risk of the opening cutscene dropping into an unfinished world during a long stall.
- Previously drawn pipelines and shadow casters load ahead of gameplay while memory permits. The runtime checks free RAM and Windows commit headroom before retaining more. Some startup work may take longer in exchange for fewer pipeline builds during play.
- Added GPU texture detiling, sparse texture allocation on supported hardware and compaction under VRAM pressure. Released unused shader data after warmup and reduced redundant graphics barriers.
- Reduced heap creation during busy transitions by allocating textures in larger blocks when VRAM permits. Limited GPU detiling scratch space to 16 MiB. Bursts can fall back to CPU detiling. Optional texture compaction now checks memory pressure before inspecting heaps and skips busy streaming queues.
- Fixed copy-queue and texture mapping races, shoreline color fringes and invalid ray-tracing geometry. Updated the volumetric lighting shader.

### Scheduling and diagnostics
- Fixed a delay where waiting on a CPU fence could start graphics-device initialization before there was any GPU work to finish.
- Adjusted command-list translation priority and CPU power policy. On supported hybrid CPUs, background decompression and in-game pipeline workers can use a separate set of efficiency cores. Worker counts now account for the processors available to the frame threads.
- Added timing details for long frames and reasons for DLSS Frame Generation pauses. The timing fields can overlap across threads. See the README for tuning and troubleshooting.
- These changes target stalls. Results depend on scene, driver, available memory and cache state.

### Installation and cache
- Use **VODKA-Setup.exe** for a per-user Windows install or **vodka-win64.zip** for a portable install. Verify either download with **SHA256SUMS.txt**. Existing portable installations can continue using the launcher updater.
- **Keep your existing cache.** The shader translator is unchanged from 0.5.5. The new executable refreshes the warm pipeline manifest and changed shaders can rebuild affected pipelines. The first launch can take longer.

### Credits
Thanks to the upstream larp and LarpCity contributors, OceanDrive, DarlingLucia, rison1337 for the shoreline fix (#443), and Xmarc / [recompdev](https://github.com/recompdev/tequila) for Tequila's scheduling, pipeline retention and hitch diagnostics work. VODKA adapts those changes with its own memory limits and camera-data checks.

## 0.5.5 — Warm Pipeline Manifest, Red Smoke Compiler Fix, Ray Reconstruction Moiré Fix, 16:10, Languages & Launcher Polish

> **First launch after upgrading (~5–7 min one-time, >92% cache preserved):** Fixing the `narrow_guarded_selects` shader compiler bug triggers a one-time CPU DXIL re-translation and recompiles only the ~5% of pipelines (`~5,520` of `107,356`) whose DXIL actually changed — **over 92% of your existing D3D12 pipeline blobs remain cached on disk**. Every launch after that uses the new **Warm Pipeline Manifest** (`warm-manifest-v1.bin`) and completes startup in **~10 seconds**.

### Startup Speed & Pipeline Caching
- **Near-instant warm launches via `warm-manifest-v1.bin` (ported from `larpcity/larp`):**
  - Persists a validated mapping from title pipeline keys to on-disk blob hashes (`crates/larp-gpu/src/pipeline/manifest.rs`), skipping ~97% of already-cached graphics pipelines (`~104,665` of `107,356` in ~70 ms) without re-translating shaders or rebuilding host descriptions (`LARP_WARM_MANIFEST=0|1|verify`, default on).
- **Hide "Compiling pipelines" banner option (#223):**
  - Added **Hide Compiling Pipelines Banner** in **Settings → Graphics** (`LARP_HIDE_PIPELINE_BANNER=1`) to hide the top-of-screen banner while background compilation continues.

### Visual & Shader Fixes
- **Fixed red/orange smoke & explosions at night and indoors (#222 — huge credit to Heyguys34 for isolating `6a17862db2c70793` and the `FOLD` pass):**
  - Fixed a live-arm corruption bug in `narrow_guarded_selects()` (`crates/larp-shader/src/emit/bitcode/opt.rs`) where dead `select` instructions (`uses == 0`) mutated operands shared with live arms during the backward pass, stripping the `Texture3D` volumetric ambient Red channel on `ptfx_PS_alphathreshold_mv_uvdistort` and ~5,500 affected pipeline permutations.
- **Fixed bright screen-door moiré in DLSS Ray Reconstruction (PR #242 by @Jaerin):**
  - Preserved the signed normal-to-view dot product in `crates/larp-gpu/src/rr/convert.rs` and clamped `saturate(abs(NoV))` inside `EnvBRDFApprox2` so back-facing normals no longer collapse to grazing angles.
- **Cleaned retired shader overrides from the release package (#227):**
  - Excluded 13 retired `.dxil` files from `vodka-win64.zip` (now ships 163 active shaders instead of 176).

### Frame Generation & Display
- **Fixed `frame_generator = xess` in `settings.ini` silently falling back to DLSS FG (#265):**
  - `dlssfg::ask_generator()` now retains `3` (`xess`) and `xefg::asked()` falls back to `settings.ini` when `LARP_XESS_FG` is unset.
- **Cleaner DLSS-G re-arm & fewer sync-present mutex skips (#227):**
  - Split `dlssg_rearm()` into a clean two-frame `Off → On` transition to eliminate same-frame duplicate `slDLSSGSetOptions` calls.
- **16:10 resolutions & auto-ultrawide support (PR #233 by @SixEyedVixen):**
  - Added `3840×2400`, `2560×1600`, `1920×1200`, `1680×1050`, and `1280×800` presets with automatic `larp-ultrawide` scaling and proper UI plane backbuffer budgeting.
- **Dynamic Default resolution label (#227):**
  - Resolution dropdown now shows `Default (3840×2160 · Series X)` or `Default (1920×1080 · Series S)` dynamically based on the active console profile.

### Languages, Controls & Launcher Quality-of-Life
- **In-game Language selector + 12-language Launcher UI (#231, building on PR #137 by @megumiss):**
  - Added **Game Language** in **Settings → Game & Paths** (`LARP_GAME_LANGUAGE`, supporting all 13 title locales via `GetUserDefaultLocaleName` and `XPackageGetUserLocale`).
  - Added **Launcher Language** selector supporting 12 languages: English, Simplified Chinese, Traditional Chinese, Spanish, Portuguese (Brazil), French, German, Russian, Italian, Polish, Turkish, and Korean.
- **Auto-minimize launcher while playing:**
  - Automatically minimizes `vodka-launcher.exe` when the game starts and restores it on exit (default on; helps prevent WebView2 from interfering with NVIDIA Instant Replay / ShadowPlay).
- **Configurable Texture Retention Cache Budget in Launcher (#263):**
  - Exposed **Texture Retention Cache Budget (MiB)** (`LARP_KEPT_MIPS_MB`) under **Settings → Advanced** so 16–32 GB GPUs can keep more streamed texture mips resident in VRAM.
- **Right-stick minigame KBM prompts & control-enabled detection:**
  - Replaced `(R)` right-stick prompt glyphs in KBM mode with `Mouse` / directional mouse labels (`crates/larp-game/src/prompts.rs`) and upgraded `native_actions.rs` to check the title's per-control resolved enabled bit (`[control + 0x158] & 2`).

## 0.5.4 — 8 GB VRAM DLSS Frame Gen Hotfix, 32 GB Compile RAM Guard & PC Setup Pagefile Fix (No Shader Recompile)

Drop-in hotfix over `v0.5.3` with **zero shader or pipeline cache invalidation** (all `v0.5.3` compiled shaders and pipelines stay intact):

- **Fixed DLSS Frame Generation shutting itself off past ~7 GB VRAM on 8 GB GPUs:**
  - Accepted `sl::Result::eWarnOutOfVRAM` (`39`) in `slDLSSGGetState` alongside `slDLSSGSetOptions` (`dlssg_result_ok`). Previously, Streamline's non-fatal VRAM warning made `dlssg_state()` return `None`, causing the stuck-FG watchdog to shut off working DLSS Frame Generation every 90 frames.
- **Fixed physical RAM exhaustion / pagefile thrashing during startup pipeline compilation on 32 GB PCs (#239):**
  - `wait_for_commit_headroom` now monitors both virtual commit (`ullAvailPageFile`) and available physical RAM (`ullAvailPhys`), throttling extra bulk compile workers whenever either drops below 2 GiB until both recover above 3 GiB, and caps default 32 GB RAM worker concurrency at 8.
- **Fixed false PC Setup pagefile free-space warning when the pagefile is on a non-`C:` drive (#236):**
  - PC Setup now reads the actual configured drive(s) from Windows `PagingFiles` / `ExistingPageFiles` instead of always checking free space on `C:`.

## 0.5.3 — Stability, Mouse Smoothness, Visual Fixes, GPU Crash Prevention & Faster Startup Compiles

> **Partial pipeline rebuild on first launch:** The mirror makeup shader fix (`larpcity/larp` #3260 + #3261) triggers a quick one-time CPU DXIL re-translation and rebuilds ~6,000 affected pipelines through the GPU driver (~93% of existing pipeline blobs remain cached on disk). Startup worker scaling has also been upgraded to speed up that rebuild.

### Mouse & Camera Smoothness
- **Fixed mouse camera stepping/stutter at locked frame rates:**
  - Spawned a dedicated `HWND_MESSAGE` raw-input thread (`vodka-raw-mouse`, `RIDEV_INPUTSINK`) so raw mouse reports accumulate in real time instead of beating against the title's once-per-frame `PeekMessageA` pump (`LARP_MOUSE_RAW_THREAD=0` opt-out, automatic fallback).
  - Packed `(dx, dy)` into an indivisible lock-free `AtomicPair` and extended multi-camera latch sharing across the same engine tick (`ENGINE_TIME_MS`).
- **Fixed fast mouse-turn motion-vector breakup (#117 — ported from `larpcity/larp` PR #3362 / SASKOMANDO):**
  - Removed the title's ~330 deg/s camera turn-rate clamp (`0x87_52D4`, opt-out `LARP_TURN_LIMIT=1`) so DLSS/XeSS and Frame Generation get accurate motion vectors during quick flicks.

### Visual Fixes
- **Fixed mirror makeup turning faces dark and glossy (#199 — ported from `larpcity/larp` PRs #3260 + #3261 by @iPixzl):**
  - Routed compact pixel exports to the enabled `SV_Target` rows (`CB_SHADER_MASK`) and bounded the decoration blur's scalar table SRV reads so out-of-bounds reads return zero as on console.
- **Fixed blue/red/purple haloing & outlines around water and edges (#215 — ported from `larpcity/larp` #1816 by @hasmangreg & @ivorycrayon):**
  - Bounded host alias-pool overlaps to each pair's common console bytes scaled to host size (`LARP_ALIAS_OVERLAP_LIMIT`, default on).

### Stability, Crashes & GPU Device-Removed Prevention
- **Fixed GPU device-removed (`0x887A0005` / `0x887A0006`) & async-compute illegal state barriers (#206, #165, #220):**
  - Stopped `PreludeWork::Fills`, `card_constants_at`, and `own_use`/`own_back` from emitting graphics-only resource states (`GENERIC_READ`, `PIXEL_SHADER_RESOURCE`, etc.) on `D3D12_COMMAND_LIST_TYPE_COMPUTE` command lists, hardened compute enhanced-barrier sanitization, and added an **Async Compute Queue** toggle in **Settings → Advanced** (`LARP_ASYNC_COMPUTE=0` when off).
  - Ported 11 upstream stability fixes from `larp` / Clancy `v1.7.1`: cross-queue RT ordering (`rt_read`/`rt_write` in `Touch::meet`), `PERFORM_UPDATE` BLAS geometry/flag validation (`#5464`), owned `Shifts<B>` backing buffers + `VIEW_SLACK = 4096` for typed buffer views (`#5488`/`#5522`), post-refresh `HeapPass` stamp publication (`#5504`), relay-merge `write_mapped`/`take_stored` + off-lock shadow retirement (`#5122`/`#5470`), `wcheap` read-lock unlock guard (`#5466`), unaligned `Bytecode` reads in `create_stream` (`#5473`), `QueuedRequest` `IDStorageFile` lifetime pins (`#5461`), and `xasync` completion queue/routine retention (`#5490`).
- **Fixed pipeline compilation worker deadlock on low commit headroom (PR #209 adapted, thanks @Ioneelll):**
  - Moved `wait_for_commit_headroom` before popping work so workers `>= 2` never sleep while holding queued pipelines, exiting cleanly once bulk startup finishes (`COMMIT_LOW_BYTES = 2 GiB`, `RESUME_BYTES = 3 GiB`).
- **Faster & safer startup pipeline compilation (ported from `larpcity/larp`):**
  - Scales startup menu-hold workers up to 100% of logical cores capped by installed RAM (4 on 16 GB, 6 on 24 GB, 12 on 32 GB, 16 on 64 GB, 24 on >64 GB; extra burst threads exit once gameplay begins) and accepts `LARP_PRELOAD_THREADS` / `LARP_PRELOAD_CPU` alongside `LARP_PIPELINE_WORKERS`.
- **Fixed 8 GB VRAM FPS collapse after 15–20 minutes (#210 — PR #186 by @Pharex38):**
  - Restored `D3D12_RESIDENCY_PRIORITY_HIGH` on alias-pool heaps for `<10 GiB` GPUs (`LARP_RESIDENCY_ALIAS_POOL`, default on).
- **Fixed XeSS FG + NVIDIA Reflex sleeper contention (#224):**
  - Automatically pauses raw NVAPI Reflex while Intel XeSS Frame Generation runs its own XeLL pacer (`LARP_REFLEX_WITH_XEFG=1` opt-in override).
- **Fixed DLSS-G stuck recovery & out-of-VRAM error code (#205, thanks @ghosted111):**
  - Corrected `RESULT_WARN_OUT_OF_VRAM` from `24` (`eErrorExceptionHandler`) back to `39` (`eWarnOutOfVRAM`), fed persistent `dlssg_state() == None` failures into stuck-FG recovery, and logged `dlssg_rearm()` results.
- **Fixed MFG-Unlocker 3×/4× detection on RTX 20/30/40 (#198, thanks @ancodctrl):**
  - Detects loaded MFG-Unlocker DLLs so 3×/4× stays selectable on older RTX cards (`LARP_MFG_STREAMLINE_MOST=1` opt-out, while still honoring `stepped_down_max`).
- **Fixed live F10 frame-rate cap changes applying the previous value (#219, thanks @41437y):**
  - `apply_live_fps()` now applies the new interval immediately and guards against stale `SetFrameIntervalX` calls from the title during commit.
- **Fixed DirectStorage audio/streaming slowdown on busy CPUs (#185, thanks @zaafonin):**
  - Restored decompression worker priority to `THREAD_PRIORITY_NORMAL` (while keeping audio threads protected at `HIGHEST` / `TIME_CRITICAL`).
- **Slab backing for oversized ray-tracing BLAS (#158 — RT fix from PR #178 by @Jaerin):**
  - Added dedicated slab backing for oversized bottom-level RT acceleration structures while keeping `LARP_WAIT_PIPELINES` non-blocking by default.
- **Fixed 1 px-short borderless window when tearing is disabled (#207 — PR #196 by @endcerro):**
  - Stopped `LARP_NO_TEARING` and oversized swap chains from forcing the 1 px-short composed borderless mode (`LARP_BORDERLESS_COMPOSED=1` opt-in).
- **Cross-platform release zip entry paths (PR #179 by @endcerro):**
  - Release archives now use forward-slash `/` paths cleanly on Windows PowerShell 5.1.

## 0.5.2 — DLSS Frame Gen Pacing Fix, Explicit VSync, Deferred-List Crash Fix, RT Compaction, Weather Fix & Community PRs (No Full Shader Recompile)

Drop-in update over `v0.5.0`/`v0.5.1` with **zero shader-translator cache invalidation** (all `v0.5.0` compiled shaders stay intact; only the single particle light-atlas replacement shader `2561af9577c47289` recompiles):

- **Fixed DLSS Frame Generation pacing, camera jumpiness, random cut-outs & inflated FPS overlay (#156, #157, #161):**
  - Restored the proven Streamline 2-buffer swap-chain and tagging path (re-enabling RTX 50 hardware flip metering and eliminating the `v0.5.0` sync-present mutex sawtooth), with optional `LARP_SL_BUFFERS` (`2..=8`, default `2`).
  - Expanded the DLSS-G input copy ring (`COPY_SLOTS = 12`), persisted `slDLSSGSetOptions` step-down so Ada/Ampere cards never churn options per present, auto-promoted Reflex `Off -> On` while DLSS FG is active, disabled Streamline debug text, cleanly disabled DLSS-G during `ResizeBuffers`, and replaced fabricated generated-frame counts with a honest 5-present post-rearm grace window.
- **Explicit VSync toggle + Streamline DLSS-G VSync support (#145, thanks @thesedperson):**
  - Added a dedicated **VSync** toggle (`LARP_VSYNC=1`) beside **Allow Tearing** in **Settings → Graphics**.
  - Wired `is_vsync_support_available` from `slDLSSGGetState` and switched presents to `Present(1, 0)` when VSync is on and supported (including Streamline DLSS-G), logging `tearing`, `vsync`, and `sync_interval`.
- **Fixed background / minimized crash in `nvwgf2umx.dll` on deferred list threads (`0xC0000005`):**
  - Pinned every COM object pointer (`Pipeline`, `Resource`, `Heap`, `Signature`, query heaps, barriers, copy textures) recorded into deferred command lists (`thin.rs`) via `IUnknown::AddRef` until translation finishes or drops.
- **Fixed cars vanishing when shot/crashed & RT copy refusals (#158, #66, #164 — PR #154 by @NAJEMWEHBE):**
  - Preserved `Structure::compactable` across in-place RT acceleration-structure updates, kept custom user `LARP_*` environment overrides intact (#57), and added `pnpm` preflight checks to `build-release.ps1` (#128).
- **Fixed 32 GB RAM exhaustion during shader/pipeline compilation (#149, #129 — PR #153 by @NAJEMWEHBE):**
  - Bounded the pipeline blob writer queue (`min(256 MiB, commit_headroom / 8)`) with Condvar backpressure and shared a single D3D12 device across offline shader preparation.
- **Ray Reconstruction descriptor ring & tight-budget VRAM headroom (#114, #99 — PR #150 by @NAJEMWEHBE):**
  - Replaced per-frame `CreateDescriptorHeap` + destroy in RR G-buffer conversion with a persistent shader-visible descriptor heap ring, lazy optional guides, and reserved tight-budget VRAM headroom.
- **DLSS / CPU polish (#67, #88, #40 — PR #151 by @NAJEMWEHBE) & particle light-atlas `precise` restore (#106 — PR #152 by @NAJEMWEHBE):**
  - Monotonic `DLSS_MOST` (never transiently drops 4× on resume), non-finite/non-positive `pre_exposure` sanitization, direct `list7.OMSetDepthBounds` (no per-call `QueryInterface`), zero-alloc stack tag arrays in `streamline::tag()`, and restored 1,721 `precise` qualifiers on `2561af9577c47289.compute.hlsl`.
- **Automatic foreign `shader-replace` safety & PC Setup cleanup:**
  - Automatically falls back to the unreplaced translated shader if D3D12 refuses a root signature or PSO using a foreign/stale `shader-replace` override, and flags foreign shader packs in **PC Setup** with one-click **Remove foreign shaders**.
- **Experimental Dynamic Weather Fix (opt-in, off by default):**
  - Ported from `sov87/larp-weather-fix` & LarpCity PR #3715 (`@sov87`, `@maxdoorman`, GPL-3.0-or-later) with atomic 11-hook install and full rollback on partial failure. Enable under **Settings → Game → Dynamic Weather Fix (Experimental)** (`LARP_WEATHER_FIX=1`).
- **Launcher & XeSS UX polish:**
  - Clarified Intel's hardware 2× cap for XeSS Frame Generation on NVIDIA/AMD GPUs (3×/4× require Intel Arc), auto-clamped 3×/4× to 2× in the launcher for FSR and non-Intel XeSS, and removed the broken `Ray Tracing: Off` toggle (migrating legacy `rt: "off"` configs to hardware RT).

## 0.5.1 — Audio Crackling & Frame-Pacing Hotfix (No Shader Recompile)

Drop-in hotfix over `v0.5.0` with **zero shader-cache or PSO-cache invalidation** (all `v0.5.0` compiled shaders stay intact):

- **Fixed audio crackling regression on 6-core / busy CPUs:**
  - `placement::SetThreadPriority` now always preserves `THREAD_PRIORITY_TIME_CRITICAL` so the game's real-time audio mixer is never clamped down to `ABOVE_NORMAL` on `<=12T` CPUs.
  - Restored `THREAD_PRIORITY_HIGHEST` for `larp-apu` (Opus audio decode) and `larp-dsp` (FFT convolution reverb) on all CPUs so heavy render/translator threads never preempt audio.
- **Fixed frame pacing & micro-stutter across 30/40/60 FPS caps and 8C+ CPUs:**
  - Restored frame-cap `SPIN_MARGIN` from `250 µs` back to `1500 µs` (`1.5 ms`) to absorb Windows `sleep()` timer overshoot for smooth capped frame pacing.
  - Restored `larp-relay` (GPU submit) and `larp-land` (fence landing) worker priority to `ABOVE_NORMAL` on `<=12T` CPUs and full MMCSS `"Games"` on `>12T` CPUs instead of dropping them to `NORMAL`.
  - Ported LarpCity `#5602`: raised `fence_wait_detour` `WaitOnAddress` safety-net timeout from `1 ms` to `25 ms`, eliminating tens of thousands of spurious 1 ms OS timer wakeups per session.
  - Restored DirectStorage decompression workers to `BELOW_NORMAL` priority so streaming bursts never preempt frame submission or audio.

## 0.5.0 — Massive City CPU Speedup (+27%), Intel XeSS 3.0.2 (SR & FG), RTX 50 White Cutscenes Fix & NVIDIA Visual Overhaul

> **One-time shader recompile:** This release includes DXIL compiler optimizations and the RTX 50 auto-exposure fix, so your shader cache will rebuild once after updating (click **Prepare Shaders** before playing). All saves, settings, and runtimes stay intact.

### Major Performance (+27.1% CPU-bound City FPS)
Measured in symmetric alternating A/B runs vs `v0.4.15` on an RTX 3070 + 6C/12T CPU (Series S, RT Hardware):
- **City Spin (CPU-bound, 720p DLSS Ultra Perf):** `30.60 → 38.90 FPS` (**+27.1%**), 1% low `28.10 → 34.80 FPS` (**+23.8%**), median CPU frame prep `9.00 → 5.90 ms` (**−34.4%**).
- **City Spin (1080p DLSS Quality):** `28.70 → 31.20 FPS` (**+8.7%**), 1% low `26.00 → 28.70 FPS` (**+10.4%**), median CPU frame prep `9.60 → 5.10 ms` (**−46.9%**).
- **Prologue (GPU-bound, 1080p DLSS Quality):** `50.20 → 51.40 FPS` (**+2.4%**).
- **What's under the hood:**
  - Multi-threaded deferred command lists + true async compute queue enabled by default, batch-stealing `thin::submitted` with priority promotion, lock-free `HostHeap::make_from` / `resource::hosted` / `DONE_WAITERS`, and `WaitOnAddress` fence waits.
  - Zero-copy standing descriptor table fast path, `byte_views` SRV cache (~2,500 SRVs/frame), `HostList` MRU/dirty-mask tracking, minimal-span `SetRoot32BitConstants`, sharded barrier-aware heap-feed coalescing, O(1) wave-batched `mips_send`, and 128-byte unrolled AVX2 `safecopy`.
  - 6-core scheduler pack (bounded watch backoff, empirical 6-translator default, 4-class DirectStorage priority, ToolHelp32 D3D Background Thread throttling, `NtQuery` overlay telemetry) and 8 GB VRAM shield (cold-residency tuning + fixed `0x887A0001` illegal `SetResidencyPriority` on placed mips).
  - Shader compiler upgrades: OceanDrive `fold_simple_diamonds` + 4-lane descriptor loads, CFG simplification (`#3758`), parallel shader indexing, and cold-compile dedup (`#4434`).

### Intel XeSS 3.0.2 Super Resolution & Frame Generation (2×–4×)
- **Full Intel XeSS 3.0.2 support:** Works on **NVIDIA GPUs** as well as Intel/AMD. Includes **XeSS Super Resolution** and **XeSS Frame Generation (2×, 3×, 4×)** with **1-click Install XeSS** in the launcher (Play, Settings, and Runtimes, verified via pinned SHA-256).
- **Recommended Frame Generation:** In testing on NVIDIA GPUs, **XeSS Frame Generation** currently delivers the smoothest frame pacing and cleanest horizontal camera pans compared to DLSS FG and FSR FG.
- **Streamline DLSS-G overhaul:** Upgraded Streamline swap chains to 4 back buffers (`LARP_SL_BUFFERS`, default `4`), proxied direct command queue + DXGI factory, automatic NVIDIA Reflex On when DLSS FG is active, `use_markers_to_optimize = false`, `VALID_UNTIL_PRESENT` tagging, and validated camera/projection constants (`LARP_SLFG_NO_CAMERA=1` toggle) + Alt-Tab and map-screen auto re-arm (`#67`).

### Visual & Stability Fixes
- **RTX 50 white cutscenes / auto-exposure runaway fixed (PR #142 by @nuntax; fixes #39, #40, #54, #90, #115, #146):** Stops `narrow_raw_loads` from shifting leading components on wide `rawBufferLoad` calls, fixing solid-white 21:9 letterboxed cutscenes on Blackwell / 610.x drivers while keeping trailing-component trimming.
- **NVIDIA black objects, tree model swapping & flickering fixed (#109, #31, #63):** Retired 13 hand-written graphics-stage shader replacements that lacked the `#2811` `USER_ZERO` fix and added automatic stale-shader pruning during launcher updates (all 92 compute replacements remain active).
- **Unbounded commit charge during shader/pipeline compilation fixed (#129):** Throttles bulk pipeline compilation workers automatically whenever Windows available commit headroom runs low (plus `LARP_PIPELINE_WORKERS` override).
- **Ray-traced sunlight leaks indoors fixed (#66):** Applied `fast_trace_flags` only to TLAS ray queries instead of BLAS geometry.
- **Prevent display sleep & zombie headless window (#96, #121):** Keeps the display awake during gamepad play (`SetThreadExecutionState`) and exits cleanly if the game window handle is destroyed externally.
- **20-second stall stack dumps & clearer crash diagnostics (#122, #119, os error 1455):** Captures thread stacks at 20 s (before the title's 30 s watchdog kills the process), classifies `0xC0000005` watchdog exits and Windows pagefile OOM (`os error 1455`) accurately, and moves noisy `RT-HOST` messages off stderr (`#42`).

### New Launcher Controls & Polish
- **World & Performance sliders (applied live):** Draw Distance, Crowd Density, and Traffic Density under **Settings → Graphics** to cut CPU load in the city.
- **Allow Tearing toggle (#145):** Turn Off under **Settings → Graphics** (`LARP_NO_TEARING=1`) if you see horizontal tearing on non-VRR or hybrid laptop displays.
- **20 FPS cap option (#144):** Added `20` to FPS Cap choices (Play, Graphics, and F10 menu) for lower-end CPUs pairing a 20 FPS base with 2×/3× Frame Generation.
- **Subrender Workers clamped to 5–8 (#95):** Matches the runtime bitmask cap so selecting higher values never silently falls back to 5.
- **Launcher fixes:** Clear `Experimental` badges (`#79`), `dataDir` path warning (`#60`), fixed failure banner action buttons (`refineFailureNotice`), and merged community PRs `#74` (window restore) and `#82` (runtime download polish).

## 0.4.15 — Fixed v0.4.14 Package (Correct Game Executable)

- **v0.4.14 shipped an old `vodka.exe`:** the v0.4.14 download had the new launcher but a game executable from before v0.4.12. Ultrawide, DualSense triggers and haptics, DLAA / Ultra Quality, the City CPU Pack, the NVIDIA black-objects fix and the `mods` folder did not work, even though the launcher showed their options. This release ships the right `vodka.exe` with everything listed for 0.4.12–0.4.14. Update and everything works as described; no settings change is needed.
- **Release check:** both programs now carry a build ID, and the release script refuses to package an executable from any other build, so this cannot happen again. `vodka.exe` writes its build ID at the top of its log.
- **VI-Ultrawide credits** are back in `licenses\` (left out of the v0.4.14 zip).

## 0.4.14 — City CPU Pack (+7% FPS), DualSense Adaptive Triggers & Haptics, DLAA / Ultra Quality, Simple F9 Overlay

Drop-in update over `v0.4.13` with **zero shader-cache or PSO-cache invalidation**:

- **City CPU Performance Pack (+2.25 fps / +7.4% median in city A/B benchmark on RTX 3070, even larger on CPU-bound setups):**
  - **8-shard fed graphics heap (`#3859`):** eliminates global mutex contention across worker threads and copies upload bytes outside the lock.
  - **Pager refusal spin-loop backoff (`#3746`):** stops streaming threads from burning a full CPU core when VRAM budget saturates in the city.
  - **Intel `CLZERO` load-time binary patching (`#4648`):** replaces Xbox `clzero` zeroing loops with native x86-64 thunks on Intel CPUs instead of trapping via Windows VEH exceptions.
  - **Multi-threaded row-band texture detile (`#3635`):** splits large (>= 16 MiB) texture detiles across up to 4 threads.
  - **Faster decompression, audio & memory:** `libdeflate 1.27` (3x faster zlib), `libopus 1.5.2`, XMA 2-level O(1) VLC + `quant_table()`, and 256 MB arena page retention (`LARP_ARENA_KEEP`, default 256 MB).
  - **Direct GPU alias copies (`LARP_ALIAS_DIRECT`):** copies same-family aliased textures directly on the GPU; opt-in `LARP_ASYNC_COMPUTE=1` for true compute queue.
- **DualSense adaptive triggers, PS5 rumble, light bar & USB haptics (#48, #52, #55):** ported from LarpCity (`#1525`, `#840`, `#1380`, `#1672`) with launcher controls under **Controls** (adaptive triggers, trigger strength, light bar, USB haptics).
- **Native / DLAA and Ultra Quality upscaler modes (PR #46 by @endcerro):**
  - **Native / DLAA (1.0):** renders at full output resolution (DLAA on DLSS, Native AA on FSR). Series X only (hidden and safely clamped to Quality on Series S).
  - **Ultra Quality (0.77):** 1472x832 at 1080p, between Quality and Native, works on both profiles.
- **Simple F9 Performance Overlay:** pressing **F9** now cycles **Off → Simple** (compact 2-row corner HUD: FPS, frame-gen rate, frame time, and 1% low) **→ Full** (graph, lows, GPU, CPU, busiest thread, RAM, VRAM breakdown, pipelines) **→ Off**. `LARP_PERF_OVERLAY=mini` starts in Simple mode.
- **Controller tutorial pop-ups fix:** detects connected Xbox/XInput controllers at startup (matching PlayStation detection) so tutorial pop-ups show controller prompts instead of keyboard keys.
- **Smarter crash banner & launcher guard (#32):** GPU reset (`0x887A0005`) banners only suggest fixes not yet applied in PC Setup (with 1-click **Apply missing fixes** / **Open Graphics Settings** / **Open Logs Folder** buttons), and the launcher refuses to spawn `vodka-launcher.exe` recursively if mistakenly selected instead of `vodka.exe`.

## 0.4.13 — Ultrawide, CPU in the Overlay

- **Ultrawide support (#35):** new **Ultrawide** toggle in the Graphics page. With it on, the game renders at your monitor's own resolution (21:9 such as 3440x1440, 32:9 such as 5120x1440, or any other shape) with the HUD, menus and loading art laid out for it. This is [VI-Ultrawide](https://github.com/outcome/VI-Ultrawide) v0.1.9 by **outcome**, built into `vodka.exe`; thanks to outcome for it. Options (fixed resolution, FOV, HUD size) are in `ultrawide\uw-options.ini`. Off by default.
- **CPU in the performance overlay (F9):** VODKA's CPU use, the whole PC's, and the busiest thread as a share of one core (shown in orange from 90 %, where that thread limits the frame rate).

## 0.4.12 — Black Textures Fix, PC Setup, Mods Folder

- **Fewer black or flashing cars, faces, props and terrain on NVIDIA (#31, #36, #38):** ported LarpCity's fix (PR #2811) for an NVIDIA driver bug that hands some shaders an older draw's data, which got worse over a session and happens on every VRAM size. The shader cache is rebuilt once after updating.
- **New PC Setup page:** checks pagefile, NVIDIA shader cache profile, the GPU used on two-GPU PCs, hardware-accelerated GPU scheduling, driver, game files, controller remappers, overlays, RAM and disk, and the right settings for your VRAM (Series S; texture detail −2 on 6 GB cards). **Apply all recommended** fixes them in one go. Opens once on first start.
- **Import saves from LarpCity:** PC Setup finds LarpCity saves (or a folder you pick) and copies them in, backing up your VODKA saves first.
- **Mods folder:** `.dll` / `.asi` mods in `mods\` beside `vodka.exe` load before the game starts (ported from LarpCity; `.asi` files beside ViceHook are left to it; `LARP_NO_MODS=1` turns it off).
- **MFG-Unlocker menu no longer pops up on first start:** VODKA already configures it; open it with its hotkey when you need it.
- **Clearer crash messages:** `0xE06D7363` crashes now say what failed with a hint, and crashes while preparing shaders get their own advice (click Prepare Shaders again; it continues where it stopped).
- **NVIDIA only:** VODKA is now stated as NVIDIA-only. AMD users: please use LarpCity's AMD build.

## 0.4.11 — Series S at 4K Crash Fix

- **Series S no longer crashes at start with a 4K output (`0x80000003` at `+0x247af2d`):** switching the console profile to Series S after playing on Series X (which saves a 3840x2160 output), or choosing 4K on Series S, crashed the game right away. VODKA now sizes the title's back-buffer memory for 4K on both profiles.

## 0.4.10 — Update Mirror

- **Updates keep working when GitHub is down:** the launcher checks GitHub first and falls back to a mirror when GitHub cannot be reached or the download fails (the mirror has since been removed from vodka-rdna). Each download is still checked against the `SHA256SUMS.txt` of the release it came from.

## 0.4.9 — Foliage Vertex Explosion Fix

- **No more vertex explosions on palms, plants and ground cover (#16):** the four hand-written mesh shader replacements added in v0.4.6 (`adc5c689`, `89a62261` foliage, `a6a6702e` ground cover, `b7a81f5b` PBR mesh) are no longer shipped, and `vodka.exe` skips them even if an older copy is still in `shader-replace\` (the launcher update only adds files); the layer's own translated shaders are used for them again. The foliage ones mixed up meshlets in packed groups, so some triangles joined vertices from the wrong meshlet. Thanks to @dliedke for narrowing it down.

- **Clearer crash message (#12, #15):** when VODKA itself stops on an internal error, the launcher now says so and shows where, instead of blaming VRAM, the pagefile or the GPU choice.

## 0.4.8 — Borderless Letterboxing on 16:10 & Ultrawide, Community & Support Links

- **Borderless fullscreen keeps the picture's shape (PR #22 by @SixEyedVixen):** on monitors that are not 16:9 (16:10 such as 2560x1600 or 1920x1200, ultrawide such as 3440x1440), borderless mode no longer stretches the 16:9 picture. The game window is sized to the picture and centred, with black bars over the rest of the monitor; the bars hide when the game is minimized and follow the window to another monitor or after a display or scaling change. 16:9 monitors behave as before. `LARP_BORDERLESS_STRETCH=1` brings back the stretched picture. Not applied under Wine.
- **Launcher:** new **Join Fluxer** (VODKA community server) and **Support VODKA** (Ko-fi) buttons at the bottom of the sidebar, above the version card. They open in your default browser.
- **README:** links to the [VODKA Fluxer server](https://fluxer.gg/KWtkSeP9) and [Ko-fi](https://ko-fi.com/skuza).

## 0.4.7 — AMD RX 9070 XT `amdxc64.dll` Crash Fix, Async Opus/DSP Audio Crackling Cure, O(1) XMA Cursor & Fixed Launcher Crash Log Reader

Drop-in stability & audio hotfix over `v0.4.6` built with **Fat LTO (`x86-64-v3`)** and `vodka-launcher.exe` `0.4.7`:

- **AMD RDNA4 / RX 9070 XT `amdxc64.dll+0x861b9f` Crash Fix (Issue #8, LarpCity `#1723`):**
  - `getDimensions` on descriptor-heap buffers now uses a dedicated non-uniform handle (`size_view_handle` in `lower.rs`), `merge()` keeps uniform and non-uniform heap-handle indices apart (`heap_index_kinds` in `opt.rs`), and `fold_uniform_wave_reads` no longer clears `nonUniformIndex` on handles feeding `getDimensions`. Fixes the repeatable `0xC0000005` (`read 0x8`) crash in `amdxc64.dll` during shader compilation on RX 9070 XT (Adrenalin 25.x / 26.x).
- **Audio Crackling Fix — Async Opus Decode & DSP Reverb + O(1) XMA Reads (Issue #7, LarpCity `#3858` & `#3828`):**
  - **Async Opus & DSP Convolution (`apu.rs`, `dsp.rs`, `LARP_AUDIO_ASYNC`, default on):** Moves Opus packet decoding (`1..=4` `THREAD_PRIORITY_HIGHEST` workers) and 1024-frame FFT convolution reverb (`1..=2` `THREAD_PRIORITY_HIGHEST` workers) off the title's real-time audio mixing thread, preventing audio crackles during frame pacing or streaming spikes.
  - **O(1) Sequential XMA Frame Cursor (`xma.rs`, `audio.rs`):** Adds `PacketCursor` to carry the within-packet frame index across sequential XMA reads instead of rescanning from `first_frame_bit` on every frame (`O(N^2)` → `O(1)`).
- **Fixed Launcher Crash Log Lookup (`launcher/src-tauri/src/process.rs`, Issue #9):**
  - Fixed `read_recent_crash_tail` resolving `data\data\7952987A\crashes.log` instead of `data\7952987A\crashes.log`, so exact `0x80000003` offsets (like `+0x2237178` missing/corrupt `appdata0.rpf`) and faulting DLLs are now diagnosed reliably.

## 0.4.6 — Live Mid-Game KBM/PS5/Xbox Button Prompts, Native PS5/DS4 Controller Support (No SDL3 Needed), Crash Diagnostics & LarpCity Stability/Streaming PRs (0% Shader & PSO Cache Impact)

Drop-in update over `v0.4.5` with **0% DXIL shader-cache and 0% PSO-cache invalidation** (all cached shaders, pipelines, saves, settings, and runtimes stay intact). Built with **Fat LTO (`x86-64-v3`)** and `vodka-launcher.exe` `0.4.6`:

- **Live Mid-Game Auto-Switching Button Prompts (`Prompts = auto` — KBM ↔ PS5 ↔ Xbox, ported from LarpCity `#3135`):**
  - Embeds PC key caps, PlayStation symbols, and stock Xbox icons together into a single live Scaleform icon movie (`larp_live.LiveIcon`) with an `ApplicationDomain.getDefinition` detour, so **every prompt already on screen** (HUD, instructional buttons bar, weapon wheel, map, settings, doors, vehicles, QTEs) switches live on the very next frame based on the last active input device, with stick-drift filtering and a 4-count raw mouse motion threshold so bumping the desk doesn't flip prompts.
- **Native Windows HID PlayStation Controller Support (`gameinput/playstation.rs`):**
  - DualSense, DualSense Edge, DualShock 4, and Sony Wireless Adapter now work out of the box over **USB and Bluetooth** with **zero `SDL3.dll` required** (automatically falls back to native HID whenever SDL3 is not installed or doesn't claim the pad), fixing "No controller input" reports on PS5/PS4 pads.
- **Ported LarpCity Stability & Streaming PRs:**
  - **`#3033` (`fence.rs`, `queue.rs`):** Held queue `Wait`/`Signal` entries now retain a COM reference (`FenceRef`), preventing `0xC0000005` use-after-free crashes when a fence is released while queued.
  - **`#3951` (`dstorage.rs`):** Per-worker `ReOpenFile` handle pool eliminates Windows `FILE_OBJECT` lock serialization across storage workers (~4× faster parallel archive reads during loading and driving).
- **Friendly Crash Diagnostics in VODKA Launcher (`launcher/src-tauri/src/process.rs`):**
  - Automatically reads `data\7952987A\crashes.log` on non-zero exit and displays plain-English causes & fixes for `0xC0000005`, `0x887A0005`/`0x887A0006` (GPU device removed), `0xC0000409` (`WaterTarget`/iGPU/pagefile), `0x80000003` (exact `+0x...` game assertion offsets), and exit `78` (unsupported GPU).
- **Known Issue:**
  - **Glass RT reflections (#5):** Jason's body/clothes are missing in glass ray-traced reflections (only hair/cap/beard silhouette appears); tracked in [#5](https://github.com/skuza-oss/vodka/issues/5).

## 0.4.5 — HDR10 Output, Ray Tracing Off Moved to Advanced & Missing `shader-replace` Pre-Launch Guard (0% Shader & PSO Cache Impact)

Drop-in update over `v0.4.4` with **0% DXIL shader-cache and 0% PSO-cache invalidation** (all cached shaders, pipelines, saves, settings, and runtimes stay intact). Built with **Fat LTO (`x86-64-v3`)** and `vodka-launcher.exe` `0.4.5`:

- **HDR10 Output (`hdr = on` / `LARP_HDR=1`, ported from Darner/bandaid):**
  - Queries Windows HDR display luminance via `IDXGIOutput6` (`XDisplayTryEnableHdrMode`), sets `DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020` + HDR10 static metadata on 10-bit swap chains, and falls back cleanly to SDR when Windows HDR is off.
  - Handles two-plane HDR10 presentation (Series S HUD plane over HDR10 scene) with sRGB→BT.2020→PQ UI conversion at configurable paper white (`LARP_HDR_PAPER_WHITE`, default 150 nits), PQ-encodes the in-game `F9`/`F10` overlays, and wires `TRANSFER_PQ` into FSR Frame Generation.
  - Selectable via **VODKA Launcher** (**Settings → Graphics → HDR10**), the in-game **F10 → Picture** menu, `settings.ini` (`hdr = on | off`), or `LARP_HDR=1`.
- **Moved Ray Tracing Off to Advanced (`launcher`):**
  - Removed **Ray tracing** from the **Play** screen Quick Settings and moved it to **Settings → Advanced** with a clear warning, since the title relies on hardware RTGI/reflections and turning RT Off causes broken indoor lighting and blown-out bloom.
- **Friendly Missing `shader-replace` Pre-Launch Check (`launcher`):**
  - Validates that the `shader-replace` folder exists beside `vodka.exe` before launching and shows a clear message telling users to extract the full `vodka-win64.zip` archive instead of failing with exit code 1.

## 0.4.4 — Redesigned VODKA Launcher UI (Downhill Revived-Style Shell, Archivo Typography & Interface Scaling) (0% Shader & PSO Cache Impact)

Drop-in launcher update over `v0.4.3` with **0% DXIL shader-cache and 0% PSO-cache invalidation** (all cached shaders, pipelines, saves, settings, and runtimes stay intact; `vodka.exe` runtime is identical to `v0.4.3` Fat LTO `x86-64-v3`):

- **New Downhill Revived-Style Launcher Shell (`launcher/src/shell.css`, `main.ts`):**
  - Clean sidebar rail with the VODKA wordmark and a persistent footer bar holding live status, **Prepare Shaders**, and the **Play / Stop** button.
  - Bundled **Archivo** webfont (`archivo-latin.woff2` / `archivo-italic-latin.woff2`, SIL OFL) and rebuilt layout strictly using the 14 existing theme tokens so every color theme continues to sync seamlessly.
  - Redesigned **Play** screen quick-settings rows, live FPS/stats panel, unified page headers, and cleaner **Settings** tab bar.
- **Interface Size / WebView Zoom (`Appearance → Interface size`):**
  - Added live UI scaling powered by Tauri's `getCurrentWebview().setZoom(...)` (with `core:webview:allow-set-webview-zoom` capability) and updated default window dimensions (`1040×700`, minimum `820×560`, dark `#0c0b0a` background on startup to prevent white flash).

## 0.4.3 — HDR-Safe AMD RCAS/CAS Sharpening (Replacing NIS) + Native Hybrid PC Keyboard & Mouse + PC Key-Cap Prompts (0% Shader & PSO Cache Impact)

Drop-in update over `v0.4.2` with **0% DXIL shader-cache and 0% PSO-cache invalidation** (all cached shaders, pipelines, saves, settings, and runtimes stay intact). Built with **Fat LTO (`x86-64-v3`)**, `_Mtx_init_in_situ` verified, `384/384` unit tests passing, and `vodka-launcher.exe` `0.4.3`:

- **HDR-Safe AMD RCAS & CAS Sharpening (`larp-gpu/sharpen.rs`, replaces NVIDIA NIS):**
  - Dropped NVIDIA NIS (`nis/` removed) and added native compute shaders for **AMD FidelityFX RCAS** (default — analytical anti-ringing lobe bounds + single-pixel denoise damping for RT/DLSS) and **AMD FidelityFX CAS** (3×3 contrast-adaptive micro-contrast), selectable live via **VODKA Launcher** (**Settings → Upscaling & Frame Gen**), the in-game **F10 overlay**, `settings.ini` (`upscaler_sharpener = rcas | cas`), or `LARP_SHARPENER`.
  - Both shaders wrap linear pre-tonemap HDR in a hue-preserving perceptual Reinhard transform with a local neighborhood radiance ceiling, eliminating NIS's dark halos, shimmering midtones, and bloom blowups.
  - Default upscaler sharpening is now subtle **`0.2` HDR-safe RCAS** (`Auto (0.2)`), easily adjustable (`0.1`–`1.0`) or disabled (`Off`) live.
- **Native Hybrid PC Keyboard & Mouse Support (ported from `CNF-Mouse-Keyboard`, `Night6767/NativeKeyboardandMouse`, `Darner`, and `larpcity/larp`, GPL-3.0-or-later):**
  - **Surgical Native RAGE Action Bridge (`larp-hle/native_actions.rs`):** Scroll-wheel weapon switching (`WheelUp`/`WheelDown` on foot and in Weapon Wheel, leaving Map zoom & Menus untouched), `H` headlights without ducking, `G` quick-throw / detonate explosives, `X` swap camera shoulder while aiming (suppresses jump), `Ctrl` underwater dive, `RMB` car/boat drive-by aim without braking or opening Weapon Wheel, and **0 ms** instant minigame right-stick detection (lockpicking, hotwiring, fishing).
  - **Per-Seat Driving, Boats, Aircraft & Smart Camera Auto-Center (`larp-hle/vehicle.rs`, `mouselook.rs`):** Land vehicles (`W`/`S` gas/brake, `Shift`/`Ctrl` lean, `Space` handbrake, `LMB` fire, `RMB` aim), boats (`Space` stays boat-to-boat jump), Cinematic Camera (`Space` Auto Drive, `LMB`/`RMB` speed), aircraft (`Q`/`E` rudder yaw, `Space` fire), wheelchair detection, and `VehicleAutoCenter = auto` (1.5 s PC free-look hold, `F8` cycles live).
  - **PC Keyboard Key-Cap & PlayStation Button Prompts (`larp-game/prompts.rs`, `Prompts = auto`):** Replaces on-screen Xbox icons with crisp vector PC key caps dynamically matching `bindings.ini` (switchable to `auto`, `keys`, `xbox`, or `playstation`).
  - **Live `F10 → Controls` Editor & Upgraded Launcher Keybinds Tab (`menu.rs`, `bindings.rs`, `launcher`):** Live in-game rebinding (including `Mouse1`–`Mouse5` and `CapsLock`) with atomic saves, `0xE000` extended scan codes, Settings header/separator hover skip & scroll-edge clipping, controller coexistence without stationary mouse stealing focus, automatic default `bindings.ini` creation, and `Classic` in-game controller scheme reminders.

## 0.4.2 — Borderless Fullscreen Default, Window Modes & Alt-Tab Pipeline Compilation Fix (0% Shader & PSO Cache Impact)

Drop-in update over `v0.4.1` with **0% DXIL shader-cache and 0% PSO-cache invalidation** (all cached shaders, pipelines, saves, settings, and runtimes stay intact). Built with **Fat LTO (`x86-64-v3`)**, `_Mtx_init_in_situ` verified, `274/274` unit tests passing, and `vodka-launcher.exe` `0.4.2`:

- **Window Modes (`Borderless Fullscreen` default + `Windowed`) — ported from `larpcity/larp` (`#116`, `#804`, `#1650`, `#2533`):**
  - Launches into **Borderless Fullscreen** by default with Direct Flip / Independent Flip (MPO), G-SYNC/VRR support, and instant Alt+Tab.
  - Added **Window mode** (`Borderless` | `Windowed`) to the **VODKA Launcher** (**Settings → Graphics**), the in-game **F10 overlay** (live switching, `When::Now`), `settings.ini` (`display_mode`), and `LARP_DISPLAY_MODE` env var, while keeping **Alt+Enter** instant toggling in sync.
  - Added **Per-Monitor DPI v2** borderless placement (`PerMonitorDpiAwareness`) so 125%/150%/200% Windows scaling places borderless windows at exact physical monitor pixels, plus oversized-swapchain / Composed Flip `WM_ACTIVATE` topmost Z-order handling so Alt+Tab never gets trapped behind the game.
- **Fixed Alt-Tab Pipeline Compilation Slowdown on Windows 11 (`larp-hle/runtime.rs`, `larp-gpu/pipeline/make.rs`):**
  - Opted the process out of `PROCESS_POWER_THROTTLING_EXECUTION_SPEED` (Windows 11 EcoQoS / background CPU throttling) in addition to `PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION`.
  - Opted `larp-pipelines-*` compile workers out of `THREAD_POWER_THROTTLING_EXECUTION_SPEED` and kept them at `THREAD_PRIORITY_NORMAL` during bulk startup/loading pipeline compilation (`HOLD` / `AT_PHASES`), automatically dropping back to `THREAD_PRIORITY_BELOW_NORMAL` once gameplay begins so Alt-Tabbing to a browser no longer starves pipeline builds.

## 0.4.1 — Fixed Warm-Start & Startup Blocky Shadows + DLSS Ray Reconstruction Car-Window & Denoiser Fixes (0% Shader Cache Impact)

Drop-in update over `v0.4.0` with **0% DXIL shader-cache invalidation** (all 25,689 translated shaders stay cached; static-sampler PSO blobs re-save once on first launch via NVIDIA's driver cache). Built with **Fat LTO (`x86-64-v3`)**, `_Mtx_init_in_situ` verified, `211/211` `larp-gpu` + `larp-game` unit tests passing, and `vodka-launcher.exe` `0.4.1`:

- **Warm-Start Blocky Shadows & Scrambled Static Samplers Fix (ported `larpcity/larp` `#1858` + `#3431`):**
  - Added [samplers.rs](crates/larp-gpu/src/pipeline/samplers.rs) priming all **27** static samplers in a fixed deterministic order right after `D3D12CreateDevice` on Windows NVIDIA and hashing their hardware table places into PSO blob names — permanently fixing warm-start blocky shadows and sampler mismatches across launches.
- **First-30s Blocky / Missing Shadows Fix (`pipeline/host.rs`):**
  - Kept depth-only shadow-map / static shadow-cache passes (`NumRenderTargets == 0`) synchronous while leaving depth-tested color world geometry (`NumRenderTargets > 0`) asynchronous, preventing dropped shadow casters during initial shadow-cache population.
- **DLSS Ray Reconstruction Car-Window Red Artifact & Shadow Grain Fix (`run.rs`, `larp-game`, `dlss.rs`, `rr.rs`, `rr/convert.rs`):**
  - Stopped automatically disabling the title's shadow and reflection spatial denoisers under `ray_reconstruction = on` (eliminating red/salmon car-window reflection blotches, stationary shadow grain, and `-16%` to `-34%` reflective-scene GPU regressions; `LARP_TITLE_DENOISERS=0` / `=reflections` kept as opt-in switches).
  - Wired `DLSS.Input.Bias.Current.Color.Mask` into DLSS Ray Reconstruction (preferring the title's reactive transparency mask with a computed `R8_UNORM` bright-specular reactive fallback).

## 0.4.0 — Open-World Performance Sprint (+19.7% City FPS vs LarpCity v1.2.6-rc.2), DLSS Ray Reconstruction, Lock-Free Recording & Water Foam Fix

Major performance, visual quality, and correctness release built with **Fat LTO (`x86-64-v3`)** and `_Mtx_init_in_situ` verified:

> **Note:** Because `v0.4.0` includes the `#3145` DXIL optimizer and water-foam shader fixes, shaders will re-translate once on first launch (or ahead of time via `vodka.exe prepare-shaders`). Your saves, settings, and runtimes are untouched.

- **Open-World CPU & GPU Performance Sprint (`larp-gpu`, `larp-formats`, `larp-hle`, `apps/larp`):**
  - **Lock-Free Recording & Sharded Hot Maps (`subrender.rs`, `draw.rs`, `list.rs`, `passes.rs`, `texevents.rs`):** Sharded hot lookup maps, cached `DispatchMesh` List7 recording paths, and eliminated recording-thread mutex contention — cutting dense open-world City CPU frame prep by **38.1%** (`3.9 ms` vs `6.3 ms` on `LarpCity v1.2.6-rc.2`).
  - **GPU Queue Overlap & Coalesced Uploads (`host.rs`, `heapfeed.rs`, `fence.rs`, `mips.rs`):** Coalesced graphics uploads, early copy-fence dispatch, deferred detiling, `mimalloc` global allocator, **AVX2 BCPack** texture decompression, and 2-worker XMA audio decoding (`#2458`).
  - **DXIL Shader Optimizer (`larpcity/larp` `#3145`, `#3096`, `#3121`, `#1965`):** Multi-pass bitcode optimizer (`opt.rs`) + updated hand-written compute shader replacements (`111` signed `.dxil` total, including `b1317a69b11072be`).
- **DLSS Ray Reconstruction & RTX 20/30 INT8 Acceleration (`larp-gpu`, `vodka-launcher.exe` `0.4.0`):**
  - Ported **DLSS Ray Reconstruction** (`PR #930`, `rr.rs` + G-buffer conversion) and RTX 20/30 **INT8 DLSS-G acceleration (`dlssg_sm86`)** with full launcher & `scripts/get-runtimes.ps1` support.
- **Expanding Water Foam Bug Fix & Upstream Water/SSR Fixes (`larp-shader`):**
  - **Water Foam Simulation Fix (`bitcode.rs`, `lower.rs`):** Guarded `v_mul_legacy_f32` (`0.0 * ±Inf` / `0.0 * NaN` always returns `0.0`), expanded `strict_fp_insts()` across the full backward dataflow cone of `dx.op.isSpecialFloat.*` / `ORD` / `UNO` and non-finite producers/consumers (`ShallowWaterSim:CS_SweepX/Y/Sweep`, `PS_FoamIntensity`, `PS_InteractionFoam`), and preserved the `< 1.0` clamp in `fract()` under `fast_fp` (`ShallowWaterSim:CS_AdvectionStep`) — fixing the expanding white foam band covering open water.
  - **Upstream Water/SSR Fixes:** Ported `larpcity/larp` `#3251` (`rcp_quantized`/`rcp_rounded`, fixing 4×4 water/glass SSR squares on NVIDIA) and `#3531` (`CS_CullWaterPatchesUsingCalmingInfo` + plane-shot idle LDS read fault). All `148/148` `larp-shader` unit tests pass.

### Benchmark Summary (`v0.4.0` vs `LarpCity v1.2.6-rc.2` — Back-to-Back Warm Runs)
Measured on **RTX 3070 8 GB + Ryzen 5 7600**, Xbox Series S preset, **1920×1080 DLSS Quality (Preset K)**, **Hardware Ray Tracing ON**, **Native / Frame Generation OFF**, 8 workers, `-NoCardTimes`:

| Benchmark | **VODKA v0.4.0** | LarpCity `v1.2.6-rc.2` (`06c7b857`) | Gain |
| --- | ---: | ---: | ---: |
| **City — Median (120 s open world)** | **`30.4 fps`** (`33.0 ms`) | `25.4 fps` (`39.4 ms`) | **+19.7%** (`+5.0 fps` / `-6.4 ms`) |
| **City — Matched Draws (`8.4k–9.1k`)** | **`29.8 fps`** | `26.0 fps` | **+14.6%** (`+3.8 fps`) |
| **City — 1% Low (p99 frametime)** | **`23.4 fps`** (`42.8 ms`) | `20.4 fps` (`49.1 ms`) | **+14.7%** (`+3.0 fps`) |
| **City — CPU Frame Prep** | **`3.9 ms`** | `6.3 ms` | **-38.1%** (`-2.4 ms`) |
| **Prologue — Median (best of 2 `rc.2`)** | **`47.0 fps`** | `43.2 fps` | **+8.8%** (`+3.8 fps`) |
| **Prologue — 1% Low (p99 frametime)** | **`36.2 fps`** | `33.0 fps` | **+9.7%** (`+3.2 fps`) |
| **Prologue — Peak VRAM** | **`6,122 MB`** | `6,414 MB` | **-292 MB** |

## 0.3.2 — Phone/Map/Shirt Streaming Fix, DLSS MIP Bias, Boxon CPU/Bandwidth Turbo, First-Person View & DualSense Touchpad (0% Shader & PSO Cache Impact)

Drop-in update over `v0.3.1` with **0% shader-cache and 0% PSO-cache invalidation** (keeps your entire warm shader/PSO cache, saves, settings, and runtimes). Built with **Fat LTO (`x86-64-v3`)**, `_Mtx_init_in_situ` verified, and **234+ unit tests passing**:

- **Phone/Map Stall & Stuck Low-Res Shirt/Textures Fix (`larpcity/larp` `#2411`, fixes `#2026` & `#2062`):**
  - Preserves the native `3977 MB` total streaming pool on 8 GB GPUs while still scaling category targets (`2416 MB`), reserves large-block costs before allocation, and allows existing small-page slots to be reused at the budget limit — fixing black/delayed in-game phone & map screens and character clothing/world textures getting stuck blurry.
- **Automatic DLSS/FSR Texture Sharpness (`larpcity/larp` `#2018`, `LARP_MIP_BIAS`):**
  - Applies NVIDIA's official `log2(render_w / display_w) - 1.0` sampler LOD bias (`auto`, `auto-soft`, or explicit float; `LARP_MIP_BIAS=0` to disable) while DLSS/FSR is active so textures stay crisp under DLSS Quality.
- **Black Phone Photos & Heap Leak Fixes (`larpcity/larp` `#2259`, `#1836`, `#1903`):**
  - Brackets `copy_into_block` readbacks with `COPY_SOURCE` Enhanced Barriers (fixing black in-game phone camera photos on AMD), evicts per-heap caches when descriptor heaps are destroyed (`#1836`), and computes F9 1%/0.1% frame-time lows consistently in O(N) (`#1903`).
- **City CPU, Write-Watch & Copy-Queue Turbo (`Androtim/MiniXS` `#482` / `CaullenOmdahl/Boxon` + `larpcity/larp` `#1066`, `#1073`, `#1161`, `#1566`, `#1602`, `#1926`, `#2158`, `#2159`, `#2167`):**
  - 64-way address-striped `watch.rs` (`JOURNALS[64]`, `WRITE_WATCH_LOCKS[64]`, two-level lock-free `PUBLISHED` bitmap, off-lock VEH block opening) + single-pass mapped-view alias lookup (`#1926`).
  - 4 KiB sub-page dirty tracking (`LARP_DIRTY_4K`) + 2 MiB `cold_skip` (`LARP_COLD_SKIP`) cutting shadow upload bandwidth, plus hybrid 1.5 ms frame-pacing spin tail (`frame.rs`) and dynamic `avrt.dll` MMCSS `"Games"` worker boost (zero static import).
  - Early copy-fence signaling during prep (`#1161`), preordered disjoint copy streaming (`#1066`/`#1073`), coalesced `heapfeed` copy regions (`#1602`), seqlock `finals` bounds (`#1566`), sorted-cursor RT instance scan (`#2167`), and retained allocator/query capacities (`#2158`/`#2159`).
  - **Measured gains (even before Fat LTO):** Prologue 1% low jumped to **`36.70 fps`** (new all-time record, **+11.30 FPS vs v0.2.2**), `3000–4500` draws broke **`40.70 fps`**, `cpu_med` hit **`2.90 ms`**, and City `7000+` draws 1% low jumped to **`27.60 fps`** (with `LARP_CARD_TIMES=1`).
- **HLE Stability & QOL Pack (`larpcity/larp` `#86`, `#2151`, `#2215`, `#2217`, `#2287`, `#2392`, `#2485`, `#2514`):**
  - **First-Person View Toggle (`#86`):** Toggle first-person camera via **`F7`**, the **`F10` menu**, or `LARP_FIRST_PERSON=1` (diagnostic capture moved to `F6`).
  - **DualSense / DualShock 4 Touchpad (`#2485`):** Touchpad click now maps cleanly to `VIEW` (camera/interaction).
  - **Keep Compiled Pipelines on Exit/Restart (`#2514`)**, zero-alloc keyboard polling (`#2151`), `ID3D12Fence::SetEventOnCompletion(NULL)` blocking (`#2215`), `XTaskQueueTerminate` & `XAsyncGetStatus` race fixes (`#2217`/`#2287`), and `xmem` placeholder joins (`#2392`).

## 0.3.1 — Black Close-Up Terrain & Streamed Texture Fixes (0% Shader Cache Impact)

Fixes black ground/terrain textures appearing up close (and intermittent black placed-texture slots) with **zero shader-cache invalidation**:

- **First-Filled Mip Level View Clamping (`LARP_FILLED_LEVELS`, default ON; `=0` to disable) — ported from `DropItLikeItsHot` (`RicerBoy/DropItLikeItsHot`) / `larpcity/larp` `#764`:**
  - When a placed texture's finer mip levels (`mip 0`/`mip 1`) have unmapped pages that would otherwise sample as zeros (rendering normal from afar on coarse mips, then black up close), views now clamp to the first mip level whose bytes are all present (`shown_from`) and re-check every 8 frames (`filled_watch`) to automatically upgrade the slot once finer mips arrive.
- **Placed Descriptor Remake & Pending Heap Queue Fix — ported from `larpcity/larp` `#939` + `Androtim/MiniXS` `#469` / `#471`:**
  - Fixes a `normalize_placed_desc()` interaction where re-placing a texture of the same shape at the same address reused the prior normalized descriptor key, causing `mirror` / `texture_drain` to skip rebuilding the D3D12 SRV before `unmake_shown` nulled the old texture's slot (black squares/ground patches).
  - `placed_record()` and `texture_drain()` now force `descriptor::remake()`, and `remake()` shares `with_host_or_pending()` so slots written before a shader-visible heap materializes are queued in `heap.pending` instead of silently dropped.
- **DirectStorage Unrun Mip-Read Cleanup — ported from `larpcity/larp` `#2231`:**
  - Calls `larp_gpu::mips::landed(into, false)` whenever unrun mip reads are dropped in `close_lane` or early-return `queue`, preventing leaked transient mip buffers and stuck `reads_pending` state.

## 0.3.0 — Major FPS & 1% Low Overhaul, Audio Crackling Cure, RAM/VRAM Leak Fixes, Fat LTO + PGO & Themed Overlays

Massive performance, stability, audio, memory, and UX release built with **Fat LTO + real Prologue/City Profile-Guided Optimization (`x86-64-v3`)**, integrating verified fixes from upstream `larpcity/larp` (GPL-3.0-or-later) and **GIMZZY v3.0.0** (GPL-3.0-or-later):

- **Audio Crackling Cure (`larp-hle` — ported from GIMZZY v3.0.0):**
  - Elevated the XMA decoder thread to `THREAD_PRIORITY_TIME_CRITICAL` with Windows MMCSS `"Pro Audio"` registration (`critical=true mmcss=true`) and preserved Windows wake priority boosts (`LARP_PRIORITY_BOOST=keep`).
  - Enabled x86_64 MXCSR Flush-to-Zero + Denormals-Are-Zero (`0x8040`, default ON; `LARP_DENORMALS=keep` to opt out) on all title and audio threads to eliminate denormal CPU spikes.
  - Added a 60 ms decoded-ahead XMA lead buffer, pooled `(VecDeque<i16>, Vec<i16>, Vec<u8>)` audio scratch wired to VODKA's `xma::read_frame_into()`, non-blocking `try_lock()` instant refill in `advance_read()` (with ring wrap fix), 50 ms `dry_since` underrun hold + `refill` resume, and pooled `OpusDecoder` instances in `apu.rs`.
- **RAM & VRAM Leak Fixes + Hitch Elimination (`larp-gpu`, `larp-hle` — GIMZZY v3.0.0 + upstream `#1017`, `#1403`, `#1549`, `#1585`, `#1717`):**
  - Added NVIDIA DXCache working-set trimmer (`drivercache.rs`, `LARP_DRIVER_CACHE_TRIM`, default ON) using `VirtualUnlock` — reclaimed up to **2,992 MB (~3.0 GB)** of system RAM working set in live open-world runs.
  - Added non-blocking `sweepfree` retirement (`LARP_SWEEP`, `LARP_BURY_LAG=64`) eliminating multi-second GPU settle hitches, and `cardwait` (`LARP_CARD_WAIT`) with 1 s wait slices and device-removal watchdog.
  - Gated diagnostic `PLACED_RAW`/`PLACED_TWINS` tables behind `#[cfg(feature = "diagnostics")]`, normalized placed descriptors with an unconditional 1M ownerless cap, and added a lock-free epoch-validated per-frame placed-view shape ring (`LARP_VIEW_SHAPES`).
  - Ported size-segregated texture heaps (`#1017`, preserving VODKA's 32 MiB compact mode), 16 MiB GPU-owned copy slabs (`#1717` `ownedslab.rs`), 4-arena idle staging cap (`#1403`), DirectStorage RAM-capped workers & exact 48-byte store keys (`#1549` + GIMZZY `dstorage/store.rs`), and BCPack/XMA/Opus/DSP scratch reductions (`#1585`).
  - Peak Prologue VRAM dropped by **>1.0 GB** (`7428 MB` → **`6415 MB`**); City open-world peak VRAM sits at **`5867 MB`** on RTX 3070 8 GB with Hardware RT ON.
- **CPU, GPU, DXR & Compute RT Performance (`larp-gpu`, `larp-formats`, `shaders/replace`):**
  - Optimized **81 compute-only RT & shadow HLSL replacements** (removed release `u252` counter atomics in all 6 `RaytraceVBuffer` shaders — dropping the #1 RT shader `6d7fe7745ab9c6d8` from `1.442 ms peak / 0.425 ms avg` to `< 0.10 ms`; added 253 `RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES` flags across 48 `RayQuery` shaders; kept all vertex/mesh/pixel `SV_Position` untouched). All 110 `.dxil` validated with Windows SDK `dxil.dll`.
  - Ported `#1444` 2 MiB VRAM `LiveSlab` + `RwLock` fast path + `INSTANCES` `Load4` + scoped UAV barriers, plus `LARP_RT_FAST_TRACE` (`PREFER_FAST_TRACE` for TLAS & static BLAS).
  - Ported scoped Enhanced `D3D12_BUFFER_BARRIER`s, `#1477` 64→1 group-aggregated clamp atomics, `#1437`/`#1447`/`#1459`/`#1526`/`#1713`/`#1716` (CLOCK-pinned RTV/DSV cache, seqlock `regions.rs`, `OnceLock` plans, macro-tile LUT detile/tile), `#1712` pre-decoded `[u64; 4]` records & lock-free `mirror_sampler_fast`, `#1432` chunk-stealing `WideBatch`, `#1400` `IN_AIR` fast path, `#1700` single-pass store classifier, `#1640` non-blocking quad-mask base-PSO fallback, and `#1684`/`#1719` sharded parallel PSO blob writers + 256-bucket `DiskIndex` (**world entry dropped from `52.4 s` → `42.4 s`**).
  - Ported GIMZZY `sendprep` (`LARP_SEND_AS_PREPARED`, splitting heavy submissions into up to 3 dependency-closed groups for up to **1.29 ms/frame** of CPU/GPU overlap and **+4–7 FPS 1% low**), `placeline` (`LARP_PLACE_MOVE`, promoting hot spilled read-only shadows back into VRAM up to 64 MiB/frame), and `cullfirst` (`LARP_CULL_FIRST`, preventing depth-pyramid/culling PSO skips).
- **Shader Translator & Correctness Fixes (`larp-shader`, `larp-gpu`, `larp-hle`):**
  - Ported GIMZZY `meshexact`/`meshcounts` (`LARP_MESH_EXACT`, exact `setMeshOutputCounts`), `interphigh` (`LARP_INTERP_HIGH_HALF`, fixing `v_interp_p2_f16` high half/clamp/omod), and `f16native` (`LARP_F16_NATIVE`), plus upstream `#1092`, `#1140`, `#1769`/`#1874`, `#1860`, `#1837` (signed overflow SCC), and `#1465` (barrier widening guard).
  - Ported `#1418` purple-outline NaN/visibility guards (`7c649c422f6208e4`, `b96880482a17f632`, `c4183d3cbee28e8e`) and 9 upstream stability/correctness fixes (`#1436` thick 3D mip layout, `#1127` APU checked bounds, `#1864` null staged SRVs, `#1755` `stage::changed`, `#1735` slot recycle race, `#1820` typed buffer validation, `#1818` neutral gray waiting texture fallback, `#1774` readback seqlock race, `#1679` zero-alloc replacement hash lookup).
- **Themed In-Game Overlays & Launcher UX (`vodka-launcher.exe` `0.3.0`):**
  - Synchronized all 3 in-game overlays (`F9` performance HUD, `F10` menu, Compiling Pipelines banner) to the launcher's active palette via `LARP_OVERLAY_THEME` (default Ember dark + orange).
  - Moved Palette Studio into **Settings → Game & Paths**, added an interactive **Settings → Keybinds** tab backed by `bindings.ini` (`bindings.rs`), and added a Lazy Pipelines visual-stutter warning.
- **Fat LTO + Profile-Guided Optimization (`vodka.exe`, `x86-64-v3`):**
  - Built with `lto = "fat"`, `codegen-units = 1`, and a merged `9.71 MB` LLVM PGO profile (`31,246` functions, `539B` counter hits) trained across both Prologue and dense 7000+ draw City — delivering an extra **+4.10 FPS median / +4.50 FPS on `500–2000` draws / −0.50 ms CPU prep** on top of Round 3.5 thin-LTO, with `_Mtx_init_in_situ` verified for full VC++ Redistributable compatibility.

### Benchmark Summary (`v0.3.0` — RTX 3070 8 GB + Ryzen 5 7600, 1080p Series S, DLSS Quality, Hardware RT ON, Native / No FG)

- **Apples-to-Apples Same-Path `v0.2.2` → `v0.3.0` (`LARP_CARD_TIMES=1`, `-Fast`):**
  - Overall Median: `38.70` → **`50.00 fps` (`20.00 ms`, +29.2% / +11.30 FPS)**
  - Overall Mean: `39.67` → **`47.14 fps` (+7.47 FPS)** · 1% Low: `25.40` → **`33.40 fps` (+31.5% / +8.00 FPS)**
  - CPU Prep Median: `6.20 ms` → **`3.00 ms` (>2× faster)** · `500–2000` draws: `49.50` → **`55.70 fps`** · `3000–4500` draws: `30.20` → **`37.60 fps`**
- **Full 120 s Prologue (`-NoCardTimes`):** `49.70 fps` median, **`47.11 fps` mean**, `55.20 fps` (`500–2000`), `38.60 fps` (`3000–4500`), `36.90 fps` (`4500–7000`), **`42.4 s` world entry (−10.0 s vs v0.2.2)**, **`6415 MB` peak VRAM (−1,013 MB vs v0.2.2)**.
- **Full 120 s City (`-NoCardTimes`, 7000+ draws):** **`33.00 fps` median**, **`32.96 fps` mean**, `37.70 fps` (`3000–4500`), `33.10 fps` (`4500–7000`), `32.00 fps` (`7000+`), **`48.4 s` world entry**, **`5867 MB` peak VRAM**.

## 0.2.2 — NVIDIA Shadow, Water & Reflection Fixes + GPU/CPU Perf Pack

Ported battle-tested shadow, graphics, ray-tracing, and CPU/GPU performance fixes from Community Enhanced larp (`gamingwithhomie/larp`, GPL-3.0-or-later):

- **Tiled Sun, Hair & Local-Light Shadow Fixes (`#432`, `#1249`, `1903165`, `b7a19c6`, `eae4837`, `11db1ac`, `4e4e005`):**
  - Fixed 16×16 blocky/staircase local-light shadows (`CS_ShadowRenderTiledMiscCB`) and dark square sun/hair shadows on 32-lane NVIDIA GPUs (`9` `CS_ShadowRenderTiled*` programs now translate in exact wave-exchanged form with `LOOPS_OPEN` + Darner's `CS_TransmissionVolumetrics_Tiled` stall guard).
  - Fixed `R32_UINT` shadow classifier UAV typing, cascade tile-list scalar `UINT` SRV reads (`191ecaed66eea3b1.compute.hlsl`), and heap-picked buffer atomics on typed `R32_UINT`/`R32_SINT` views.
- **Water Mosaic, Car/Window Reflections & Shader Correctness (`#1090`, `#1293`, `#1347`, `#1691`):**
  - Added hand-written `1aa247ed3653b616.compute.hlsl` (`CS_TransmissionVolumetrics_GenerateTiles`) fixing the dark water tile mosaic near lights on NVIDIA (110 replacement shaders total).
  - Fixed approximate wave32 reflection/probe/shadow passes (`CS_GenerateShadowMasks*`, `CS_DeferredFallback_*`, `CS_Gather_Reference`, `CS_ResolveVBuffer_Voxels`, `CS_IrradianceCache_Shade*`, `CS_TV_Tiled*`) for cleaner vehicle paint and glass reflections.
  - Emitted `textureLoad.i32` for integer `image_load` views and widened/non-uniformed scalar descriptors joined across per-lane skips.
- **Ray-Tracing Stability & Performance (`7e0a7f0`, `d6fd4bf`, `#1690`):**
  - Added `RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES` to translated `RayQuery` calls for faster hardware triangle traversal.
  - Stripped `ALLOW_COMPACTION` on in-place BLAS updates to prevent NVIDIA `Xid 109` / 10 s `CardWait` hangs.
  - Guarded heap-indexed RT light records with `SHIFT_STRUCTURE` (`shows_structure`) to prevent RDNA 2 world-entry crashes.
- **GPU/CPU Hot-Path Optimizations (`#1587`, `#1576`, `#1683`, `#1223`, `#1642`):**
  - Zero-allocation write-watch clean-guard scan, binary-searched ahead runs, and single-block VEH fast path (`watch.rs`).
  - Stamped prefix cursor in `slotfree.rs` eliminating $O(N^2)$ deferred-free rescans.
  - In-place resting-block settlement in `pager.rs`, lock-free `peek_host_pipeline()` for read-only draw probes, and symmetric dual-CCD L3 domain pinning in `placement.rs`.

## 0.2.1 — Zero-Stutter Async PSO Compilation, Auto `nvprofile` & Series S TAAU Fallback

- **Async Geometry / Shadow / Depth-Only / Quad-Mask PSO Compilation** *(ported from OceanDrive by SpaYco)*: Non-lasting depth-tested world geometry, depth-only/shadow, and quad-mask geometry pipelines now compile asynchronously on background workers instead of stalling the render thread, eliminating almost all mid-gameplay shader-compilation stutters while keeping compute, bake, fullscreen lighting, post-processing, and UI passes synchronous. Set `LARP_WAIT_PIPELINES=1` to force synchronous compilation for deterministic benchmarks.
- **Slow PSO Stall Telemetry:** Any remaining synchronous `wait_for` pipeline stall `>= 50 ms` now logs its duration, kind (`compute`, `bake`, `graphics_depth`, `graphics_no_depth`), render-target count, and whether it compiled inline.
- **Automatic NVIDIA Shader-Heap Profile (`nvprofile`) on Play:** On NVIDIA GPUs, `vodka-launcher.exe` now silently ensures the driver shader-heap profile is registered for `vodka.exe` before launching (prompting UAC once only if administrator permission is needed, and continuing cleanly if declined).
- **Series S Native TAAU Fallback:** Hooks `frame_upscaler_pick_mode` even when DLSS/FSR is off or unavailable so Series S cleanly falls back from `FFX_FSR4` to the title's native TAAU instead of stalling or failing on unsupported Xbox FSR4 shaders.

## 0.2.0 — Auto-Updater & `vodka.exe` Rename

- **GitHub Releases Auto-Updater:** `vodka-launcher.exe` now checks `skuza-oss/vodka` GitHub Releases automatically on startup (plus a manual **Check updates** button in the sidebar footer). When a newer release is available, clicking **Update & Restart** downloads `vodka-win64.zip`, verifies its SHA-256 digest against `SHA256SUMS.txt`, updates `vodka.exe`, `shader-replace/`, `scripts/`, and self-replaces `vodka-launcher.exe` atomically while preserving saves (`data/`), `settings.ini`, shader caches, and installed runtimes.
- **Renamed Core Executable to `vodka.exe`:** Renamed the core runner binary from `larp.exe` to `vodka.exe` across Cargo packaging, release builds, and the launcher UI. Existing `launcher-config.json` files pointing to `larp.exe` automatically migrate to `vodka.exe` on load.

## 0.1.1 — Heat Haze Toggle, App Icon & MSVC Compatibility Fix

- **Heat Haze Toggle (`heat_haze` / `LARP_HEAT_HAZE=0`):** Added an experimental **Heat Haze** toggle in **VODKA → Settings → Graphics → Post-Processing & Screen Effects**, `settings.ini`, and the in-game `F10` menu. Patches the 4 `PS_EarlyComposite_HeatHaze_*` pixel shaders and 2 `CS_*ApplyDiffusionInScattering_HeatHaze` compute shaders to take their built-in zero-heat-haze paths — skipping heat shimmer distortion, motion-vector perturbation, and 6–8 spherical noise texture samples per pixel while keeping sky and atmospheric in-scattering intact.
- **Fixed `0xc0000005` in `MSVCP140.dll!_Mtx_lock` on older VC++ Redistributables:** Compiled `D3D12MemAlloc.cpp` with `_DISABLE_CONSTEXPR_MUTEX_CONSTRUCTOR` so `larp.exe` initializes `std::mutex` safely on every Visual C++ 2015–2022 Redistributable version (`< 14.40` and `>= 14.40`).
- **VODKA `V` App Icon:** Replaced the launcher executable icon with a multi-resolution (`16×16`–`256×256`) Ember dark + orange `V` icon.

## 0.1.0 — VODKA (by skuza)

First standalone Windows x64 release of **VODKA**. It includes an x86-64-v3 core binary (`larp.exe`), the custom-titlebar **VODKA** Tauri v2 desktop launcher (`vodka-launcher.exe`) with the default dark + ember-orange theme, 109 compiled replacement shaders, a SHA-256 manifest, and a verified runtime downloader (`scripts/get-runtimes.ps1`).

| Sprint | Changes |
| --- | --- |
| 1 | Removed recurring draw, barrier, and range allocations, reduced lock and COM traffic, and added 1080p output and DLSS controls. |
| 2 | Coalesced copy-queue drains, reduced descriptor allocation overhead, cached root signatures, and added integer-range DXIL optimizations. |
| 3 | Hoisted redundant descriptor operations, vectorized raw buffer loads, simplified sampler and lane operations, and added depth-of-field and foliage replacements. |
| 4 | Bypassed a redundant geometry-shader path, deferred state replay, and improved depth-twin and barrier handling. Added fast-math and native DXIL operations where applicable. |
| 5 | Coalesced command lists and batched ray-tracing BVH barriers. Widened more raw loads and added native SM 6.6 replacements for classification, terrain, and deferred lighting. |
| 6 | Coalesced maintenance lists, reused ray-tracing work, and made NIS sharpening zero-copy. Added native floating-point class tests, fold optimizations, and post-processing and foliage replacements. |
| 7 | Extended copy-back coalescing and read-only depth-twin synchronization. Removed redundant bitcasts, widened more loads, and added native SM 6.6 replacements for mesh and global illumination shaders. |
| 8 | Coalesced trailing copy-back and comparison work, tightened depth-twin subresource synchronization, and trimmed a 128 MiB spare DEFAULT heap. Added guarded select elimination and further Wave32 replacements for material masks, pedestrian meshes, cloud, and hair shaders. |
| Release Polish | Fixed `DepthFunc = EQUAL` Z-fighting black spots on character skin/clothing below the neck by keeping RDNA2 unfused `v_mad_*` / `v_mac_*` as separate `fmul + fadd` (disabling `FMad` contraction and LLVM `fast` `UnsafeAlgebra` flags in `larp-shader`, and using exact `precise` unfused `SV_Position` math in `ped_mesh_common.hlsli`). Restored `precise` qualifiers on the 83 stock RT/compute replacement shaders. Added `larp prepare-shaders` for offline disk cache prewarming with live progress output. Built the player-first minimal monochrome Tauri v2 launcher with instant auto-save, clean underline settings tabs, contextual option dimming, quick graphics controls on Play, built-in **Universal MFG-Unlocker v1.7.3** (`dashdogy/MFG-Unlocker`) for native RTX 20/30/40 Streamline DLSS Frame Generation + Reflex, live palette studio, and verified runtime manager. Fixed `LARP_CAPTURE` (`note_gpu_work`) so full-res 1080p PNG captures work reliably. |
| Community Fixes | Ported 16 verified stability, accuracy, VRAM, and performance fixes from [gamingwithhomie/larp](https://github.com/gamingwithhomie/larp): save-slot recovery & identity checks (`d522834`, `4a13f4b`), unfilled indirect draw/mesh record guards (`037e2b7`), rebound descriptor stride-table lifetime retention (`a3eef66`), GPU-owned buffer copy synchronization (`c2821e4`), disjoint GPU write-range readback preservation (`eb7ea1f`), byte-exact BC7 dictionary index decoding (`7aecddd`), `Wait32BitValueX` guest mask enforcement (`7f6b7a3`), Chapter 1 boat/binoculars view-finish hang fix (`cf2ef8f`), per-submission buffer upload deduplication (`a7b8618`), auto-lowered stream budget on `<10 GiB` GPUs (`a086408`), earlier unused mip & idle upload arena reclamation (`e159429`), 64 MiB shadow snapshot pool cap with lock-free drops (`ed3d31d`), `RwLock` on RT structure map + cached `empty_gpu`/`counts_gpu` addresses (`da4376e`), hoisted 3×4 transform loads in the RT `TRIANGLES` compute shader (`8a84753`), and idle `query::drawn` fast-path + diagnostics-gated `halves` atomics (`de3ab30`). |

| Post-Processing | Ported experimental post-processing screen-effect toggles from Darner `v2026.12.04.01` / VIda / ZiZc3 VI-Patch & `gamingwithhomie/larp` PR #591: **Depth of Field** (`depth_of_field`), **Vignette** (`vignette`), **Aim & Speed Vignette** (`aim_vignette`, build 1.0.2.1), and **Dark Screen Edges** (`dark_edges`), with per-program shader cache keying (so only the ~10–13 modified shaders re-translate when toggled off), composite shader-replacement bypass when stripped, in-game `F10` menu entries, and dedicated **Post-Processing & Screen Effects** toggles in **VODKA → Settings → Graphics**. |

D3D12 submissions fell from **152.5 to 78 command lists per frame**. Level 1–5 DXIL compiler optimizations removed **more than 28,000 static DXIL instructions** from the benchmark shader corpus.

### Benchmark Summary (Prologue Cutscene — RTX 3070 8 GB, 1080p, Series S, DLSS Quality, Hardware RT ON, Native / No FG, 8 workers, Warm Cache)

- **Original `cnf` v2 (`ce75e9b`):** `40.20 fps` median (`25.60 ms`), `36.34 fps` mean, `60.5 s` load, `7511 MB` peak VRAM.
- **VODKA Final (`x86-64-v3`):** **`49.70 fps` median (`20.10 ms`, +23.6%)**, **`45.59 fps` mean (+25.5%)**, **`52.4 s` load (-13.4%)**, **`7428 MB` peak VRAM (-83 MB)**.
  - `500–2000` draws: `43.80` → **`52.50 fps`** (+19.9%)
  - `2000–3000` draws: `32.70` → **`47.90 fps`** (+46.5%)
  - `3000–4500` draws: `27.60` → **`35.90 fps`** (+30.1%)
  - `4500–7000` draws: `31.50` → **`35.90 fps`** (+14.0%)

The project is GPL-3.0-or-later and credits VIctory, XCL, Darner, larp (CNF build), and community contributors in the [README](README.md). The source and release archives contain no game files, game code, game assets, or proprietary SDK binaries. See [LICENSE](LICENSE) for the distribution terms.
