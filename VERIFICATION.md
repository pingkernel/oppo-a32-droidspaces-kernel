# 硬件验证记录

日期：2026-12-31。测试设备：OPPO A32 / PDVM00（SM4250 / bengal），LineageOS 18.1（Android 11，`arm64_bvS`，2022-07-15 版本），ColorOS 11.1 **C29** vendor，Magisk 30.6。

## 被测内核与测试方式

- 内核版本：`4.19.152-perf+ #1 SMP PREEMPT Thu Dec 31 13:49:39 CST 2026`
- 编译器：`clang version 10.0.7 for Android NDK` + `GNU ld (binutils-2.27-bd24d23f) 2.27.0.20170315`
- `Image.gz` SHA256：`a27065b26793a8f0ec94dca65f9da895ccbf056a248b400d16ef32c73dc39a14`
- 测试镜像：`backup-.../boot.img`（原厂 Magisk boot）只替换内核段，cmdline 追加 `oops=panic`；SHA256 `e3e4cc17a63cefadf092aff991e6de0e06550aeff4deb56acc31c15bd701cdce`
- 候选永久镜像：同样的 `Image.gz` + 原厂 Magisk ramdisk/dtb，cmdline 不改；SHA256 `de3c1d1485149eb4576ebbe39d1f9d4ab1904196d61f3084affddf6b1c78660b`（与测试镜像唯一区别是 cmdline；2026-12-31 17:54 已永久刷入并重启验证）。
- 测试方式：先用 `adb reboot bootloader` + `fastboot boot boot-ds-test.img` 临时验证；2026-12-31 17:54 按使用者明确要求执行 `fastboot flash boot <candidate>` 永久刷入，并重启再次验证（见第 6 节）。
- fastboot 测试阶段 boot 分区 SHA256 保持 `b308cbdf7e655d1977f1221b1057523bb0eece9d5fd0117539546aed937c3e72`（即 `backup-20261230/boot.img` 的哈希）；永久刷入后 boot 分区 SHA256 = `de3c1d1485149eb4576ebbe39d1f9d4ab1904196d61f3084affddf6b1c78660b`（等于候选镜像），原厂备份仍保留。

测试镜像的 ramdisk 与原 boot 的 ramdisk 相同，dtb 与原 boot 相同；`pack-boot.sh` 在每次打包后重新解包并 cmp 校验。`oops=panic` 只用于让首次测试更安全：配置中 `CONFIG_PANIC_TIMEOUT=5`，oops 变 panic 后 5 秒自动重启；用 `fastboot boot` 时重启会回到原厂 boot 分区。

## 1. 模块 ABI / CRC

```
kernel exported symbols: 11814
vendor modules: 30
checked imports: 1865
mismatches: 0
modules affected: 0
distinct mismatched symbols: 0
```

测试用的是 C29 原厂的 30 个 `.ko`（`vendor-modules-orig/`），完整输出见 `verification/crc-check.txt`。

内核模块 vermagic：

```
4.19.152-perf+ SMP preempt mod_unload modversions aarch64
```

与原厂模块 `.modinfo` 完全一致。

## 2. 实际启动后的内核状态

见 `verification/kernel-version.txt`：

```
Linux localhost 4.19.152-perf+ #1 SMP PREEMPT Thu Dec 31 13:49:39 CST 2026 aarch64
Linux version 4.19.152-perf+ (ping@archlinux) (clang version 10.0.7 for Android NDK, GNU ld (binutils-2.27-bd24d23f) 2.27.0.20170315) #1 SMP PREEMPT Thu Dec 31 13:49:39 CST 2026
```

- `sys.boot_completed=1`；
- `su -c id` → `uid=0(root) ... context=u:r:magisk:s0`（Magisk 正常）；
- `/proc/modules`：29 个模块，含 `wlan`、`machine_dlkm`、`rouleur_dlkm`、`wcd937x_dlkm`、`aw87xxx_dlkm`、`sia81xx_dlkm` 等；清单见 `verification/modules-loaded.txt`。30 个原厂 `.ko` 中唯一未加载的是 `wsa881x_analog`：本机 vendor init 生效的 modprobe 列表里没有它——`/vendor/etc/init/hw/init.target.rc` 第 33 行包含它的旧命令被注释，第 35 行生效命令使用 `audio_aw87xxx` + `audio_sia81xx`（28 个音频模块 + `wlan` = 29）；证据见 `verification/modules-load-config.txt`。这是 vendor 配置决定的，不是本内核的兼容性问题，Wi‑Fi/音频实测正常；
- `wlan0` 为 `UP` 并分配了 IPv4；见 `verification/wifi.txt`（MAC/IP 已脱敏）；
- SurfaceFlinger 为 `running`；dmesg 中 `dsi_display_set_mode ... hactive= 720,vactive= 1600,fps=60`；触摸日志有 `Touchpanel id 0` 事件；
- `dmesg` 中 Oops / Kernel panic / Internal error 计数均为 0。

启动日志中有 2 条 `WARNING: CPU`，均非致命：

1. `drivers/clk/clk.c:4884 __clk_put`，调用栈来自 `cam_tfe_probe` → `cam_tfe_deinit_soc_resources`（TFE2 探测返回 `-22` 后的清理路径）；
2. `kernel/irq/manage.c:621 enable_irq`，调用栈来自 `swr_ctrl_dlkm` 的 `swrm_runtime_suspend`（SoundWire vendor 模块）。

完整栈见 `verification/warnings.txt`。系统正常启动，Wi‑Fi、音频模块、显示、触摸和 DroidSpaces 均可用。

## 3. DroidSpaces

运行时：DroidSpaces v7.6.0（`/data/local/Droidspaces/bin/droidspaces`）。

`droidspaces check` 结果（完整见 `verification/droidspaces-check.txt`）：

- MUST HAVE：**全部 ✓**（Root、Linux version、PID namespace、Mount namespace、UTS namespace、IPC namespace、pivot_root、/proc、/sys、Seccomp）
- RECOMMENDED：除 `New mount API`（内核 5.2+）和 `Owner-mapped bind mounts`（内核 5.12+）外全部 ✓（含 devtmpfs）
- OPTIONAL：`Macvlan`、`IPv6 NAT`、`Sandboxing (user namespaces)` 等 ✓；`CPU limit` 与 `Process limit` ✗（`CFS_BANDWIDTH` / `CGROUP_PIDS` 未开启）

总结：`[✓] All required features found!`

容器测试（完整命令输出见 `verification/container-test.txt`）：

```bash
su -c '/data/local/Droidspaces/bin/droidspaces \
  --name=alpine-test \
  --rootfs=/data/local/Droidspaces/Containers/alpine-test/rootfs \
  --net=host start'
```

- 容器 `alpine-test` 启动成功（测试时 PID 5343，`droidspaces show` 显示 RUNNING）；
- 容器内：`Alpine Linux v3.25.1`、`uid=0(root)`、hostname `alpine-test`、`/proc/1/comm` = `init`；
- `/proc/self/ns` 中 `ipc`、`pid`、`mnt`、`net`、`uts`、`user`、`cgroup` 均存在且独立；
- 容器内 `ping -c 1 -W 3 <LAN-gateway>` 成功，0% 丢包；
- 容器内 `uname -a` 显示的是本次内核：`4.19.152-perf+ #1 SMP PREEMPT Thu Dec 31 13:49:39 CST 2026`。

App 侧：

- DroidSpaces App v7.6.0（`com.droidspaces.app`）主页显示 **1 个容器 / 1 个运行中**、内核 `4.19.152-perf+`、SELinux `Enforcing`、Android 11 (30)，并提示“Droidspaces 已被授予超级用户权限”；截图见 `verification/droidspaces-app-home.png`；
- App 当时也打开着 `alpine-test` 的容器终端（`root@alpine-test:~#`），截图见 `verification/droidspaces-app-container.png`；
- 内核支持项的 `check` 是用同一版本的 `droidspaces` 运行时 CLI 跑的（App 与 CLI 共用运行时/daemon），没有逐页检查 App 的设置界面。

## 4. 部署与安全

- 先用 `fastboot boot` 临时启动验证；随后按使用者明确要求执行 `fastboot flash boot <candidate>` 永久刷入，重启后再次验证；
- fastboot 测试阶段 boot 分区保持原厂备份 `b308...`；永久刷入后为候选镜像 `de3c1d...`；原厂备份保留，回滚步骤见 [README.md](README.md#测试与永久刷入)；
- 本仓库不包含 boot.img；`prebuilt/Image.gz-droidspaces-v5` 是实测内核本体；
- 永久刷入是在用户明确要求后执行的。

## 5. 构建/历史说明

- 最终内核由 BuildVoid 官方完整源码树（commit `4752865bccf185974d6d5132a7caf9d37e2fcb66`）按官方目录布局、使用本仓库的 5 个补丁和 `configs/droidspaces.config` 编译；使用 `O=build` 外部编译，`TARGET_PRODUCT=bengal`，clang 10.0.7 + GCC 4.9 binutils。
- 更早的 `rtyutechstudio` 源码树缺少 792 个 techpack 文件（display/camera/video）且 161 个 vendor 文件与官方树不同；用它构建的 v1–v4 没有在硬件上启动（未走到 pstore，故无硬件日志）。
- QEMU 对照：同一配置 + kABI 补丁的内核，在绕过 QCOM SCM 后可以走到用户态 init，说明配置/kABI 在通用 ARM64 启动路径上没有挂掉；最终问题通过换用完整官方源码树解决。
- `scripts/build-kernel.sh` 已在官方布局上做过一次增量验证（输出 `Image.gz` 的 SHA256 保持 `a27065...`）。完全重新构建时，内核 banner 的构建时间会变，因此 gzip 文件哈希可能不同；版本串、vermagic、符号集合和模块 CRC 应保持一致。
- 测试只覆盖了 C29 vendor + LineageOS 18.1 + Magisk 30.6；其他 vendor/ROM 需要重新校验 `vermagic` 和 CRC。

## 6. 永久刷入验证（2026-12-31 17:54）

- 执行 `fastboot flash boot <candidate>`：`Sending 'boot' (98304 KB) OKAY`、`Writing 'boot' OKAY`，随后重启。
- 重启后 17:56:38 adb 上线，`sys.boot_completed=1`；`/proc/version` 仍是同一次 `13:49:39` 构建；`/proc/cmdline` 已恢复原厂参数，不含 `oops=panic`。
- boot 分区 SHA256 = `de3c1d1485149eb4576ebbe39d1f9d4ab1904196d61f3084affddf6b1c78660b`（等于候选镜像）；原厂备份 `b308cbdf...` 仍保留。
- Magisk root：`uid=0(root) ... u:r:magisk:s0`；29 个模块加载（含 `wlan`）；`wlan0` UP；SurfaceFlinger running；显示 `720x1600@60`；DroidSpaces `check` 所有必需项 ✓。
- 重启后重新启动 `alpine-test`（当时 PID 5518），容器内 `uname` 为同一内核，`ping` 网关 0% 丢包。
- 设备信息截图 `verification/android-version-kernel.png`：Android 11、LineageOS `18.1-20220715-UNOFFICIAL-arm64_bvS`、内核 `4.19.152-perf+ #1 Thu Dec 31 13:49:39 CST 2026`、版本号 `PDVM00_11_C.29`。
- 触摸驱动在 dmesg 中完成固件更新（`touchpanel: fw update finished`），节选见 `verification/permanent-flash.txt` 的 touch 段。
- 原始输出见 `verification/permanent-flash.txt`。
