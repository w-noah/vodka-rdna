# vodka-rdna-fix：让你的 AI 修好游戏，或者把对的日志发给我们

`vodka-rdna-fix` 是一个交给你自己 AI 助手用的文件夹。它会读你的日志，先排查常见原因（虚拟内存、驱动、显卡选择、游戏文件），再从游戏约 400 个隐藏的 `LARP_*` 开关里找相关的，在启动器里一次改一个来测试。修不好的话，它会帮你写好问题报告并把日志打包。

文件夹里有：

| 文件 | 作用 |
| --- | --- |
| `SKILL.md` | AI 照着执行的说明 |
| `switches.md` | 所有 `LARP_*` 开关和它们的作用 |
| `collect.ps1` | 把每一次尝试的日志单独存成一份 |
| `switch.ps1` | 在启动器里打开或关闭开关、诊断模式，并且可以一键还原 |

文件夹放哪都行，放在 `vodka-launcher.exe` 旁边最方便（发布包里本来就在那）。

---

## 一、用能执行命令的 AI（Claude Code、Codex、Cursor 等）

1. Claude Code：把文件夹复制到 `%USERPROFILE%\.claude\skills\vodka-rdna-fix`。
   其他 AI：直接告诉它文件夹在哪。
2. 告诉它出了什么问题，例如：
   > 读 `D:\vodka-rdna\vodka-rdna-fix\SKILL.md` 并照着做。我在 Frogswater 农场进红色房间时游戏崩溃，错误码 0x887A0006。
3. 按它说的做。一般是：关掉启动器，再开游戏玩到问题出现，然后再关掉启动器。每试一次，AI 都会收集一份日志。
4. 最后要么问题解决，要么得到 `issue.md` 和 `vodka-rdna-report-<时间>.zip`，发到 GitHub（见第四部分）。

## 二、用聊天类 AI（ChatGPT、Claude.ai、DeepSeek、Kimi、豆包等）

1. 上传 `SKILL.md` 和 `switches.md`，说出问题。
2. 它会让你运行命令。打开 PowerShell（开始菜单搜 `powershell`），粘贴进去，例如：
   ```powershell
   powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\collect.ps1" -Label first-look
   ```
3. 把生成的 zip 上传给 AI，或者把 `summary.txt` 的内容粘贴给它。
4. 要试某个开关时，AI 会告诉你在启动器里怎么加：**Settings（设置）→ Custom Environment Variables（自定义环境变量）**，名称填 `LARP_...`，值填 `...`。

## 三、不用 AI：自己收集日志

1. 启动器 → **Console（控制台）** → 打开 **Diagnostic Mode（诊断模式）**。开着它游戏会变慢，这是正常的；它会记下出错时显卡在做什么。
2. 点 **Play**，重复会出问题的操作，直到问题出现。
3. 关掉启动器，在 PowerShell 里运行：
   ```powershell
   powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\collect.ps1" -Label crash
   powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\collect.ps1" -Bundle
   ```
   第一条保存这一次的日志，第二条把所有日志打成一个 zip。PowerShell 会显示 zip 的位置，文件夹是 `%LOCALAPPDATA%\vodka-rdna-help\`。
4. 再把 **Diagnostic Mode** 关掉。

不会用 PowerShell？在启动器里点 **Console → Zip Logs for a Report**，会在桌面生成一个 zip。

## 四、要发给我们什么

打开 [Bug 报告](https://github.com/VGLALALA/vodka-rdna/issues/new?template=bug_report.yml)。如果已经有人开了同样问题的 issue，就在那个 issue 下面回复。

- **zip 文件**：`vodka-rdna-report-<时间>.zip`（或启动器 Zip Logs for a Report 生成的那个）。直接拖进输入框。GitHub 单个文件最大 25 MB；超过的话，删掉较早几次尝试里的 `.dmp` 文件，再打包一次。
- **表单内容**：版本、显卡和显存、AMD 驱动版本、CPU 和内存、Windows 版本、Series X 还是 S、分辨率、超分和帧生成、在什么时候出问题。如果 AI 写了 `issue.md`，直接照着填。
- **怎么复现**：具体步骤。附上存档会很有帮助（把存档压缩后上传）。
- **已经试过什么**，以及每次的结果。

如果要自己找日志：

| 日志 | 位置 |
| --- | --- |
| `launcher.log` | 启动器 → Console → Open Logs Folder |
| `crashes.log` | `<data 文件夹>\7952987A\crashes.log`（data 文件夹在 Settings → Game & Paths 里） |
| `settings.ini` | 同一个 data 文件夹（你的 F10 设置） |
| `crash-*.dmp` | 在 `crashes.log` 旁边，需要开着诊断模式 |

**隐私**：这些 zip 会把你的 Windows 用户名替换成 `<user>`，并隐藏所有不是 `LARP_` 开头的自定义变量。里面没有你的存档，也没有游戏文件。只要你自己不发出去，就不会上传到任何地方。

## 还原 AI 改过的所有设置

```powershell
powershell -ExecutionPolicy Bypass -File "D:\vodka-rdna\vodka-rdna-fix\switch.ps1" -Restore
```

这会把启动器设置恢复成第一次修改之前的样子。运行前先关掉启动器。

## 遇到问题

- **提示"禁止运行脚本"**：用上面带 `-ExecutionPolicy Bypass` 的完整命令。
- **提示"No launcher-config.json found"**：先打开一次 `vodka-launcher.exe` 再关掉，然后重新运行命令。
- **提示"Close the launcher and the game first"**：启动器关闭时会保存设置，会把改动覆盖掉。先关掉它，再重新运行命令。
