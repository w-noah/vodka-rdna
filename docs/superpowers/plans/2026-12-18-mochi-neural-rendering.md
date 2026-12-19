# Mochi 神经渲染接入 vodka-rdna 实施方案

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 AMD 显卡上，让 vodka-rdna 在 FSR 超分之后运行 DLSS 5 神经渲染（NR），并可用"帧复用"以少量显存换回帧数。

**Architecture:** 把 Mochi（DLSSNR-AMD，MIT）的 D3D12 直通后端封装成独立的 `vodka_nr.dll`，只暴露一个小的 C ABI。vodka 在 `fsr::dispatch` 成功后、帧生成取输入之前，把同一条 host 命令列表交给它原地处理输出。Mochi 原本靠 MinHook 钩 D3D12Core 来跟踪命令列表；这里换成由 vodka 主动告知，不装任何钩子。

**Tech Stack:** Rust 1.98.1（MSVC）、`windows` crate、C++17（mingw-w64 交叉编译）、D3D12、GitHub Actions（ubuntu-24.04）。

**Spec:** 没有单独的设计文档，需求和设计依据都在下面的"设计依据"一节。

## 设计依据

| 事实 | 出处 |
|---|---|
| vodka 目前没有任何 NR 代码 | 在仓库内搜 `dlssnr`、`neural rend` 无结果 |
| FSR 分支已拿到颜色、深度、运动矢量、曝光、输出 | `crates/larp-gpu/src/fsr.rs` `dispatch` |
| 外部代码录制后，`state.after_foreign(list)` 会重放 vodka 自己的状态 | `crates/larp-gpu/src/draw.rs` |
| `list.hold(..)` 持有的对象在该列表重置时释放：已跑完，或从未提交 | `crates/larp-gpu/src/host.rs`，`fsr.rs` 已这样用 |
| Mochi 可在游戏自己的 D3D12 设备和命令列表上跑 | `windows/src/pe/nr_d3d12_passthrough_backend.hpp` |
| 7900 XTX（PCI `0x744c`）被识别为 RDNA3，网络走 FP16 | `windows/src/core/nr_gpu_arch_ids.hpp` |
| RX 9070 XT 上默认网络 1080p 为 3.27 ms，4K 为 12.67 ms；**没找到 RDNA3 的数据** | Mochi README |
| 7900 XTX 现状：1080p、未开超分、约 41.6 fps（约 24 ms 一帧） | vodka README |
| 本机 WSL 不可用（`REGDB_E_CLASSNOTREG`），也没有 mingw | 本机检查 |

### 显存能换多少帧数

**NR 网络本身换不了。** 它是约 150 层的串行计算，瓶颈是算力，多给显存不会变快。

| 手段 | 额外显存 | 帧数收益 | 代价 | 本方案 |
|---|---|---|---|---|
| 帧复用，单向不拆分（模式 2） | 待测，Task 6 记录 | NR 平均成本约为 `c/(N+1)` 加重建开销 | 快速运动和新露出的区域会变差；帧时间一重一轻 | **采用** |
| 帧复用，单向拆分（模式 1） | 多趟时再加一份工作显存（Mochi 给的数：1080p 约 0.2 GB，4K 约 0.7 GB） | 同上，更平稳 | 后半段要在 Present 时提交，得改 vodka 的提交路径 | 不做 |
| 帧复用，双向（模式 0、3） | 待测 | 同上 | 画面晚 1 到 2 帧，只能在 Present 处跑 | 不做 |
| vodka 自己的省显存措施（别名共享、小副本打包） | 不适用 | 无 | 预算达到 17 GB 的卡本来就不启用，7900 XTX 已在用显存换速度 | 不动 |
| 降低内部渲染分辨率（FSR Quality） | 更少 | 预计比上面都大，待测 | 画质 | Task 6 一并测 |

RDNA3 的工作显存约是 RDNA4 的 3 倍，因为 Mochi 会多建一份两倍大的 FP16 副本（`nr_d3d12_passthrough_net.cpp`）。预计 24 GB 的卡放得下，实际占用由 Task 2 给出。

以 24 ms 一帧估算，假设 NR 为 5 ms 且忽略重建开销：不复用约 34 fps，复用 1 帧平均约 38 fps。**这只是算术示意，不是测量值。**

## Global Constraints

- 上游固定为 DLSSNR-AMD 提交 `9419050`，不跟随 `main`。
- 仓库、发布包、CI 产物里都不得出现 `nvngx_dlssnr.dll`、`CC_SMALL_FP8.bin`、`CC_SILVER_AARDWOLD.bin` 或任何提取出的权重。模型只能由用户用自己的 DLL 提取（310.9.16 或 310.8.0）。
- NR 默认关闭。关闭时不加载 DLL，不产生任何 GPU 工作。
- NR 的任何失败都只能让该帧保持 FSR 的原输出，`fsr::dispatch` 仍返回 `ffx::OK`。
- 不在 vodka 进程里安装 MinHook 或任何 D3D12 钩子。
- 第一版只接 FSR，不接 XeSS 和 DLSS。
- 保留 Mochi、RenoDX 的 MIT 许可文本，随 DLL 一起发布。
- 仓库文件、提交信息和 PR 里不写本地上级目录的名字。
- 提交信息结尾加 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`。推送和开 PR 前先征得用户同意。

## Review Focus

1. 网络还在后台构建（刚进游戏、刚换分辨率）：画面应是正常的 FSR 输出，不黑屏、不卡住。→ Task 4
2. 模型文件缺失或版本不对：启动照常，菜单状态行说明缺什么。→ Task 3
3. 读档、切场景时 `reset` 为真：不能残留上一场景的影像。→ Task 4
4. 运动矢量是输出分辨率而非渲染分辨率：缩放必须按对应尺寸归一化，否则拖影。→ Task 4
5. RDNA2 或非 AMD 显卡上打开 NR：明确拒绝并说明原因，不崩溃。→ Task 3

## 文件结构

| 文件 | 职责 |
|---|---|
| `native/nr/vodka_nr.h` | C ABI，两边唯一的约定 |
| `native/nr/vodka_nr.cpp` | ABI 实现：填 `D3d12BackendFrame`，调 `evaluate_backend` |
| `native/nr/direct_state.cpp` | 替换 Mochi 的 `nr_d3d12_direct_state.cpp`，无钩子 |
| `native/nr/stubs.cpp` | 菜单、插件入口等未链接部分的空实现 |
| `native/nr/bench.cpp` | `nr_bench.exe`，脱离游戏测速 |
| `native/nr/build.sh` | 取固定提交、编译、组装 `nr/` 目录 |
| `.github/workflows/nr.yml` | 在 ubuntu-24.04 上跑 `build.sh` 并上传产物 |
| `crates/larp-gpu/src/nr.rs` | 加载 DLL、开关、每帧调用、状态行 |

---

### Task 1: `vodka_nr.dll` 与 `nr_bench.exe`

**Files:**
- Create: `native/nr/vodka_nr.h`、`vodka_nr.cpp`、`direct_state.cpp`、`stubs.cpp`、`bench.cpp`、`build.sh`
- Create: `.github/workflows/nr.yml`

**Interfaces:**
- Consumes: Mochi 的 `evaluate_backend`、`set_net_planner`、`plan_d3d12_network`、`d3d12_passthrough::start`、`backend_net_status`、`release_renodx_feature`、`abandon_at_exit`
- Produces: 下面的 ABI，Task 2 到 6 都依赖它

```c
#define VNR_ABI 1u
enum { VNR_RAN = 0, VNR_WAITING = 1, VNR_FAILED = 2 };

typedef struct VnrFrame {
    uint32_t size;                 /* sizeof(VnrFrame) */
    uint32_t flags;                /* 1 HDR, 2 深度反转, 4 重置历史, 8 自动曝光 */
    ID3D12GraphicsCommandList* list;
    ID3D12Resource* output;        /* 原地处理，进出都是 UNORDERED_ACCESS */
    ID3D12Resource* depth;         /* NON_PIXEL_SHADER_RESOURCE */
    ID3D12Resource* motion;        /* NON_PIXEL_SHADER_RESOURCE */
    ID3D12Resource* exposure;      /* 可空，NON_PIXEL_SHADER_RESOURCE */
    uint32_t width, height;        /* 输出尺寸 */
    uint32_t motion_w, motion_h;   /* 运动矢量有效区域 */
    uint32_t depth_w, depth_h;
    float motion_scale_x, motion_scale_y;  /* 已按有效区域归一化 */
    float pre_exposure;
    uint32_t reuse_frames;         /* 0 不复用，1 到 3 */
} VnrFrame;

typedef struct VnrStatus {
    uint32_t size;
    uint32_t building;
    float gpu_ms;                  /* 网络的 GPU 时间 */
    uint64_t vram_bytes;           /* NR 持有的默认堆资源 */
    char network[64];
    char why[256];                 /* 没有运行的原因，空串表示正常 */
} VnrStatus;

uint32_t vnr_abi(void);
uint32_t vnr_create(ID3D12Device* device);                 /* 0 成功 */
uint32_t vnr_record(const VnrFrame* frame, uint64_t* token);
void     vnr_frame_done(uint64_t token);                   /* 该列表的 GPU 工作已结束 */
void     vnr_status(VnrStatus* out);
void     vnr_abandon(void);                                /* 进程退出时，不析构 */
```

- [ ] **Step 1: 写 `vodka_nr.h`**，内容为上面的 ABI，外加 `extern "C"` 和导出宏。

- [ ] **Step 2: 写 `direct_state.cpp`**，实现 `nr_d3d12_direct_state.hpp` 声明的全部函数，行为固定为：
  - `install_hooks`、`ready` 返回 `true`；`hooks_installed`、`in_record` 返回 `false`
  - `Scope` 什么都不做，命令列表状态由 vodka 的 `after_foreign` 恢复
  - `book(list)` 返回当前 `vnr_record` 建立的 `nr::gpu::Ticket`，同一次调用内始终是同一个
  - `completed(t)` 返回 `t->strict_ready()`
  - `last_direct_queue` 返回 `nullptr`，这样自检会在自建队列上跑
  - 其余通知类函数为空，计数类函数返回 0

- [ ] **Step 3: 写 `vodka_nr.cpp`**
  - 全部导出函数共用一把 `std::recursive_mutex`，因为 vodka 会从多个线程调用
  - `vnr_create` 只做 `InitializeASI` 里与直通后端有关的部分：`set_module`（指向 DLL 所在目录）、`configure_network`、`d3d12_passthrough::start`、`set_net_planner`
  - `vnr_record` 走 RenoDX 阶段，由它负责 HDR 编解码：`renodx_route = 1`、`renodx_present = 0`、`renodx_after_upscale = 1`、`renodx_hdr_flag` 取自 flags、`color == output`、两者状态都是 `UNORDERED_ACCESS`、`feature = 1`、`history_strength = -1`、`history_f16 = 1`、`create_flags_known = 1`
  - `nr::renodx::Settings` 用默认值，只改：`hook_point = 0`、`frame_reuse = reuse_frames > 0`、`frame_reuse_mode = 2`、`frame_reuse_frames = max(1, reuse_frames)`
  - 返回值：后端返回 `true` 为 `VNR_RAN`；`*waiting == 1` 为 `VNR_WAITING`；其余为 `VNR_FAILED`
  - 只要可能录制过命令就必须给出非零 `token`，包括失败的情况
  - `vnr_frame_done` 对该 ticket 先 `submitted([]{ return true; })` 再 `seal()`

- [ ] **Step 4: 写 `stubs.cpp`**，只补链接器报缺的符号，来源限于 `nr_asi_main.cpp`、`nr_asi_hudcap.cpp`、`nr_pe_menu.cpp`、`nr_pe_control.cpp`、`nr_d3d12_passthrough_panel.cpp`。**超过 30 个就停下来报告**，说明后端与插件耦合过深，要改为直接使用 `make_aco_network()` 并重新评审本方案。

- [ ] **Step 5: 写 `bench.cpp`**，用法 `nr_bench.exe <宽> <高> <帧数> <复用帧数>`
  - 建 D3D12 设备、DIRECT 队列，以及 `R16G16B16A16_FLOAT` 输出、`R16G16_FLOAT` 运动矢量、`R32_FLOAT` 深度
  - 每帧重新填入固定的测试图案再调 `vnr_record`，前后各打一个时间戳
  - 前 120 个 `VNR_RAN` 帧不计入
  - 成功时打印一行 JSON：`{"gpu":"…","network":"…","w":…,"h":…,"reuse":…,"median_ms":…,"p99_ms":…,"mean_ms":…,"vram_mb":…,"changed":true}`
  - `changed` 表示输出与输入不同，为 `false` 时退出码 3；60 秒内没有任何一帧 `VNR_RAN` 时打印 `why`，退出码 2

- [ ] **Step 6: 写 `build.sh`**
  - 克隆 DLSSNR-AMD 并检出 `9419050`，跑 `fetch_deps.sh --windows` 和 `windows/build/build_package.sh`
  - 用 `build_asi.sh` 同样的编译选项编译本目录，链接其 `.o`，去掉 Step 4 列出的五个单元和 `d3d12_direct_state.o`
  - 输出目录 `out/nr/`：`vodka_nr.dll`、`nr_bench.exe`、`dlssnr_extract_model.exe`、`dlssnr-amd/`、`licenses/`
  - 最后检查：`out/nr` 内若有 `CC_*.bin` 或 `nvngx*`，以非零码退出

- [ ] **Step 7: 写 `nr.yml`**，触发条件为 `push` 且 `paths: [native/nr/**, .github/workflows/nr.yml]`，另加 `workflow_dispatch`。只用 `workflow_dispatch` 不行，它要求文件已在默认分支上。`runs-on: ubuntu-24.04`，`permissions: contents: read`，产物名 `vodka-nr`，保留 7 天。

- [ ] **Step 8: 提交，征得同意后推送分支并等待 CI**

```bash
git add native/nr .github/workflows/nr.yml
git commit -m "Add vodka_nr: a C ABI over DLSSNR-AMD's D3D12 backend, with a bench"
```

Expected: 工作流通过，产物 `vodka-nr` 内有 `vodka_nr.dll` 和 `nr_bench.exe`，没有模型文件。

---

### Task 2: 7900 XTX 测速，决定是否继续

**Files:**
- Create: `native/nr/BENCH.md`

**Interfaces:**
- Consumes: Task 1 的 `nr_bench.exe`
- Produces: 去留结论，以及 1080p 的 `median_ms`（下称 `c`）

**需要用户提供：** 自己的 `nvngx_dlssnr.dll`，版本 310.9.16 或 310.8.0。

- [ ] **Step 1: 提取模型**

Run: `.\nr\dlssnr_extract_model.exe <用户的 nvngx_dlssnr.dll> .\nr\dlssnr-amd`
Expected: 310.9.16 会打印 `255 entries, 108.6 MiB` 和 `599 entries, 140.9 MiB`。

- [ ] **Step 2: 关闭游戏和其他占用 GPU 的程序，下列五组依次跑，每组三遍，不要并行**

```powershell
.\nr\nr_bench.exe 1920 1080 1200 0
.\nr\nr_bench.exe 1920 1080 1200 1
.\nr\nr_bench.exe 1920 1080 1200 3
.\nr\nr_bench.exe 2560 1440 1200 0
.\nr\nr_bench.exe 3840 2160 1200 0
```

Expected: 每组退出码 0，`changed` 为 `true`。

- [ ] **Step 3: 把驱动版本和全部 15 行 JSON 记入 `BENCH.md`，按 1080p、不复用的 `c` 判定**

| `c` | 结论 |
|---|---|
| 不超过 6 ms | 继续 Task 3 |
| 6 到 10 ms | 继续，但 Task 5 中复用默认值改为 `1` |
| 超过 10 ms，或自检失败 | **停止**，向用户报告数据，不做集成 |

这两个门槛是本方案定的：6 ms 会把 24 ms 的帧拉到约 33 fps，10 ms 则到约 29 fps。用户可以改。

- [ ] **Step 4: 提交，并把结论告诉用户，得到确认再继续**

```bash
git add native/nr/BENCH.md
git commit -m "Record vodka_nr bench results on the RX 7900 XTX"
```

---

### Task 3: Rust 侧加载与状态

**Files:**
- Create: `crates/larp-gpu/src/nr.rs`
- Modify: `crates/larp-gpu/src/lib.rs`（`pub mod xess;` 旁加 `pub mod nr;`）
- Modify: `crates/larp-hle/src/lib.rs`（`pub use larp_gpu::fsr;` 旁加 `pub use larp_gpu::nr;`）
- Modify: `apps/larp/src/run.rs`（`dlss()` 里三个超分 `prepare` 的循环之后）
- Test: `crates/larp-gpu/src/nr.rs` 内的 `mod tests`

**Interfaces:**
- Consumes: Task 1 的 ABI
- Produces:
  - `pub fn prepare() -> Result<String, String>`
  - `pub fn ask(on: bool)`、`pub fn ask_reuse(frames: u32)`（截断到 0..=3）
  - `pub(crate) fn on() -> bool`（已请求且 DLL 就绪）
  - `pub fn status() -> String`
  - `#[repr(C)] struct Frame`，与 `VnrFrame` 逐字段一致

- [ ] **Step 1: 写失败的测试**

```rust
#[test]
fn the_frame_matches_the_c_layout() {
    assert_eq!(std::mem::size_of::<Frame>(), 88);
    assert_eq!(std::mem::offset_of!(Frame, list), 8);
    assert_eq!(std::mem::offset_of!(Frame, width), 48);
    assert_eq!(std::mem::offset_of!(Frame, reuse_frames), 84);
}

#[test]
fn a_folder_without_a_model_says_which_file_is_missing() {
    let dir = std::env::temp_dir().join(format!("vodka-nr-{}", std::process::id()));
    std::fs::create_dir_all(dir.join("dlssnr-amd")).unwrap();
    let why = check_folder(&dir).unwrap_err();
    assert!(why.contains("vodka_nr.dll"), "{why}");
    std::fs::write(dir.join("vodka_nr.dll"), b"").unwrap();
    let why = check_folder(&dir).unwrap_err();
    assert!(why.contains("CC_SMALL_FP8.bin"), "{why}");
}

#[test]
fn reuse_is_clamped() {
    ask_reuse(9);
    assert_eq!(reuse(), 3);
    ask_reuse(0);
    assert_eq!(reuse(), 0);
}

#[test]
fn rdna2_and_other_vendors_are_refused() {
    assert!(supported(0x1002, 0x744C), "RX 7900 XTX");
    assert!(!supported(0x1002, 0x73BF), "RX 6900 XT");
    assert!(!supported(0x10DE, 0x2684), "RTX 4090");
}
```

- [ ] **Step 2: 确认测试失败**

Run: `cargo test -p larp-gpu nr::`
Expected: 编译失败，`nr` 中的项未定义。

- [ ] **Step 3: 实现 `nr.rs`**
  - `fn check_folder(dir: &Path) -> Result<(), String>`：先查 `vodka_nr.dll`，再查 `dlssnr-amd/CC_SMALL_FP8.bin`；后者缺失但有 `CC_SILVER_AARDWOLD.bin` 也算通过
  - `fn supported(vendor: u32, device: u32) -> bool`：厂商为 `0x1002`，且不被 `crates/larp-shader/src/emit/mod.rs` 的 `rdna2_device` 认作 RDNA 2。更老或未知的 AMD 卡由 `vnr_create` 和后端自检拒绝
  - `prepare` 读 `LARP_NR_PATH`，按 `ffx::prepare` 的写法用 `LoadLibraryExW` 加载，并要求 `vnr_abi() == 1`
  - 只有 `LARP_NR_PATH` 已设置且用户请求过 NR 才加载；首次在菜单里打开时也走 `prepare`
  - `status` 的文字：未请求为空串；缺文件写原因；构建中写 `building the network`；运行中写 `{network}, {gpu_ms:.1} ms, {vram} MB`
  - 进程退出时调 `vnr_abandon`，不调 `FreeLibrary`

- [ ] **Step 4: 在 `run.rs` 加一段**，打印 `nr             {line}` 或 `nr             not there: {why}`。失败不影响 `ready`。

- [ ] **Step 5: 确认通过**

Run: `cargo test -p larp-gpu nr::`，再跑 `cargo clippy --workspace --all-targets --locked -- -D clippy::correctness -A clippy::not_unsafe_ptr_arg_deref`
Expected: 4 个测试通过，clippy 无错误。

- [ ] **Step 6: 提交**

```bash
git add crates/larp-gpu/src/nr.rs crates/larp-gpu/src/lib.rs crates/larp-hle/src/lib.rs apps/larp/src/run.rs
git commit -m "Load vodka_nr when neural rendering is asked for"
```

---

### Task 4: 接到 FSR 之后

**Files:**
- Modify: `crates/larp-gpu/src/nr.rs`
- Modify: `crates/larp-gpu/src/fsr.rs`（`dispatch`）
- Test: `crates/larp-gpu/src/nr.rs` 内的 `mod tests`

**Interfaces:**
- Consumes: Task 3 的 `on()`、`Frame`
- Produces:

```rust
pub(crate) struct Inputs<'a> {
    pub output: &'a ID3D12Resource,
    pub depth: &'a ID3D12Resource,
    pub vectors: &'a ID3D12Resource,
    pub exposure: Option<&'a ID3D12Resource>,
    pub render: [u32; 2],
    pub upscale: [u32; 2],
    pub vectors_scale: [f32; 2],
    pub pre_exposure: f32,
    pub reset: bool,
    pub hdr: bool,
    pub auto_exposure: bool,
    pub depth_inverted: bool,
    pub vectors_at_output: bool,
}
pub(crate) fn record(list: &HostList, inputs: &Inputs<'_>);
/// `resume`: NR did not run on the frame before, so its history is stale.
fn frame_of(list: *mut c_void, inputs: &Inputs<'_>, resume: bool) -> Frame;
/// Whether the next frame must restart the history after this result.
fn resumes_after(result: u32) -> bool;
```

- [ ] **Step 1: 写失败的测试。** `frame_of` 只读取指针值，测试可用 `ManuallyDrop` 包住的假 COM 指针构造 `Inputs`，由辅助函数 `inputs()` 提供：渲染 1280×720、输出 1920×1080、矢量缩放 `[1280.0, 720.0]`，其余标志为假。

```rust
#[test]
fn vectors_are_normalised_over_their_own_extent() {
    let mut i = inputs();
    let f = frame_of(std::ptr::null_mut(), &i, false);
    assert_eq!((f.motion_w, f.motion_h), (1280, 720));
    assert_eq!((f.motion_scale_x, f.motion_scale_y), (1.0, 1.0));
    i.vectors_at_output = true;
    i.vectors_scale = [1920.0, 1080.0];
    let f = frame_of(std::ptr::null_mut(), &i, false);
    assert_eq!((f.motion_w, f.motion_h), (1920, 1080));
    assert_eq!((f.motion_scale_x, f.motion_scale_y), (1.0, 1.0));
}

#[test]
fn history_restarts_on_a_reset_and_after_a_gap() {
    let mut i = inputs();
    assert_eq!(frame_of(std::ptr::null_mut(), &i, false).flags & RESET, 0);
    assert_ne!(frame_of(std::ptr::null_mut(), &i, true).flags & RESET, 0);
    i.reset = true;
    assert_ne!(frame_of(std::ptr::null_mut(), &i, false).flags & RESET, 0);
}

#[test]
fn a_bad_pre_exposure_becomes_one() {
    let mut i = inputs();
    for bad in [0.0, -1.0, f32::NAN, f32::INFINITY] {
        i.pre_exposure = bad;
        assert_eq!(frame_of(std::ptr::null_mut(), &i, false).pre_exposure, 1.0);
    }
}

#[test]
fn only_a_frame_that_ran_keeps_the_history() {
    assert!(!resumes_after(RAN) && resumes_after(WAITING) && resumes_after(FAILED));
}
```

- [ ] **Step 2: 确认测试失败**

Run: `cargo test -p larp-gpu nr::`
Expected: 编译失败，`frame_of` 未定义。

- [ ] **Step 3: 实现 `record`**
  - `on()` 为假时直接返回，并记下"下次要重置历史"
  - 调用前标记 `crate::cardzones::own(list, "layer: neural rendering")`
  - 用 `list.keep` 持有四个资源；`token` 非零时用 `list.hold(Box::new(Done(token)))`，`Done` 的 `Drop` 调 `vnr_frame_done`
  - `FAILED` 时用 `warn!` 记一次 `why`，画面保持 FSR 输出；`WAITING` 不记警告
  - 连续 300 帧 `FAILED` 后本次运行停用，由 `status` 说明

  已知取舍：`Done` 分不清列表是跑完还是被丢弃，两种情况都按跑完处理。有帧被丢弃时，历史可能错一帧。

- [ ] **Step 4: 修改 `fsr::dispatch`**
  - 在 `(api.dispatch)` 返回 `ffx::OK` 之后、恢复 `moved` 各资源状态的循环**之前**调用 `crate::nr::record`。此时输入是可读状态，输出是 UAV，正好符合 ABI
  - 资源取自 `host[6]`、`host[1]`、`host[2]`、`host[3]`，`hdr` 为 `ctx_flags & 1`，`auto_exposure` 为 `ctx_flags & (1 << 5)`
  - `state.after_foreign(list)` 仍在其后，无需再加

- [ ] **Step 5: 确认通过**

Run: `cargo test -p larp-gpu`
Expected: 全部通过，包括原有测试。

- [ ] **Step 6: 提交**

```bash
git add crates/larp-gpu/src/nr.rs crates/larp-gpu/src/fsr.rs
git commit -m "Run neural rendering on FSR's output"
```

实机检查需要 Task 5 的设置项，放在 Task 5 Step 7。

---

### Task 5: 设置项、启动器与实机检查

**Files:**
- Modify: `crates/larp-game/src/settings.rs`（`Target` 枚举、`layer_default`、层自有选项的匹配、`SETTINGS`）
- Modify: `crates/larp-hle/src/settings.rs`（解析、应用、`ours_status`、读取与 `put` 的匹配）
- Modify: `launcher/src/controls.ts`、`launcher/src/main.ts`、`launcher/src/locales/zh-CN.ts`
- Modify: `launcher/src-tauri/src/process.rs`、`launcher/src-tauri/src/config.rs`（与 `LARP_FSR_PATH` 并列处）
- Modify: `scripts/play.ps1`

**Interfaces:**
- Consumes: `larp_gpu::nr::{ask, ask_reuse, status}`
- Produces: `Target::NeuralRendering`、`Target::NeuralReuse`

| key | 选项 | 默认 | 环境变量 | 生效 |
|---|---|---|---|---|
| `neural_rendering` | `off`、`on` | `off` | `LARP_NEURAL_RENDERING` | `When::Now` |
| `neural_reuse` | `off`、`1`、`2`、`3` | `off`（Task 2 判定为中档时为 `1`） | `LARP_NEURAL_REUSE` | `When::Now` |

- [ ] **Step 1: 在 `larp-game` 的测试模块写失败的测试**

```rust
#[test]
fn neural_rendering_is_off_unless_asked_for() {
    assert_eq!(Target::NeuralRendering.layer_default(), Some("off"));
    for key in ["neural_rendering", "neural_reuse"] {
        assert!(SETTINGS.iter().any(|s| s.key == key), "{key}");
    }
}
```

- [ ] **Step 2: 确认失败**

Run: `cargo test -p larp-game neural_rendering`
Expected: 编译失败，没有 `NeuralRendering`。

- [ ] **Step 3: 加两个设置项**，照 `Target::Sharpener` 出现的每一处补齐匹配分支。说明文字：
  - `neural_rendering`: `"Runs the DLSS 5 neural rendering network on FSR's output. RX 7000 and RX 9000 cards. Needs a model made from your own nvngx_dlssnr.dll."`
  - `neural_reuse`: `"Frames rebuilt after each one the network runs on. Uses more card memory and gives more frames per second; fast motion looks worse and frame times are less even."`

- [ ] **Step 4: 启动器**：两个键加入画面页，超分不是 FSR 时置灰并提示 `Only when Upscaler is set to FSR.`，补中文翻译。`LARP_NR_PATH` 指向发布目录下的 `nr`，该目录存在时才设置；`play.ps1` 同样处理，并加入 `$names` 以便运行后还原。

- [ ] **Step 5: 确认通过**

Run: `cargo test -p larp-game -p larp-hle`，以及 `launcher/src-tauri` 下的 `cargo test`
Expected: 全部通过。

- [ ] **Step 6: 提交**

```bash
git add crates/larp-game crates/larp-hle launcher scripts/play.ps1
git commit -m "Add the neural rendering and frame reuse settings"
```

- [ ] **Step 7: 实机检查**（由用户运行，或征得同意后运行；超分选 FSR，打开 NR）
  - 刚进入世界时画面正常，网络建好后 NR 生效，状态行显示毫秒数
  - 读档后没有上一场景的残影
  - 快速转视角没有明显拖影；如有，先查矢量缩放
  - 游戏中反复开关 NR、切换复用帧数，不崩溃
  - 日志里没有设备移除

---

### Task 6: 验证"显存换帧数"

**Files:**
- Modify: `native/nr/BENCH.md`
- Modify: `crates/larp-gpu/src/cardmem.rs`（`upscaler_on`）
- Test: `crates/larp-gpu/src/cardmem.rs` 内的 `mod tests`

**Interfaces:**
- Consumes: `crate::nr::on()`、`neural_reuse`
- Produces: 实测的帧数与显存对照表，供 README 使用

- [ ] **Step 1: 让显存预算知道 NR。** 把 `upscaler_on` 的判断拆成 `fn takes_room(rr: bool, generated: u32, nr: bool) -> bool` 并加测试：

```rust
#[test]
fn neural_rendering_takes_room_as_frame_generation_does() {
    assert!(takes_room(false, 0, true));
    assert!(!takes_room(false, 0, false));
}
```

Run: `cargo test -p larp-gpu cardmem`
Expected: 先失败，实现后通过。

- [ ] **Step 2: 实机测量。** 条件与 README 现有基准一致：1080p、Series X、光追开、帧生成关、开场场景、预热 30 秒后测 120 秒。为了看出差别，帧率上限设为 120。用 `LARP_FRAMETIMES` 记录，每组三遍，依次进行，测量时不运行其他程序。

| 组 | 超分 | NR | 复用 |
|---|---|---|---|
| A | FSR native | 关 | 不适用 |
| B | FSR native | 开 | off |
| C | FSR native | 开 | 1 |
| D | FSR native | 开 | 3 |
| E | FSR quality | 关 | 不适用 |
| F | FSR quality | 开 | off |
| G | FSR quality | 开 | 1 |

每组记录平均 fps、1% low、0.1% low、最长帧、NR 状态行的毫秒数和显存。另跑一遍 B 组并设 `LARP_CARD_TIMES`，取 `layer: neural rendering` 的时间。该遍不计入帧数，因为打点会影响性能。

- [ ] **Step 3: 判定复用是否值得**
  - C 比 B 平均 fps 高不到 5%，或 1% low 更低：默认保持 `off`，并在 README 写明
  - 否则保留该选项，默认值按 Task 2 的结论

- [ ] **Step 4: 提交**

```bash
git add native/nr/BENCH.md crates/larp-gpu/src/cardmem.rs
git commit -m "Count neural rendering's card memory, and measure frame reuse"
```

---

### Task 7: 打包与文档

**Files:**
- Modify: `scripts/build-release.ps1`
- Modify: `README.md`、`README.zh-CN.md`、`CHANGELOG.md`

**Interfaces:**
- Consumes: CI 产物 `vodka-nr`、Task 6 的数据
- Produces: 带 `nr/` 目录的发布包

- [ ] **Step 1: `build-release.ps1` 增加可选参数 `-NrDir`**，把该目录复制为发布包内的 `nr/`。检查放在脚本最前面、编译之前：目录内有 `CC_*.bin` 或 `nvngx*` 就 `throw`。

- [ ] **Step 2: 验证这道检查**

在临时目录放一个空的 `CC_SMALL_FP8.bin`，以 `-NrDir` 指向它运行脚本。
Expected: 脚本在编译之前就报错退出，没有生成压缩包。

- [ ] **Step 3: 更新两份 README**：支持的显卡、模型提取命令、两个设置项、Task 6 的数据表、已知问题，并致谢 DLSSNR-AMD（mochizuki0323）、DLSSNR-RDNA3（mauri870）、TheAutomatic 和 RenoDX。写明是实验性功能。

- [ ] **Step 4: 提交**

```bash
git add scripts/build-release.ps1 README.md README.zh-CN.md CHANGELOG.md
git commit -m "Ship vodka_nr without a model, and document it"
```

发布、推送标签和镜像发布都要另行征得用户同意。

## 风险

| 风险 | 影响 | 应对 |
|---|---|---|
| RDNA3 太慢 | 功能没有意义 | Task 2 先测，超过 10 ms 就停 |
| 后端与 Mochi 插件耦合过深，链接不上 | Task 1 工期变长 | 空实现超过 30 个即停，改用 `make_aco_network()` |
| 无钩子的列表跟踪判断失误，过早释放资源 | 设备移除 | 释放只依赖 `hold` 的 `Drop`；实机检查日志 |
| 复用帧一重一轻，D3D12 下没有帧节奏控制 | 平均帧数升高但观感变差 | Task 6 以 1% low 判定 |
| AMD 驱动更新后拒绝预编译机器码 | NR 失效 | 自检失败时保持 FSR 输出并说明原因 |
