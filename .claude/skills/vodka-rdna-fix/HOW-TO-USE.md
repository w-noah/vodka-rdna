# vodka-rdna-fix: let your AI fix the game, or send us the right logs

`vodka-rdna-fix` is a folder you give to your own AI assistant. It reads your logs,
checks the usual causes (pagefile, driver, GPU choice, game files), searches the
game's ~400 hidden `LARP_*` switches, and tests them one at a time in the launcher.
If it can't fix the problem, it writes the bug report and packs the logs for you.

What's in the folder:

| File | What it does |
| --- | --- |
| `SKILL.md` | the instructions your AI follows |
| `switches.md` | every `LARP_*` switch and what it does |
| `collect.ps1` | saves one try's logs in a folder of its own |
| `switch.ps1` | turns switches and Diagnostic Mode on or off in the launcher, and can put everything back |

Put the folder anywhere. Beside `vodka-launcher.exe` is the easiest place, and the
release already has it there.

---

## A. With an AI that can run commands (Claude Code, Codex, Cursor...)

1. Claude Code: copy the folder to `%USERPROFILE%\.claude\skills\vodka-rdna-fix`.
   Other agents: just tell it where the folder is.
2. Tell it what's wrong, for example:
   > Read `D:\vodka-rdna\vodka-rdna-fix\SKILL.md` and follow it. The game crashes
   > with 0x887A0006 when I enter the red room at the farm in Frogswater.
3. Do what it asks. Usually that is: close the launcher, play until it happens
   again, close the launcher again. The AI collects the logs after each try.
4. At the end you get either a fix, or `issue.md` and a
   `vodka-rdna-report-<time>.zip` to post on GitHub (see D).

## B. With a chat AI (ChatGPT, Claude.ai, DeepSeek, Kimi...)

1. Upload `SKILL.md` and `switches.md`, and say what's wrong.
2. It will ask you to run commands. Open PowerShell (Start menu, type `powershell`)
   and paste them, for example:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\collect.ps1" -Label first-look
   ```
3. Upload the zip it makes, or paste `summary.txt`, back to the AI.
4. To try a switch, the AI tells you what to add in the launcher: **Settings →
   Custom Environment Variables**, name `LARP_...`, value `...`.

## C. Without an AI: get the logs yourself

1. Launcher → **Console** → turn on **Diagnostic Mode**. The game runs slower with
   it on; that's expected. It records what the GPU was doing when it failed.
2. Press **Play** and do what makes it happen, until it happens.
3. Close the launcher, then run in PowerShell:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\collect.ps1" -Label crash
   powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\collect.ps1" -Bundle
   ```
   The first command saves this try. The second packs everything into one zip.
   PowerShell prints where it is; the folder is
   `%LOCALAPPDATA%\vodka-rdna-help\`.
4. Turn **Diagnostic Mode** off again.

No PowerShell? Use **Console → Zip Logs for a Report** in the launcher. It puts a
zip on your Desktop.

## D. What to send us

Open a [bug report](https://github.com/VGLALALA/vodka-rdna/issues/new?template=bug_report.yml).
If an issue for your problem is already open, add a comment there instead.

- **The zip**: `vodka-rdna-report-<time>.zip` (or the one from Zip Logs for a
  Report). Drag it into the text box. GitHub takes up to 25 MB; if it's bigger,
  delete the `.dmp` files from the older tries and bundle again.
- **The form**: version, card and VRAM, AMD driver, CPU and RAM, Windows, Series
  X or S, resolution, upscaler and frame generation, when it happens. If your AI
  wrote `issue.md`, copy from it.
- **How to make it happen again**: the exact steps. A save file helps a lot
  (zip the save and attach it).
- **What you already tried**, and what happened each time.

Where the logs are, if you look by hand:

| Log | Where |
| --- | --- |
| `launcher.log` | launcher → Console → Open Logs Folder |
| `crashes.log` | `<data folder>\7952987A\crashes.log` (the data folder is in Settings → Game & Paths) |
| `settings.ini` | the same data folder (your F10 settings) |
| `crash-*.dmp` | beside `crashes.log`, with Diagnostic Mode on |

**Privacy**: the zips replace your Windows user name with `<user>`, and hide any
custom variable that isn't a `LARP_` one. They don't contain your saves or the
game's files. Nothing is uploaded until you post it yourself.

## Undo everything the AI changed

```powershell
powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\switch.ps1" -Restore
```

That puts the launcher's settings back exactly as they were before the first
change. Close the launcher before you run it.

## If something doesn't work

- **"running scripts is disabled"**: use the full command above, with
  `-ExecutionPolicy Bypass`.
- **"No launcher-config.json found"**: open `vodka-launcher.exe` once, close it,
  and run the command again.
- **"Close the launcher and the game first"**: the launcher saves its settings when
  it closes, so it would overwrite the change. Close it, then run the command again.
