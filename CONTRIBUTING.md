# 参与贡献

这个项目的目标是让解决过的问题**可复现、可验证**。欢迎 Bug 报告、兼容性测试结果、补丁和文档修正。

兼容性声明以证据为准：只声称已验证的环境；报告时也请只写**实际测试过**的结果，没测过的就写“未测试”。

## 提交问题之前

1. 先读 README 的[兼容性表](README.md)和 [VERIFICATION.md](VERIFICATION.md) 的已知限制；不在已验证环境里的问题也欢迎报告，但请标明环境。
2. 收集下面的信息（**务必脱敏**，不要发 IMEI/序列号/MAC/IP/SSID）。
3. 如果启动失败：先确认能否进 fastboot，以及是否有原厂 boot 备份。

## 用 Issue 模板

在 [新建 Issue](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/issues/new/choose) 选择：

- **问题报告**：启动失败、Wi‑Fi、vendor 模块、DroidSpaces 或容器问题；
- **兼容性测试报告**：在其他 ROM/vendor/设备上测试的结果（成功或失败都欢迎）。

另外，仓库正在征集其他 PDVM00 用户的测试结果：[置顶 issue #1](https://github.com/pingkernel/oppo-a32-droidspaces-kernel/issues/1)。

空白 Issue 已关闭。安全敏感的问题（例如可能被利用的内核漏洞）请不要公开细节，改用仓库 Security 页的 GitHub Security Advisory 私下报告。

## 报告问题需要的信息

```bash
adb shell getprop ro.build.display.id        # 例如 PDVM00_11_C.29
adb shell getprop ro.build.version.release   # Android 版本
adb shell getprop ro.lineage.display.version # LineageOS 版本（如有）
adb shell uname -a
adb shell su -c 'cat /proc/modules' | awk '{print $1}' | sort
adb shell su -c '/data/local/Droidspaces/bin/droidspaces check'
adb shell su -c 'dmesg | grep -E "Oops|panic|WARNING: CPU"'
```

贴脱敏后的日志。**不要贴**：

- boot.img、整分区 dump 或 `/data` 备份；
- 序列号、IMEI、MAC、IP、SSID、定位信息；
- 任何 token、密钥或账号信息。

## 提交补丁

1. Fork，从 `main` 建分支。
2. 按 [README](README.md) 构建；改动内核配置或补丁后**必须**重跑 vendor CRC 校验：

   ```bash
   PATH="$(pwd)/toolchain/Snapdragon-LLVM-ARM-Compiler-10.0.7-for-Android-NDK/bin:$PATH" \
     python3 check-vendor-crc.py build/Module.symvers
   ```

   期望 `mismatches: 0`。如果 CRC 发生变化，请在 PR 中说明为什么不可避免，以及如何验证原厂模块仍能加载。
3. 硬件测试优先用 `fastboot boot` 临时启动，不写 boot 分区；不要默认要求用户直接 `fastboot flash`。
4. PR 里写清：基线 commit、配置/补丁改动、验证环境、实际加载的模块、DroidSpaces `check` 结果、容器测试、已知副作用和回滚方法。验证日志放 `verification/` 并脱敏。
5. 一个 PR 只做一件事；提交信息写清“为什么”。

## 文档/代码风格

- 注释解释“为什么”，不要只复述“做了什么”；
- 文档以简体中文为主，英文摘要可以补充；
- 不要提交构建产物（`build/`、`*.img`、`*.zip`）；`prebuilt/` 只在验证过的发布时更新。

## 隐私

- 日志和截图必须脱敏；
- 不要在 issue/PR 中附上自己的 boot.img（含手机 dtb 与 Magisk ramdisk）；
- 截图前注意隐藏运营商、SSID、IP、IMEI、序列号。

## 许可

贡献按 GPL-2.0 发布（见 [LICENSE](LICENSE)、[LICENSES/](LICENSES/)、[COPYING](COPYING)）。提交 PR 即视为同意按同一许可发布。
