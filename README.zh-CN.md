# vodka-rdna

[![Discord](https://img.shields.io/badge/Discord-加入-5865F2?logo=discord&logoColor=white)](https://discord.gg/UbvZsSkxz)
[![QQ 群](https://img.shields.io/badge/QQ%20群-1137057759-12B7F5?logo=tencentqq&logoColor=white)](#社区)

[English](README.md) · **简体中文**

让 [VODKA](https://github.com/skuza-oss/vodka) 能在 **AMD Radeon 显卡**上运行的分支。VODKA 是 skuza 基于 `larp`（Xbox Series 兼容层）做的高性能分支，只支持 NVIDIA：在 AMD 显卡上编译着色器时会崩溃。本分支修复了这个问题。它用**你自己的游戏副本**，在 Windows PC 上运行这款游戏的 Xbox Series 版本。

> **本仓库不包含任何游戏文件、游戏素材、存档、缓存或专有 SDK 文件。** `shaders/replace` 里有 12 个来自 VODKA 的替换着色器（也编进了 `vodka.exe`），它们由游戏自身着色器的翻译结果改写而来。你需要自己的游戏副本。本项目与游戏的开发商和发行商无关，也与 VODKA 的作者无关。

## 本 fork 的手柄改动（DualSense PS5 Parity 1.3）

本仓库在 vodka-rdna 之上原样移植了 [dualsense-ps5-parity](https://github.com/Chris346logo/dualsense-ps5-parity) 1.3 的全套 PS5 手柄栈：

- 自适应扳机与灯条：读 pad class apply 的 PS5 效果对象，26/26 与 PS5 逐字节一致
- 触觉：游戏侧 `Haptics_PS5_Gain` 加 1.3 kHz Kaiser 窗低通（385 抽头，48 kHz）；另有 R2 油门 notch、自适应限速、PS5 马达拆分曲线、车辆引擎触觉
- 手柄扬声器：PS5 的 Pad 混音组加 selector 6（电话、来电、警用电台）
- SDL 独占手柄并行输出报告（`SDL_SendGamepadEffect`），触摸板在地图上单指平移、双指捏合缩放

发布在本仓库的[发布页](https://github.com/w-noah/vodka-rdna/releases)，资产名仍是 `vodka-rdna-win64.zip` + `SHA256SUMS.txt`，启动器的更新功能只认这里。神经渲染的 `vodka-nr-win64.zip` 也一并发布，解到 `vodka.exe` 旁即可。

## 当前状态

**早期版本，只在一张显卡上测试过。** 在 RX 7900 XTX（RDNA 3）上，游戏可以启动、编译完全部着色器、进入游戏世界并正确渲染，连续运行 7 分钟没有出错。

- 没有在其他显卡上测试。RX 6000 和 RX 9000 系列可能还需要更多修复。
- 第一次启动时，世界刚出现、管线还在编译的那一刻，出现过一次显卡驱动重置（`0x887A0006`）。之后的启动都正常。如果你遇到，重新启动即可。
- 发布包含 VODKA 的启动器（`vodka-launcher.exe`，只从本分支的发布页更新），也可以用 `play.ps1` 从命令行启动：见[快速开始](#快速开始)。
- 基于 VODKA v0.6.1。

## 快速开始

1. **下载**：在[发布页](https://github.com/w-noah/vodka-rdna/releases)下载最新的 `vodka-rdna-win64.zip`，解压到一个单独的文件夹，不要放进游戏文件夹。想校验下载，可以把 `Get-FileHash -Algorithm SHA256 .\vodka-rdna-win64.zip` 的结果和同一发布里的 `SHA256SUMS.txt` 对比。
2. **更新 AMD 显卡驱动**（Adrenalin），如果驱动比较旧。
3. **运行 `vodka-launcher.exe`**，选择游戏文件夹，让它下载运行时，然后点击 **Play**。请用 FSR，不要选 DLSS。或者用命令行：**在解压出的文件夹里打开 PowerShell**（按住 Shift 右键点击文件夹，选"在此处打开 PowerShell 窗口"），运行下面的命令，把路径换成你自己的游戏文件夹：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\play.ps1 -Game 'D:\Games\YourGameFolder'
   ```

   游戏文件夹就是包含 `MicrosoftGame.config` 及其所指 exe 的那个文件夹。路径会被记住，以后只需运行 `.\play.ps1`。
4. **第一次启动**
   - 脚本会从 [VODKA 自己的 v0.6.1 发布](https://github.com/skuza-oss/vodka/releases/tag/v0.6.1) 下载 VODKA 的替换着色器，并从微软和 AMD 官方下载 Direct3D 12 运行时和 AMD FidelityFX（`get-runtimes.ps1`，每个文件都会核对固定的 SHA-256；启动器的“运行库”页面也一样）。本仓库和它的发布包里不含着色器包：只有其中 12 个带 RDNA 4 修复的着色器编进了 `vodka.exe`，在 AMD 显卡上代替下载的版本（`LARP_GUARDED_SHADERS=0` 可关闭）。
   - 然后游戏窗口打开，在开始界面编译着色器和管线。在 Ryzen 7 9800X3D 上大约 10 分钟，最长可能 25 分钟。在开始界面按 A（或回车）；编译完成后游戏会继续。
   - 如果第一次启动时游戏自己关闭了，再运行一次 `play.ps1`。已经编译好的内容会保留，之后启动不到一分钟。

**`play.ps1` 的选项：**

| 选项 | 含义 |
| --- | --- |
| `-Console series-s` | Series S 模式：占用显存更少，适合 8 GB 显卡。默认 `series-x`。 |
| `-Resolution 2560x1440` | 输出分辨率。默认用游戏自己的（Series X 为 4K）。 |
| `-FrameRate 60` | 帧率上限。默认 60。 |

超分辨率、帧生成等设置在游戏内 **F10** 菜单和 `settings.ini` 里。AMD 显卡请用 FSR；DLSS 相关选项需要 NVIDIA 显卡。启动器和 `play.ps1` 共用同一个位置：存档和设置在 `%APPDATA%\app.vglalala.vodka-rdna\data`（如果游戏 exe 旁边有 `data` 文件夹，则用那个），缓存在 `%APPDATA%\app.vglalala.vodka-rdna\cache`。

游戏版本 1.0.2.1 的相机菜单也有第一人称提示，支持手柄和键盘。启动前设置环境变量 `LARP_NO_FIRST_PERSON_PROMPT=1` 可关闭原生提示及其钩子，仍可使用 **F7** 和 **F10** 菜单切换第一人称视角。

**遇到问题**：请到 [Issues](https://github.com/w-noah/vodka-rdna/issues) 反馈，附上显卡型号、驱动版本和该 `data` 文件夹里游戏目录下的 `crashes.log`。

**也可以先让你自己的 AI 来处理。** 发布包里的 `vodka-rdna-fix` 文件夹是给 AI 助手用的 skill：它会把每次尝试的日志单独收集起来，先排查常见原因，再从游戏约 400 个 `LARP_*` 开关（大部分不在任何菜单里）中找相关的，在启动器里一次改一个来测试。修不好的，它会帮你写好 issue 并打包日志给我们。

- Claude Code、Codex 等能运行命令的 AI：把这个文件夹复制到 skills 目录（Claude Code 是 `%USERPROFILE%\.claude\skills\vodka-rdna-fix`），或者直接告诉它"读 `<发布包文件夹>\vodka-rdna-fix\SKILL.md` 并照做"，再描述问题。
- 聊天类 AI：上传 `SKILL.md` 和 `switches.md`，描述问题，然后在 PowerShell 里运行它给你的命令。
- 详细步骤，以及不用 AI 时要发哪些日志：`vodka-rdna-fix\HOW-TO-USE.zh-CN.md`。

### 手动 FSR 2× 帧生成的自适应帧调度（实验性）

在启动前设置以下环境变量，重启游戏后选择 FSR 2× 帧生成。

```powershell
$env:LARP_FSR_FG_PROXY = '0'
$env:LARP_FG_PACING = 'adaptive'
```

此模式使用独立的 DXGI 队列写入后缓冲区并提交画面，根据生成帧在 GPU 上完成的时间估算帧间隔，再延迟约半个间隔显示原始帧。最多保留一帧等待显示，可能影响延迟。建议用 PresentMon 对比相同场景下的实际显示间隔。

此模式要求使用原生交换链，关闭 AMD 代理、XeSS 帧生成和 Streamline。在手动 FSR 2× 模式下，它优先于 `LARP_FG_PACE_MADE`。关闭代理可能改变 FSR 版本，对比测试时请保持代理和版本设置一致。将 `LARP_FG_PACING` 设为 `default` 或删除该变量，然后重启游戏，即可恢复原有调度方式。

创建交换链时会选定队列。进入菜单或在游戏内关闭帧生成后，后缓冲区仍由该队列写入。要恢复原有队列，请切换到默认调度模式并重启游戏。

### AMD 上的神经渲染（DLSS 5，实验性）

在 FSR 或 XeSS 的输出画面上运行 NVIDIA 的 DLSS 5 神经渲染网络，支持 **RX 7000 和 RX 9000** 系列，默认关闭。网络的 D3D12 移植来自 mochizuki0323 的 [DLSSNR-AMD](https://gitlab.com/mochizuki0323/DLSSNR-AMD)，本分支在其外面加了一层 `vodka_nr.dll`（`native/nr`）。

**发布包不含模型。** 权重属于 NVIDIA，需要用你自己的 `nvngx_dlssnr.dll`（310.9.16 或 310.8.0）提取。

1. 从[发布页](https://github.com/w-noah/vodka-rdna/releases)下载 `vodka-nr-win64.zip`（1.4.2-pre.4 或更新版本；启动器的更新功能不会下载它），解压到 `vodka.exe` 旁边，应能看到 `nr\vodka_nr.dll`。
2. 在该文件夹里运行：

   ```powershell
   .\nr\dlssnr_extract_model.exe 'D:\path\to\nvngx_dlssnr.dll' .\nr\dlssnr-amd
   ```
3. 在启动器或 F10 菜单里把**超分辨率**设为 FSR 或 XeSS，再打开**神经渲染 (DLSS 5)**。菜单的状态行会显示耗时，或者说明缺什么。

| 设置项（`settings.ini`） | 环境变量 | 可选值 |
| --- | --- | --- |
| `neural_rendering` | `LARP_NEURAL_RENDERING` | `off`（默认）、`on` |
| `neural_rendering_scale` | `LARP_NEURAL_RENDERING_SCALE` | `100%`、`75%`、`50%`：网络的运行分辨率 |
| `neural_reuse` | `LARP_NEURAL_REUSE` | `off`、`1`、`2`、`3`：网络每运行一帧后重建的帧数 |

`LARP_NR_PATH` 可指定 `nr` 以外的文件夹。关闭后显存会归还。网络无法处理的帧保持超分后的原画面。

**性能开销**：在游戏之外测得的每帧 GPU 时间（RX 7900 XTX，1920×1080，`nr_bench.exe`，2026-12-18；测法以及 1440p、4K 数据见 [native/nr/BENCH.md](native/nr/BENCH.md)）：

| 网络 | 平均 | 显存 |
| --- | ---: | ---: |
| 100% | 9.4 ms | 826 MB |
| 75% | 5.6 ms | 649 MB |
| 50% | 3.3 ms | 489 MB |
| 100%，复用 1 帧 | 5.7 ms | 1461 MB |
| 100%，复用 3 帧 | 3.3 ms | 1461 MB |

建议先用 **75%**。帧复用也能用显存换帧数，但帧时间不均匀（约 10 ms 与 1 ms 交替），快速运动时画质也会下降。

**游戏内帧数**：RX 7900 XTX，1920×1080 原生分辨率，FSR，通过远程桌面，每组只跑了一次，仅供初步参考（2026-12-18）：

| 网络 | 平均帧数 |
| --- | ---: |
| 关闭 | 52 |
| 100% | 35 |
| 100%，复用 1 帧 | 41 |
| 100%，复用 3 帧 | 46 |

**颜色：** 这里之前写过帧复用会让画面偏蓝。那是拿不同运行的截图对比得出的，镜头朝向并不相同。用同一张固定画面测试，帧复用对平均颜色的影响最多约 1%；在游戏里同一次运行中切换，也没有发现偏色（2026-12-18）。

**搭配 XeSS：** 1920×1080 原生分辨率、100%，跑了一次 90 秒，平均 37 帧，没有报错。

**尚未测试：** 帧生成与网络同时使用、从较低分辨率超分时使用网络、XeSS 之后的帧复用、其他场景，以及 RX 7900 XTX 以外的显卡。

## 社区

- Discord：[discord.gg/UbvZsSkxz](https://discord.gg/UbvZsSkxz)
- QQ 群：**1137057759**

## AMD 上的性能

测试平台：RX 7900 XTX，Ryzen 7 9800X3D，32 GB 内存。设置：Series X，输出 1920×1080，未设置超分，光线追踪开，60 帧上限，帧生成关，缓存已预热。每轮在开场场景中测 120 秒（镜头持续转动），之前先稳定 30 秒，记录每一帧的时间（`LARP_FRAMETIMES`）。测试日期 2026-12-11。

| 轮次 | 平均帧率 | 1% 低帧 | 0.1% 低帧 | 最长一帧 |
| --- | ---: | ---: | ---: | ---: |
| 1 | 41.1 | 36.5 | 34.9 | 29.0 毫秒 |
| 2 | 41.1 | 36.3 | 34.2 | 29.8 毫秒 |
| 3 | 42.5 | 37.7 | 36.1 | 28.8 毫秒 |
| **平均** | **41.6** | **36.9** | **35.1** | |

三轮中没有任何一帧超过 30 毫秒。这些数据不能和 VODKA 自己的 NVIDIA 数据或其他分支公布的数据直接比较：显卡、场景和设置都不同。

## AMD 上原来的问题和我们的改动

VODKA 从不检查显卡是不是 AMD，所以 larp 的 AMD 版本里那些兼容措施它都没有；而且它自己的一处改动会让 AMD 驱动崩溃。

- **着色器编译崩溃**（`amdxc64.dll+0xe8f875`，每次启动都会发生）。VODKA v0.4.7 让每个已加载视图的尺寸查询都使用单独的句柄，AMD 的编译器在这样生成的三个光线追踪解析着色器上崩溃。现在只有缓冲区的尺寸查询使用单独句柄，和 larp 的做法一致。
- **AMD 兼容措施，检测到 AMD 显卡时自动开启**（来自 larp 的 AMD 版本）：
  - 光线追踪结构构建器的原子操作前加内存栅栏（`LARP_BVH_FENCES`）；
  - 像素着色器里的统一描述符索引从第一条 lane 读取（`LARP_HEAP_FIRST_LANE`）；
  - 跨组屏障的 UAV 设为全局一致（`LARP_COHERENT_VIEWS`）；
  - 被丢弃的像素在丢弃处直接退出（`LARP_NO_LIVE_QUADS`）；
  - 在此基础上，所有像素都越过丢弃继续执行，被丢弃的像素在最后才丢弃，天空下的树叶不再有阶梯状描边（`LARP_KILLS_GO_ON`，larp #3535；RX 6000 显卡上默认关闭，设为 `all` 可开启；也可以填着色器哈希列表）；
  - 位域和宽乘法改用普通整数运算（`LARP_PLAIN_INTS`）；
  - 无法按 64 lane 翻译的程序改用 32 lane 的形式；
  - 管线编译线程最多 8 个，并跳过可破碎玻璃的预处理着色器（`LARP_AMD_GLASS_PREPASS=1` 可恢复）。

  每个开关都可以设为 `0` 或 `1`；在 NVIDIA 显卡上它们不改变任何行为。
- **视图堆固定为 1,000,000 个视图**（`LARP_UNCAPPED_VIEWS=1` 使用更大的堆）。替换着色器里写死了这个堆的槽位；larp 的 AMD 版本发现，AMD 上用更大的堆时游戏世界会全黑。
- **工具**：`LARP_FRAMETIMES=<文件>` 记录每一帧的间隔；`LARP_PIPELINE_TRACE`、`LARP_PREPARE_ONLY`、`LARP_PREPARE_SAVE` 用来找出让驱动编译器崩溃的着色器。

## 配置要求

- **AMD Radeon 显卡**，支持 Direct3D 12、Shader Model 6.6 和硬件光线追踪。只在 RX 7900 XTX 上测试过。NVIDIA 显卡请直接用 [VODKA](https://github.com/skuza-oss/vodka)。
- Windows 10 或 11 x64，支持 AVX2 的 x86-64-v3 处理器。在 AMD Zen 5 处理器（Ryzen 9000）上，启动器会运行为其编译（AVX-512）的 `vodka-znver5.exe`；可在 设置 → 高级 → Zen 5 优化版本 中关闭。
- 程序旁边需要 Microsoft Direct3D 12 Agility SDK 1.620.2 和 AMD FidelityFX（`play.ps1` 会自动下载）。
- 你自己的 Xbox Series 版游戏副本。

## 更多

VODKA 自带的功能说明（超宽屏、键鼠操作、后期特效开关、Mod 等）、从源码构建的方法和完整致谢，请看[英文 README](README.md#using-it-from-vodkas-guide)。

## 许可证和致谢

vodka-rdna 和 VODKA 一样，使用 **GPL-3.0-or-later** 许可证。

- **VODKA**（skuza 及贡献者）是本分支的基础：除了上面的 AMD 改动，其余全部来自他们。[skuza-oss/vodka](https://github.com/skuza-oss/vodka)
- 神经渲染网络的 AMD 移植来自 mochizuki0323 的 **DLSSNR-AMD**（MIT），其中 RDNA 3 部分基于 **mauri870** 的 DLSSNR-RDNA3 和 **TheAutomatic** 的工作，HDR 处理来自 **RenoDX**（MIT）。[DLSSNR-AMD](https://gitlab.com/mochizuki0323/DLSSNR-AMD)
- AMD 兼容措施移植自 **larpcity/larp** 的 AMD 版本和 **iceboerg00/larp-amd**。
