# OPPO A32 (PDVM00) Linux Kernel — 4.19.152-perf+

> DroidSpaces 支持 + 原厂 vendor 模块 ABI 兼容。**普通用户看前半部分**；完整的技术细节在后半部分。

**GitHub 仓库：** <https://github.com/pingkernel/oppo-a32-droidspaces-kernel> · **当前发布：** [v1.0.0](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/releases/tag/v1.0.0) · **已验证环境：** PDVM00 + LineageOS 18.1 + C29 vendor + Magisk 30.6（**只有这一种**）· **本仓库不发 boot.img**

给 OPPO A32 / PDVM00 做一个能跑 **DroidSpaces** 的 Linux 4.19 内核，同时保持原厂 vendor 模块（Wi‑Fi、音频等）继续通过 kABI/CRC/vermagic 校验。这里既有可以用的产物，也记录“改内核但不弄坏 vendor 模块”的方法和失败教训。

> **版本与文档：** 文档以本页（`main` 分支）为准；[v1.0.0 Release](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/releases/tag/v1.0.0) 的 ZIP 是发布时快照（45 个文件），此后 `main` 上只有文档与验证记录更新，内核、补丁、配置、脚本和 `Image.gz` 未变。下一次实质性发布时会统一源码、文档、ZIP 和校验和。
>
> **项目原则：** 不保证所有 OPPO A32 都能使用；只声称已验证的环境，并为每一个声称支持的环境附上证据。

## 30 秒看懂

- **DroidSpaces 是什么？** 一个在已 root 的 Android 手机上运行 Linux 容器（Alpine、Debian 等）的运行环境，项目在 <https://github.com/ravindu644/Droidspaces-OSS>。它需要内核支持 PID/IPC/user namespace 等能力。
- **为什么需要这个内核？** OPPO A32 的原厂内核没有开这些能力（见 `configs/stock-phone.config`）。本仓库的补丁和配置打开了它们，并用 kABI 补丁避免改动原厂 vendor 模块看到的符号 CRC。
- **你能得到什么？** [v1.0.0 Release](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/releases/tag/v1.0.0) 提供补丁/配置/脚本、预编译 `Image.gz` 和 SHA256；下面有真机实测记录。
- **怎么用？** 不是一键刷机包：**没有 boot.img**，需要会 fastboot 和命令行。最短步骤见[怎么用（最短路径）](#怎么用最短路径)。
- **有风险吗？** 有。刷机可能变砖或丢数据。**刷之前必须备份 boot**，先用 `fastboot boot` 临时验证，确认 Wi‑Fi、Magisk、DroidSpaces 正常后再考虑永久刷入；不会命令行就别自己刷。

## 兼容性（先看这里）

**我的手机能用吗？先看第一行。** 只有第一行是实测过的环境；其余是边界说明，不是兼容承诺。

| 环境 | 状态 | 说明 |
|---|---|---|
| PDVM00 + LineageOS 18.1（Android 11）+ ColorOS 11.1 **C29** vendor + Magisk 30.6 | ✅ **已验证** | fastboot 临时验证 + 永久刷入并重启复验；下面的实测记录都来自该环境 |
| PDVM00 + ColorOS 11.1 原生系统 | ❓ 未验证 | 内核与 vendor 相同，但没有实测记录 |
| PDVM00 + 其他 vendor 版本（非 C29） | ❓ 未验证 | 模块 vermagic/CRC 可能不同；先跑 `check-vendor-crc.py` |
| PDVM00 + 其他 Android 11 ROM | ❓ 未验证 | 非 GKI，依赖 C29 vendor；换 ROM 需重新验证 |
| PDVM00 + Android 12+ ROM | ❌ 不建议 | 本方案基于 4.19 + C29 vendor，未做任何验证 |
| 其他 OPPO 机型 / 其他 SoC | ❌ 不要使用 | boot 镜像与 dtb 机型专属，补丁/配置也不可直接套用 |
| Magisk 版本 ≠ 30.6 | ❓ 未验证 | 内核不依赖 Magisk 版本；请用你自己的 Magisk boot 备份打包 |

先自查：

```bash
adb shell getprop ro.build.display.id      # 期望 PDVM00_11_C.29（PDVM00 + C29）
adb shell getprop ro.build.version.release # 期望 11
adb shell getprop ro.lineage.display.version # 期望 18.1-...
adb shell uname -r                          # 期望 4.19.152-perf+
```

（LineageOS 18.1 的 `ro.product.model` 可能显示 `Bengal for arm64`，不要用它判断具体机型；看 `ro.build.display.id`。）


## 实测结果

下面记录来自本仓库测试用机（PDVM00 / LineageOS 18.1 / C29 / Magisk 30.6）。完整日志在 `verification/`，细节见 [VERIFICATION.md](VERIFICATION.md)。

| 检查项 | 结果 | 证据 |
|---|---|---|
| Vendor 模块 ABI | **30** 个 `.ko`、1865 个导入符号，CRC **0 不匹配** | [crc-check.txt](verification/crc-check.txt) |
| 模块加载 | **29 / 30** 出现在 `/proc/modules`；唯一未加载的是 `wsa881x_analog`（vendor init 生效的加载列表不含它，见下） | [modules-loaded.txt](verification/modules-loaded.txt) · [modules-load-config.txt](verification/modules-load-config.txt) |
| Magisk root | ✅ `uid=0(root) ... u:r:magisk:s0` | [permanent-flash.txt](verification/permanent-flash.txt) |
| Wi‑Fi | ✅ `wlan0` UP 并获得 IPv4 | [wifi.txt](verification/wifi.txt) |
| 显示 | ✅ 720×1600@60（`dsi_display_set_mode`） | [permanent-flash.txt](verification/permanent-flash.txt) |
| 触摸 | ✅ 触摸驱动加载并完成固件更新（`touchpanel: fw update finished`） | [permanent-flash.txt](verification/permanent-flash.txt) |
| DroidSpaces 检查 | ✅ **所有 MUST HAVE 通过**；RECOMMENDED 缺 2 项、OPTIONAL 缺 2 项 | [droidspaces-check.txt](verification/droidspaces-check.txt) |
| Alpine 容器 | ✅ Alpine 3.25.1，独立 PID/IPC 等 namespace，ping 网关 0% 丢包 | [container-test.txt](verification/container-test.txt) |
| 启动稳定性 | ✅ 0 Oops / panic / Internal error；2 条非致命 warning | [warnings.txt](verification/warnings.txt) |
| 永久刷入 | ✅ 17:54 刷入，17:56 重启复验，boot 分区 = `de3c1d1485…` | [permanent-flash.txt](verification/permanent-flash.txt) |

**为什么是 29/30？** 30 个原厂 `.ko` 全部做了 CRC 校验；系统实际加载 29 个。唯一没加载的是 `wsa881x_analog`：这台机器的 vendor init 生效的 `modprobe -a` 列表里没有它——`/vendor/etc/init/hw/init.target.rc` 中包含它的旧命令被注释掉了，生效命令用的是 `audio_aw87xxx` + `audio_sia81xx`（28 个音频模块 + `wlan` = 29）。这是 vendor 配置决定的，不是本内核的兼容性问题；Wi‑Fi 和音频实测正常。证据见 `verification/modules-load-config.txt`。

### 截图

| 设备信息：内核 / ROM / C29 | DroidSpaces App | Alpine 容器终端 |
|---|---|---|
| <img src="verification/android-version-kernel.png" width="220" alt="Android 版本页面：Android 11、LineageOS 18.1、内核 4.19.152-perf+、版本号 PDVM00_11_C.29"> | <img src="verification/droidspaces-app-home.png" width="220" alt="DroidSpaces App 主页：1 个容器运行中"> | <img src="verification/droidspaces-app-container.png" width="220" alt="DroidSpaces 容器终端：root@alpine-test"> |

- 设备信息截图显示 Android 11、LineageOS 18.1-20220715-UNOFFICIAL-arm64_bvS、内核 `4.19.152-perf+ #1 Thu Dec 31 13:49:39 CST 2026`、版本号 `PDVM00_11_C.29`。
- Wi‑Fi 只保留脱敏的 `ip addr` 日志（[wifi.txt](verification/wifi.txt)），避免截图带出 SSID 等信息。


## 怎么用（最短路径）

> 需要电脑、`adb`/`fastboot` 和命令行。**不要跳过备份。** 完整命令见[打包 boot 镜像](#打包-boot-镜像)和[测试与永久刷入](#测试与永久刷入)。

1. **备份 boot（必须）**：

   ```bash
   adb exec-out su -c 'dd if=/dev/block/bootdevice/by-name/boot 2>/dev/null' > boot-backup.img
   ls -l boot-backup.img    # 应为 100663296 字节（96 MiB）
   ```

   大小必须是 **100663296 字节**。如果多出几十字节，是 `dd` 的统计信息混进了输出：用 `truncate -s 100663296 boot-backup.img` 截断，然后记下 `sha256sum boot-backup.img` 的哈希。
2. 从 [v1.0.0 Release](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/releases/tag/v1.0.0) 下载 `Image.gz-droidspaces-v5`（或按[构建](#构建)自己编）。
3. 按[打包 boot 镜像](#打包-boot-镜像)把内核打到你的 `boot-backup.img` 上，生成测试镜像 `boot-ds-test.img`（带 `oops=panic`，出错 5 秒后自动重启，更适合第一次试）。
4. 临时启动（不写 boot 分区）：

   ```bash
   adb reboot bootloader
   fastboot boot boot-ds-test.img
   ```

5. 手机进系统后检查：

   ```bash
   adb shell su -c '/data/local/Droidspaces/bin/droidspaces check'
   ```

   应看到 `[✓] All required features found!`。再检查 Wi‑Fi、Magisk、显示/触摸，并启动一个容器试试。
6. 都正常后，才按[测试与永久刷入](#测试与永久刷入)决定是否 `fastboot flash boot`。**不确定就不要永久刷。**

## 刷坏了怎么恢复

- **还能进 fastboot：** 刷回第 1 步的备份：

  ```bash
  fastboot flash boot boot-backup.img
  ```

  重启即回到原厂内核。**数据分区不会被这个操作改动。**
- **进不了系统但能进 fastboot：** 同上，刷回备份。如果 fastboot 也进不去，可试 TWRP、EDL/9008 工具，或强制重启（本机是电源 + 音量上 + 音量下，具体按键因机器而异）。
- **没有备份怎么办：** 风险很高；建议找同型号同版本的完整 boot 备份，或找售后/维修点。**不要在没有 boot 备份的情况下永久刷入。**
- 本仓库不提供 boot.img，也不会自动刷机。

## 术语小抄

| 名词 | 一句话解释 |
|---|---|
| vendor 模块 | `/vendor/lib/modules/*.ko`，Wi‑Fi、音频等硬件的内核驱动 |
| vermagic | 模块里记录的“期望内核版本”，不匹配就加载失败 |
| CRC / kABI | 内核导出符号的校验和；改内核导致 CRC 变了，原厂模块就装不上 |
| namespace | 容器隔离所需的内核能力（PID/IPC/UTS 等） |
| `fastboot boot` | 临时启动一个镜像，不写分区；重启回原样 |
| `fastboot flash boot` | 永久写入 boot 分区；刷错要用备份刷回 |

## 谁会用得上这个仓库

这是一套面向 **SM4250 (bengal) 非 GKI 4.19 内核**的可复现改造方案：给 OPPO A32 加上 DroidSpaces 需要的 namespace/IPC 能力，同时让原厂 vendor 模块继续通过 kABI/CRC/vermagic 校验并加载。

- 给 **OPPO A32 玩家**：已硬件验证的补丁、配置、构建/打包脚本和预编译 `Image.gz`；
- 给 **Android 内核开发者**：一个“改内核但不破坏 vendor 模块”的完整案例——CRC、genksyms、vermagic、`MODULE_SIG_FORCE` 的踩坑过程，包含失败的源码树及其原因；
- 给 **Linux 容器玩家**：在 Android 11 手机上跑 Alpine 的实测证据与步骤；
- **不是**一键刷机包：不提供 boot.img，不自动刷机，需要自备原厂 boot 备份与构建环境。


---

# 技术部分（面向内核开发者和研究者）

下面是完整的实现和验证细节：补丁、CRC/vermagic、配置、构建、打包和失败记录。普通用户如果只想刷，看到这里就够了。

## 实测状态（细节）

先在一台 PDVM00（LineageOS 18.1，C29 vendor，Magisk 30.6）上用 `fastboot boot` 临时验证；随后已按使用者要求用候选 boot 镜像**永久刷入**，重启后再次验证通过（boot 分区哈希 = 候选镜像 `de3c1d…`，原厂备份 `b308…` 保留）：

- 内核：`4.19.152-perf+ #1 SMP PREEMPT Thu Dec 31 13:49:39 CST 2026`；
- 30 个 C29 原厂 vendor 模块、1865 个导入符号，CRC **0 不匹配**；`/proc/modules` 中 29 个（含 `wlan`；`wsa881x_analog` 未加载：vendor init 生效的加载列表不含它，见 `verification/modules-load-config.txt`）；
- Magisk root 正常；Wi‑Fi 连接并通过 `wlan0` 获得 IPv4；显示 720×1600 和触摸正常；SurfaceFlinger 运行；
- DroidSpaces v7.6.0 `check`：**所有 MUST HAVE ✓**；RECOMMENDED 仅缺内核 4.19 本身没有的 New mount API 和 owner-mapped bind 两项；
- Alpine Linux 3.25.1 容器（`alpine-test`）启动成功，PID/IPC 等 namespace 独立，容器内 `ping` 通网关；
- DroidSpaces App v7.6.0 主页显示 1 个容器 / 1 个运行中、内核 `4.19.152-perf+`、SELinux Enforcing，并可进入 `alpine-test` 容器终端（截图见 `verification/`）；
- 启动中 0 个 Oops / panic / Internal error。
- 2026-12-31 17:54 用候选 boot 镜像执行 `fastboot flash boot`；17:56 重启后 `sys.boot_completed=1`，内核、Magisk、29 个模块、Wi‑Fi、显示/触摸、DroidSpaces 和容器再次验证通过；boot 分区 SHA256 = 候选镜像 `de3c1d…`。

完整记录见 [VERIFICATION.md](VERIFICATION.md) 和 `verification/`。

> 本仓库 **不提供 boot.img**。boot 镜像必须包含**你自己手机**的原厂 dtb 和 Magisk ramdisk；请按下面的打包步骤用你自己的 boot 备份生成。`prebuilt/` 里的 `Image.gz`（SHA256 `a27065b26793a8f0ec94dca65f9da895ccbf056a248b400d16ef32c73dc39a14`）就是硬件实测时使用的那个内核二进制。


## 为什么用 BuildVoid 的完整源码

最初用的是 `rtyutechstudio` 的 `oppo/sm4250_r_11.1_a32` 树，但它有两个问题：

1. `techpack/` 被换成了存根，缺少 792 个真实文件（`techpack/display/msm`、`techpack/camera`、`techpack/video`）；原厂内核里有 124 个 `cam_req_mgr` 符号和 1385 个 `sde_` 符号，这份树编出来的内核没有它们。
2. 另有 161 个 vendor 文件与 BuildVoid 官方树不一致（secureguard/rootguard、cmdline parser、充电、音频、触摸等）。

用这份不完整源码做的 v1–v4 都没有在手机上起来，且因为内核没走到 pstore 注册，没留下硬件日志。QEMU 上用同一配置/kABI 补丁（绕过 QCOM SCM）可以走到 init，说明配置本身和 kABI 逻辑不是通用启动问题。最终改用 **BuildVoid 的完整官方源码包**，重新编译后一次通过。

基线：`BuildVoid/oppo_a32_kernel`，commit `4752865bccf185974d6d5132a7caf9d37e2fcb66`（内核、vendor、device 和工具链都在这个包里）。

## 补丁

| 补丁 | 作用 |
|---|---|
| `0001-kabi-sysvipc-task-struct.patch` | 把 `task_struct.sysvsem/sysvshm` 追加到结构体末尾，并对 `__GENKSYMS__` 隐藏，使 `SYSVIPC=y` 不改变 vendor 模块看到的导出符号 CRC |
| `0002-kabi-posix-mqueue-user-struct.patch` | 对 `user_struct.mq_bytes` 做同样处理，使 `POSIX_MQUEUE=y` 不破坏 CRC |
| `0003-droidspaces-xt-qtaguid-panic-fix.patch` | DroidSpaces/LXC 的 `xt_qtaguid` panic 修复（ravindu644） |
| `0004-droidspaces-cgroup-prefix-fix.patch` | DroidSpaces 所需的 cgroup 文件前缀修复（ravindu644） |
| `0005-vermagic-use-utsrelease.patch` | 让模块 vermagic 使用 `UTS_RELEASE`；**对 C29 很关键**，见下 |

`0001`/`0002` 的运行时布局仍然是“在结构体末尾追加字段”，补丁只阻止 genksyms 把新字段算进 CRC；`vmlinux` 和所有内置代码使用新布局，vendor 模块访问的是原有字段，偏移不变。

### vermagic 注意

这台 C29 手机的 30 个原厂模块，`.modinfo` 里都是：

```
vermagic=4.19.152-perf+ SMP preempt mod_unload modversions aarch64
```

BuildVoid 树里的 `include/linux/vermagic.h` 被改成了把 vermagic 固定为 `4.19.152-perf`（没有末尾的 `+`），且他们的 `build_kernel.sh` 还会自动再次固定。那是为了另一个版本的设备。**不要直接跑 BuildVoid 的 `build_kernel.sh`**；用本仓库的 `scripts/build-kernel.sh`，它会在编译前检查 vermagic 补丁确实存在。

## 配置

`configs/droidspaces.config` 基于手机原厂 `/proc/config.gz`，关键差异：

- `CONFIG_LOCALVERSION="-perf+"`
- `CONFIG_SYSVIPC=y`、`CONFIG_POSIX_MQUEUE=y`、`CONFIG_PID_NS=y`、`CONFIG_IPC_NS=y`、`CONFIG_USER_NS=y`、`CONFIG_DEVTMPFS=y`
- `CONFIG_ANDROID_PARANOID_NETWORK` 关闭
- `CONFIG_BRIDGE_NETFILTER=y`、`CONFIG_IP_SET=y`、`CONFIG_MACVLAN=y`、IPv6 NAT、部分 xt 匹配项
- `CONFIG_MODULE_SIG=y` 但 `CONFIG_MODULE_SIG_FORCE=n`（自定义内核的签名 key 与 OPPO 不同；`FORCE=y` 会让原厂模块验签失败）
- `CONFIG_DEBUG_INFO=n`、`CONFIG_SECTION_MISMATCH_WARN_ONLY=y`
- **没有**开启 `CONFIG_CFS_BANDWIDTH` 和 `CONFIG_CGROUP_PIDS`：它们会改动导出符号 CRC，而 DroidSpaces 不要求它们

`configs/stock-to-droidspaces.diff.patch` 是从手机原厂配置到本配置的完整差异。`configs/stock-phone.config` 是原厂配置。

## 构建

### 前提

- 一块 x86_64 Linux 主机；`make`、`gcc`、`flex`、`bison`、`bc`、`cpio`、`openssl` 开发包、`python3`、`gzip` 等内核构建常用工具；
- BuildVoid 的完整包（源码 + 工具链），checkout 到 commit `4752865bccf185974d6d5132a7caf9d37e2fcb66`；
- `patches/`、`configs/` 和本仓库的 `scripts/` 放到这个包的根目录（与 `kernel/`、`toolchain/` 同级）。

### 步骤

```bash
# BuildVoid 的包很大（含 1.8GB 工具链）；按他们的 README 获取/下载
git clone https://github.com/BuildVoid/oppo_a32_kernel.git a32-pkg
cd a32-pkg
git checkout 4752865bccf185974d6d5132a7caf9d37e2fcb66

# 把本仓库的 scripts/ configs/ patches/ 拷到当前目录
cp -r /path/to/this-repo/scripts   .
cp -r /path/to/this-repo/configs   .
cp -r /path/to/this-repo/patches   .

# 应用补丁并构建（O=build 外部编译）
./scripts/build-kernel.sh --apply-patches
```

输出：

```
build/arch/arm64/boot/Image.gz
build/Module.symvers
```

脚本默认使用包内的 clang 10.0.7 和 GCC 4.9 binutils，`TARGET_PRODUCT=bengal`，`CC=clang`，不传 `LLVM_IAS=1`，因此 Kernel 会使用 GNU as（与实测环境一致）。

### 环境注意

- **必须外部编译（`O=`）**。Kbuild 只有在 `KBUILD_SRC` 非空时才给每个目录加 `-I$(src)`；在源码树内直接 `make` 会在真实 camera/touchscreen 源文件（局部 include）上报错。
- 实测主机是 Arch Linux。Snapdragon LLVM 10.0.7 的 clang 需要 `libc++`/`libc++abi` 和 `libtinfo.so.5`（例如 `ncurses5-compat-libs`）；如果 clang 启动时报缺库，可以把这些库解到一个目录并用 `SUPPORT_LIBS` 指定：

  ```bash
  SUPPORT_LIBS=/path/to/libs ./scripts/build-kernel.sh
  ```

- Host OpenSSL 3 需要 `HOSTCFLAGS=-DOPENSSL_ENGINE_STUBS`；脚本已默认传。
- 其他位置可用环境变量覆盖：`KSRC`、`CLANG_BIN`、`GCC49_BIN`、`CONFIG`、`OUT`、`JOBS`。
- 重新编译时 kernel banner 里的构建日期/主机名会变，所以 gzip 的 SHA256 不会与 `prebuilt/` 完全相同；请以版本串、vermagic 和 CRC 校验为准。

### 校验 vendor 模块的 CRC

把手机 `/vendor/lib/modules/*.ko`（本机为 30 个）拉到仓库根目录的 `vendor-modules-orig/`，并把 clang 工具链的 `llvm-objcopy` 加到 PATH：

```bash
PATH="$(pwd)/toolchain/Snapdragon-LLVM-ARM-Compiler-10.0.7-for-Android-NDK/bin:$PATH" \
  python3 check-vendor-crc.py build/Module.symvers
```

期望输出：

```
vendor modules: 30
checked imports: 1865
mismatches: 0
modules affected: 0
```

（`configs/stock-phone.config` 之外改配置、尤其打开 `CFS_BANDWIDTH`/`CGROUP_PIDS`/`NF_TABLES` 等，会改变导出符号 CRC；改完必须重新跑这个检查。）

## 打包 boot 镜像

需要：

- 本仓库的 `prebuilt/Image.gz-droidspaces-v5`（或自己构建的 `Image.gz`）；
- 你手机当前的 **Magisk boot 备份**（例如用 `adb exec-out su -c 'dd if=/dev/block/bootdevice/by-name/boot 2>/dev/null' > boot-backup.img` 拉出，文件应为 `100663296` 字节；也可以从 TWRP 备份）；
- `magiskboot`。如果它是 ARM 二进制（从手机/AnyKernel3 里拿到的常见情况），在 x86 主机用 `qemu-arm` 运行。

```bash
# 生成带安全参数的测试镜像
./scripts/pack-boot.sh \
  --base boot-backup.img \
  --image prebuilt/Image.gz-droidspaces-v5 \
  --out boot-ds-test.img \
  --extra-cmdline "oops=panic" \
  --magiskboot "qemu-arm /path/to/magiskboot"

# 生成正式候选镜像（与测试镜像唯一区别：不再追加 oops=panic）
./scripts/pack-boot.sh \
  --base boot-backup.img \
  --image prebuilt/Image.gz-droidspaces-v5 \
  --out boot-ds.img \
  --magiskboot "qemu-arm /path/to/magiskboot"
```

脚本只替换 boot 镜像的内核段，保留你的 ramdisk、dtb 和 cmdline，并在打包后重新解包校验 ramdisk/dtb 未变。测试镜像额外加 `oops=panic` 的原因：内核配置里 `CONFIG_PANIC_TIMEOUT=5`，oops 变 panic 后 5 秒自动重启；用 `fastboot boot` 临时启动时，重启会回到当时 boot 分区里的内核（如果还没永久刷入，就是原厂内核），减少需要物理按键恢复的情况。

## 测试与永久刷入

```bash
adb reboot bootloader
fastboot boot boot-ds-test.img
# 等 1–2 分钟，手机起来后:
adb shell su -c '/data/local/Droidspaces/bin/droidspaces check'
adb shell su -c '/data/local/Droidspaces/bin/droidspaces --name=alpine-test \
  --rootfs=/data/local/Droidspaces/Containers/alpine-test/rootfs --net=host start'
```

`fastboot boot` 不会写 boot 分区；确认 Wi‑Fi、Magisk、DroidSpaces 都正常后，再决定是否永久刷入：

```bash
fastboot flash boot boot-ds.img
```

**回滚**（任何时候）：

```bash
fastboot flash boot boot-backup.img
```

刷入前务必确认 boot 备份存在且可读；数据分区不会动。如 boot 起不来但还能进 fastboot，刷回备份即可；如果连 fastboot 都进不去，需要 TWRP/EDL 或物理按键组合。

> **硬件验证流程**：先通过 `fastboot boot` 临时启动，确认 Wi‑Fi、Magisk、DroidSpaces 正常后，测试设备上又用候选 boot 镜像永久刷入并重启再次验证。fastboot 测试期间 boot 分区保持原厂备份（SHA256 `b308cbdf7e655d1977f1221b1057523bb0eece9d5fd0117539546aed937c3e72`）；永久刷入后 boot 分区哈希等于候选镜像（`de3c1d1485149eb4576ebbe39d1f9d4ab1904196d61f3084affddf6b1c78660b`），原厂备份保留。本仓库不分发 boot 镜像。

## 已知限制与非致命 warning

- `New mount API`（需要 5.2）和 `Owner-mapped bind mounts`（需要 5.12）在本 4.19 内核上不可用；
- `CPU limit`（`CFS_BANDWIDTH`）和 `Process limit`（`CGROUP_PIDS`）不可用（见上）；
- 启动日志中有两个非致命 warning：
  1. `cam_tfe_probe`（TFE2）返回 `-22`，在 cleanup 路径触发 `__clk_put` warning；相机 TFE2 相关功能不可用（DroidSpaces 不需要相机）；
  2. SoundWire 厂商模块 `swr_ctrl_dlkm` 的 runtime suspend 路径触发 `enable_irq` warning；所有音频模块都能加载，未观察到功能影响。
- DroidSpaces App v7.6.0 在测试时已打开并进入 `alpine-test` 容器终端，主页显示 1 个运行中容器；内核 `check` 用同一版本运行时 CLI 验证（没有逐页检查 App 的设置界面）。
- 只在这个 C29 vendor + LineageOS 18.1 + Magisk 30.6 组合上实测过；换 vendor 版本或 ROM 时，模块 vermagic/CRC 可能不同，需要重新验证。
- 内核是非 GKI 的 OPPO 4.19；`MODULE_SIG_FORCE` 必须保持关闭，`LOCALVERSION` 和 vermagic 也不能随意改。

## 仓库目录

```
patches/                5 个补丁（相对 BuildVoid commit 4752865...）
configs/                droidspaces.config、stock-phone.config、差异
scripts/build-kernel.sh 外部编译（O=build）
scripts/pack-boot.sh    换内核段打包 boot
check-vendor-crc.py     对照 30 个 vendor 模块的符号 CRC
prebuilt/               Image.gz-droidspaces-v5（实测用内核）+ SHA256SUMS
verification/           实际硬件验证的日志（已脱敏）和设备/App 截图
CONTRIBUTING.md         贡献指南（问题报告、补丁、兼容性测试）
.github/ISSUE_TEMPLATE/ Issue 表单（问题报告 / 兼容性报告）
COPYING                 Linux 内核原始 SPDX 许可说明（指向 LICENSES/）
LICENSE                 GPL-2.0 全文
LICENSES/               GPL-2.0 与 Linux-syscall-note
```

## 路线图

- **阶段 1 · 当前（v1.0.0）**：DroidSpaces 内核方案 + 原厂 vendor 兼容 + 验证记录；
- **阶段 2 · 扩展研究**：在不破坏 vendor kABI 的前提下探索更多内核能力（namespace/OverlayFS 已具备；KVM 需先确认 SM4250 硬件虚拟化与 4.19 的支持条件；网络虚拟化）。每一项都要先过 CRC 校验，不盲目开配置；
- **阶段 3 · 长期**：设备检测 → 备份检查 → CRC 检查 → 构建 → 生成 `fastboot boot` 测试镜像与校验报告的构建工具。目前**只是计划，未实现**；即使实现也不会自动刷机，刷入仍需用户确认与回滚保障。

## 参与

欢迎兼容性测试（尤其是其他 ROM/vendor）、补丁和文档修正。先读 [CONTRIBUTING.md](CONTRIBUTING.md)；问题用 [Issues](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/issues/new/choose) 的“问题报告 / 兼容性测试报告”模板提交。**不要上传 IMEI/序列号/MAC/SSID 截图，也不要上传自己的 boot.img。**

**正在征集其他 PDVM00 用户的测试报告**：见 [置顶 issue #1](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/issues/1)。别的 ROM、vendor、Magisk 版本，或者失败的结果都欢迎——失败记录同样有价值。只是帮忙测试的话，先备份 boot、用 `fastboot boot` 临时启动即可，不必永久刷入。

## 致谢与许可

- 基线源码/工具链/打包： [BuildVoid/oppo_a32_kernel](https://github.com/BuildVoid/oppo_a32_kernel)（感谢 rtyutechstudio 参与测试）；
- DroidSpaces 的两个内核补丁与 App/运行时： [ravindu644/Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS)；
- 内核源码来自 OPPO 公开的 Android 11 C29 内核源码。

内核补丁、配置和脚本按 GPL-2.0 提供（见 `LICENSE`、`LICENSES/`；内核自带的 SPDX 说明在 `COPYING`），不提供任何担保。刷机有风险，请自行备份。

## English summary

Patches, config and build scripts for a Linux 4.19.152-perf+ kernel for the OPPO A32 (PDVM00, SM4250/bengal) running LineageOS 18.1 with ColorOS 11.1 C.29 vendor. The kernel keeps Magisk root and the 30 OPPO vendor modules ABI-compatible (all 30 CRC-verified; 29 loaded at runtime because the vendor init load list excludes `wsa881x_analog`), and adds DroidSpaces kernel features. The README starts with a user-oriented guide (what DroidSpaces is, compatibility, quick start, recovery) and then goes into the technical details. Compatibility is only verified for PDVM00 + LineageOS 18.1 (Android 11) + C29 vendor + Magisk 30.6; other ROMs/vendors/devices are untested (see the compatibility table). It was verified on hardware first via `fastboot boot` and then permanently flashed and re-verified on the test device: DroidSpaces v7.6.0 reports all required features, and an Alpine 3.25 container runs. Release v1.0.0 is the first verified release. Base: BuildVoid/oppo_a32_kernel at commit `4752865bccf185974d6d5132a7caf9d37e2fcb66`. Build out-of-tree with `O=`; patch 0005 is essential because C29 vendor modules expect `4.19.152-perf+` (BuildVoid's tree pins `4.19.152-perf`). No boot image is shipped; pack the prebuilt `Image.gz` with your own Magisk boot image using `scripts/pack-boot.sh`. GPL-2.0.
