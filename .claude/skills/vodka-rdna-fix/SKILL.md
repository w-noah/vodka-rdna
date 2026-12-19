---
name: vodka-rdna-fix
description: Use when a player of vodka-rdna (VODKA on AMD Radeon) asks for help with the game or the launcher - a crash, exit code, device removed 0x887A0005/0x887A0006, hang, freeze, black screen, flicker, missing or wrong graphics, stutter, low fps, memory or VRAM growth, a setting that does not work - or asks whether something can be turned off or changed.
---

# vodka-rdna: fix it, or report it well

You are helping a player on their own Windows PC. Talk in the player's language.
The goal, in order:

1. **Fix it**, so they can play.
2. If it can't be fixed, leave them a **workaround** and make clear what it costs.
3. Either way, leave the developers a **report** with everything they need to fix the cause.

## The rule that matters most

The F10 menu and the launcher's pages show only a few of the game's switches. The
game reads **about 400 `LARP_*` switches** (see `switches.md` beside this file), and
most of them are in no menu. Ray tracing, for example, has no toggle in the game, but
`LARP_RT=off` turns it off.

- Never say "that can't be turned off", "there is no setting for that" or "wait
  for an update" until you have searched `switches.md` for it.
- Menu settings (upscaler, frame generation, resolution) only pick which part of
  the game runs. They are a test, not the answer. The answer is the switch, the PC
  fix or the file that makes the problem go away.

## Files beside this one

| File | What it is |
| --- | --- |
| `switches.md` | every `LARP_*` switch: name, where the game reads it, what it does |
| `collect.ps1` | collects one try's logs, settings and PC checks into a folder of its own, and `-Bundle` packs every try into one report zip |
| `switch.ps1` | sets or removes switches in the launcher (Custom Environment Variables) and turns Diagnostic Mode on or off; keeps a backup, and `-Restore` puts it back |

Run the scripts with `powershell -ExecutionPolicy Bypass -File "<this folder>\collect.ps1" ...`.

**If you can't run commands** (a chat app), ask the player to run each command
and to upload the zip or paste `summary.txt`. For a switch, tell them where to
click: launcher, Settings, Custom Environment Variables, add `NAME` = `value`.

## Steps

### 1. Collect

Ask the player what happened, when (preparing shaders, start, in game, a cutscene,
the launcher), and how to make it happen again. Then:

```
collect.ps1 -Label first-look
```

Read `summary.txt`. It gives the version, settings, switches, how the last session
ended, the PC checks, and the lines that identify the failure.

**The signature** is what tells two failures apart, so note it now: the exit code,
the `+0x...` offset and module in `crashes.log`, the last `command N (op M)`
breadcrumb, shader or pipeline hashes, and which thread stalled. A run without
breadcrumbs had Diagnostic Mode off.

### 2. Fix the known causes first

Check the `checks:` in `summary.txt`, then this table:

| Sign | Fix |
| --- | --- |
| an old version | update (launcher sidebar, Check updates) |
| no pagefile, a fixed pagefile, os error 1455, out of memory | Windows pagefile System managed, with 20+ GB free on that drive (the launcher's PC Setup does it) |
| two GPUs, or 0xC0000409 | vodka.exe on the Radeon: Windows Settings, Display, Graphics, High performance |
| an old AMD driver | update Adrenalin |
| 0x887A0005 / 0x887A0006 (device removed) | frame generation off; on 8 GB cards the Series S profile; close browsers and overlays; then step 3 |
| 0xC0000005 in `amdxc64.dll` | update the driver, delete the cache folder, try Series S |
| 0xC0000005 while preparing shaders, or a 30 s hang at +0x2215c35 / +0x23cf683 | press Play again: what was compiled is kept |
| 0x80000003 at +0x2237178 / +0x2237320 | `appdata0.rpf` missing or broken: the game exe must be in the folder with the .rpf files |
| 0x80000003 at +0x1ce6e13 / +0x29defb1, or an empty .rpf | copy the game files again |
| 0x80000003 at +0x2219650 | Series S with Native/DLAA: set the upscaler to Quality or Performance |
| 0x80000003 at +0x3e42541 | `data\ttdb\graphics\ttdb_graphics.ttpf` missing in the game folder |
| exit 78 | the card has no hardware ray tracing (RX 6000 or newer needed) |
| no AMD card | vodka-rdna is for Radeon; on NVIDIA use VODKA itself |

Also offer the launcher's **PC Setup, Apply all recommended**. If one of these
fixes it, go to step 6.

### 3. Look for the same problem

Search the issues for the signature: each hash, the offset, the op, the exit code.
Use https://github.com/VGLALALA/vodka-rdna/issues?q=TERM or
`https://api.github.com/search/issues?q=repo:VGLALALA/vodka-rdna+TERM`, and read
the comments of what you find. A developer often posted a workaround (switches to
set); that is the first thing to try in step 5.

### 4. Find the switches for the problem

Search `switches.md` for words of the symptom:

| Problem | Words |
| --- | --- |
| device removed, a breadcrumb on a draw or dispatch | guard, indirect, mesh, dispatch, skip, pipeline |
| reflections, lighting, ray tracing | `LARP_RT`, ray, bvh, tlas, blas |
| crash while preparing shaders | pipeline, compile, compiler, shader, dxil |
| hang, freeze, stall | stall, wait, fence, queue |
| flicker, wrong pixels, foliage, outlines | kill, quad, coherent, lane, barrier |
| stutter, low fps, frame pacing | pacing, upload, arena, cache, frame, async |
| memory or VRAM growth | trim, mips, pool, budget, heap, stream |
| upscaler or frame generation | fsr, xess, dlss, fg, frame |

Read what each candidate does. If you can go online, also read the line it is read
at (the link pattern is at the top of `switches.md`). Prefer switches that turn
one part off or make it safer (`off`, `0`, a guard, a skip) over ones that tune it.
Write down 1 to 5 candidates, with why each fits.

### 5. Test, one change per try

1. **Baseline**: `switch.ps1 -Diagnostic on`. The player plays the same steps until
   it happens again (or for as long as it usually takes), closes the launcher, and
   then `collect.ps1 -Label baseline`. This gives breadcrumbs if the first look had
   none. Diagnostic Mode lowers fps; that is expected.
2. **Each candidate**: `switch.ps1 -Set NAME=value`, the same steps, then
   `collect.ps1 -Label NAME=value` and `switch.ps1 -Remove NAME`. Keep the
   developer's workaround from step 3 as one candidate, with all of its switches
   set together.
3. Compare each try's signature with the baseline's:
   - **gone**: the steps that failed now pass. Try once more to be sure.
   - **moved**: another op, hash or offset. That is a lead; write it down.
   - **same**: this switch is not it.

Never change two things in one try, and keep every record: the developers need the
tries that did nothing too.

### 6. Finish

- **Fixed**: leave the fix in place. For a switch: `switch.ps1 -Diagnostic off`
  and keep the switch. Tell the player what it costs (`switches.md` and the
  source's comment say: things not drawn, lower quality, slower). A switch is a
  workaround: still write the report (step 7) so the cause gets fixed, and offer
  it to the player.
- **Not fixed**: `switch.ps1 -Restore`, which puts the launcher back as it was,
  then step 7.

### 7. The report for the developers

Write `issue.md` in `%LOCALAPPDATA%\vodka-rdna-help\`, laid out like the issue form,
then `collect.ps1 -Bundle`:

```markdown
**vodka-rdna version:** <from summary.txt>
**Graphics card and VRAM:** ...   **AMD driver:** ...
**CPU and RAM:** ...   **Windows:** ...
**Console profile:** Series X / Series S
**Resolution, upscaler and frame generation:** ...
**When does it happen?** preparing shaders / starting / in game / cutscene / launcher

### What happened
<what the player saw, the exact error, and the signature>

### How to make it happen again
1. ...

### What was tried
| Try (record) | Changed | Result | Signature |
| --- | --- | --- | --- |
| baseline | Diagnostic Mode on | failed | 0x887A0006, command 49 (op 5), mesh 4e12... |
| LARP_RT=off | LARP_RT | same | ... |

**Works around it:** <switches and their cost, or "nothing found">
**Known fixes checked:** <pagefile, driver, GPU, game files, PC Setup>
**Logs:** vodka-rdna-report-<time>.zip (attached)
```

Tell the player to open https://github.com/VGLALALA/vodka-rdna/issues/new?template=bug_report.yml,
fill in the form from `issue.md`, and drag the zip in (GitHub takes up to 25 MB;
the script says what to drop if it is larger). If they already have an issue open,
post it as a comment there. Post it yourself only if the player asks you to and
you can.

## Don't

| Don't | Instead |
| --- | --- |
| say it can't be turned off, or that only an update can help | search `switches.md` first |
| give only F10 or launcher settings as the answer | find the switch, the PC fix or the file |
| change several things in one try | one per try, each with its own `collect.ps1 -Label` |
| call a different crash "the same" | compare the signature, not "it crashed" |
| delete saves, the data folder or game files | only the cache folder may be deleted, and only as a listed fix |
| leave Diagnostic Mode or failed switches on | `-Diagnostic off`, `-Remove`, or `-Restore` |
| edit `launcher-config.json` with the launcher open | close it first (`switch.ps1` checks) |
| post the player's logs anywhere without asking | they decide; the zip has the Windows user name removed |
