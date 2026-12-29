# K90 Ultra（warsaw）PABL-FB + SukiSU Nova 环境隐藏与恢复后修复 Playbook

一套在 **已装好 PABL-FB 伪回锁（NO_AVB）** 的 Redmi K90 Ultra（`warsaw` / `M332BF`，SM8750）上，
完成 **Root 升级、ZygiskNext 隐藏、VBH 哈希对齐、恢复备份后应用闪退修复** 的实测流程与脚本。

> 适用前提：设备已经完成 PABL-FB 伪回锁安装并正常进入 Android。**不要**在过程中清数据、刷 PABL、刷 boot_a。
> 所有写操作前先备份当前分区/属性。

## 目录

- [结果一览](#结果一览)
- [0. 安全红线](#0-安全红线)
- [1. 先判断设备状态](#1-先判断设备状态)
- [2. VBH 哈希不一致（检测报 Bootloader/TEE 异常）](#2-vbh-哈希不一致)
- [3. 升级 SukiSU Nova 到 v3.0.1（UAPI 7），同时不破坏 PABL-FB](#3-升级-sukisu-nova-到-v301uapi-7)
- [4. ZygiskNext 1.5.3-904 与环境隐藏](#4-zygisknext-153-904-与环境隐藏)
- [5. 恢复备份后应用闪退（外部存储 UID 错位）](#5-恢复备份后应用闪退外部存储-uid-错位)
- [6. 最终检查清单](#6-最终检查清单)
- [7. 踩坑速查](#7-踩坑速查)
- [docs/case-k90-ultra-warsaw.md](docs/case-k90-ultra-warsaw.md)

## 结果一览

实测完成后的状态：

| 项目 | 状态 |
|---|---|
| 伪回锁 | `verifiedbootstate=green`、`flash.locked=1`、`vbmeta.device_state=locked`、`veritymode=enforcing` |
| VBH | `ro.boot.vbmeta.digest` 与 `/proc/bootconfig`、KeyMint 注入值三者一致 |
| Root | SukiSU Nova 管理器 v3.0.1 (35203)，LKM `android15-6.6`，`ksud 3.0.1 (uapi: 7)` |
| Zygisk | ZygiskNext 1.5.3 (904)，匿名内存 / 内置链接器 / 仅还原挂载开启；内置 Zygisk 关闭 |
| 检测 | 春秋 Native Check、Maple 主要异常项清零（依赖 App Profile 配置） |
| 稳定性 | 抖音、企业微信等恢复后闪退修复 |

## 0. 安全红线

1. **不要清数据、不要刷 `boot_a`、不要重新执行 PABL 安装脚本**。`boot_a` 现在是
   `PABL UEFI 前段 + 尾随原厂 boot 容器`，任何“直接刷普通 boot / 直接安装 LKM 到 boot”的操作都会毁掉伪回锁。
2. **SukiSU 的“直接安装”在 PABL-FB 上不可用**。失败是保护，不要绕过。LKM 更新走 `init_boot`。
3. PABL 是 **NO_AVB 伪回锁**，不是重新锁 BL；**严禁执行 `fastboot oem lock` / `flashing lock`**。
4. 修改任何分区前先备份到电脑；至少备份 `init_boot_a`、`/data/adb/boot_hash`、模块目录。
5. 不要在 PABL-FB 菜单长时间充电（UEFI 阶段温控未接管）。

## 1. 先判断设备状态

```bash
adb devices -l
adb shell "getprop sys.boot_completed; getprop ro.boot.verifiedbootstate; \
  getprop ro.boot.flash.locked; getprop ro.boot.vbmeta.device_state; \
  getprop ro.boot.vbmeta.digest; getprop ro.boot.vbmeta.size; \
  getprop ro.boot.vbmeta.hash_alg; getprop ro.boot.veritymode"
adb shell "su -c '/data/adb/ksu/bin/ksud --version; cat /proc/modules | grep kernelsu'"
adb shell "su -c 'grep -E \"vbmeta.digest|verifiedbootstate|veritymode\" /proc/bootconfig'"
```

关键点：**`getprop ro.boot.vbmeta.digest` 必须等于 `/proc/bootconfig` 的 `androidboot.vbmeta.digest`**。
两者不一致时才会出现 KeyMint 证明（TEE 里的 verifiedBootHash）与系统属性对不上。

## 2. VBH 哈希不一致

### 现象

- `getprop ro.boot.vbmeta.digest` = 旧值（形如 `<OLD_VBH_HEX>`）
- `/proc/bootconfig` 与 PABL FBLOG 的 `VbhSha256` = 当前链值（形如 `<CURRENT_VBH_HEX>`）
- 春秋/Maple 报 Bootloader 或 TEE 不一致。

### 根因（实测）

恢复旧 `/data` 备份时带回了旧的 **`/data/adb/boot_hash`**。第三方“Tricky Addon Enhanced（`.TA_enhanced`）”类模块的
`prop.sh` 在每次开机时读该文件并 `resetprop ro.boot.vbmeta.digest`，把 PABL 在 bootconfig 里给出的正确值覆盖成旧值。

### 修复

```bash
# 1) 查看两个值
adb shell "getprop ro.boot.vbmeta.digest"
adb shell "su -c 'grep vbmeta.digest /proc/bootconfig'"

# 2) 用当前正确值（来自 /proc/bootconfig）更新 boot_hash，保留旧值备份
adb shell "su -c 'cp -a /data/adb/boot_hash /data/adb/boot_hash.bak-old; \
  echo <CORRECT_VBH_HEX> > /data/adb/boot_hash; chmod 644 /data/adb/boot_hash'"

# 3) 立即应用并验证
adb shell "su -c '/data/adb/ksu/bin/resetprop -n ro.boot.vbmeta.digest <CORRECT_VBH_HEX>'"
adb shell "getprop ro.boot.vbmeta.digest"
```

重启后再确认：`getprop` 与 `/proc/bootconfig` 必须继续一致。

也可以直接用脚本（默认 dry-run，`--apply` 才写入并立即 resetprop）：

```bash
adb push scripts/fix-vbh-boot-hash.sh /data/local/tmp/fix-vbh-boot-hash.sh
adb shell "su -c 'sh /data/local/tmp/fix-vbh-boot-hash.sh'"
adb shell "su -c 'sh /data/local/tmp/fix-vbh-boot-hash.sh --apply'"
```

> 若没有安装这类模块：PABL NO_AVB 会在 `VERIFICATION_DISABLED` 时只写 `verifiedbootstate/keymaster`，
> 此时 `ro.boot.vbmeta.digest` 可能来自 PABL 沿用的 StockABL bootconfig；同样以 `/proc/bootconfig` 为准先比对。
> 不要盲目套用其他机型的 digest。

### 2.1 关闭开机屏显日志（PABL-FB）

PABL-FB 的 `misc+0x1000` 配置块（`PABL` 魔数，32 字节，末尾 CRC32）中：

- `+0x08 DisableScreenLog`：**0=启用屏显日志，1=禁用**（注意语义，别把 0 当关闭）
- `+0x09 RecordEarlyKlog`：0=关，1=开
- `+0x06 PrimaryBootEsp`：2=直接启动 Android

官方改法（进入 PABL-FB fastboot 模式后）：

```bash
fastboot oem toggle-log-display 1      # 1 = 禁用屏显日志
fastboot oem record-early-klog 0
fastboot oem set-primary-boot android
```

也可在 Android root 下用 `scripts/pabl_misc_cfg_tool.py` 修改从 `misc` 拉出的 16KB 头部：先备份，校验魔数与 CRC，
只改对应字节并重算 CRC，再只写回 LBA1（4096 B），写后核对 sha256。不要手改 CRC。

## 3. 升级 SukiSU Nova 到 v3.0.1（UAPI 7）

ZygiskNext 1.5.3-904 的安装脚本要求 **KernelSU UAPI ≥ 7**。SukiSU Nova v3.0.0（35000-6）是 UAPI 6，
所以必须同时升级 **管理器 APK + LKM**。LKM 装在 `init_boot`，**与 PABL 的 `boot_a` 无关**。

### 3.1 下载官方产物

来源：<https://git.nya.shirkneko.top:20003/shirkneko/SukiSU/releases/tag/v3.0.1>

- `SukiSU_Nova_v3.0.1_35203-release.apk`
- `lkm-aarch64-android15-6.6_kernelsu.ko`（K90 Ultra 内核 KMI 为 `android15-6.6`）
- `ksud-aarch64-linux-android`
- `ksuinit-aarch64`

### 3.2 备份

```bash
adb exec-out "su -c 'dd if=/dev/block/by-name/init_boot_a bs=4M 2>/dev/null'" > init_boot_a_before.img
adb pull /data/adb/ksu/ksu_backup_<id> ./stock_init_boot_backup.img   # ksud 保存的原厂 init_boot
adb shell "su -c 'cp -a /data/adb/ksu/bin/ksud /data/adb/ksu/bin/ksud.bak-uapi6'"
```

### 3.3 离线修补 init_boot（不刷 boot_a）

```bash
adb push ksud-aarch64-linux-android /data/local/tmp/ksud-new
adb push lkm-aarch64-android15-6.6_kernelsu.ko /data/local/tmp/ksu-new.ko
adb shell "su -c 'chmod 755 /data/local/tmp/ksud-new; \
  cp /data/adb/ksu/ksu_backup_<id> /data/local/tmp/stock.img'"
adb shell "su -c 'cd /data/local/tmp && \
  ./ksud-new boot-patch -b /data/local/tmp/stock.img -m /data/local/tmp/ksu-new.ko \
  --kmi android15-6.6 --partition init_boot'"
# 输出：/data/local/tmp/kernelsu_patched_*.img（8MB）
```

### 3.4 写入 init_boot_a（需要处理 SELinux 与块设备只读）

实测写入时会有两个拦路点：

1. 块设备默认只读：`blockdev --getro /dev/block/by-name/init_boot_a` 返回 `1`
2. `ksu` 域写 `boot_block_device` 被 SELinux 拒绝

处理（仅本次开机生效，重启自动恢复原策略）：

```bash
adb shell "su -c '/data/adb/ksu/bin/ksud sepolicy patch \"allow ksu boot_block_device blk_file { read write open getattr }\"'"
adb shell "su -c 'blockdev --setrw /dev/block/by-name/init_boot_a'"
adb shell "su -c 'dd if=/data/local/tmp/kernelsu_patched_<ts>.img of=/dev/block/by-name/init_boot_a bs=4M'"
adb shell "su -c 'sync; sha256sum /dev/block/by-name/init_boot_a'"
```

> 注意：`ksud boot-patch -b <file> --flash` 会尝试把 `<file>` 当块设备刷，实测报 `Failed to set rw ... : 25`。
> 推荐：先离线产出 patched 镜像（不带 `-f`），再按上面三步写入，写完核对 sha256。

### 3.5 更新用户态工具与 APK

```bash
adb push ksud-aarch64-linux-android /data/local/tmp/ksud-new
adb push ksuinit-aarch64 /data/local/tmp/ksuinit-new
adb shell "su -c 'cp /data/local/tmp/ksud-new /data/adb/ksu/bin/ksud; \
  cp /data/local/tmp/ksuinit-new /data/adb/ksu/bin/ksuinit; \
  chmod 755 /data/adb/ksu/bin/ksud /data/adb/ksu/bin/ksuinit'"
adb push SukiSU_Nova_v3.0.1_35203-release.apk /data/local/tmp/sukisu.apk
adb shell "su -c 'pm install -r -d --user 0 /data/local/tmp/sukisu.apk'"
adb reboot
```

重启后验证：

```bash
adb shell "su -c '/data/adb/ksu/bin/ksud --version; cat /proc/modules | grep kernelsu'"
# 期望: ksud 3.0.1 (uapi: 7) / kernelsu Live
```

## 4. ZygiskNext 1.5.3-904 与环境隐藏

### 4.1 安装 ZygiskNext 904

来源：<https://github.com/Dr-TSNG/ZygiskNext/releases>（CI Pre-Release `ci-904-52308823635-2`）

- 文件：`Zygisk-Next-1.5.3-904-130c3fb-release.zip`
- SHA-256：`129881721ca9bdc361fd350849f9323a6ac60d8eeedb1ffb315eb9ccffe0b18a`

```bash
adb push Zygisk-Next-1.5.3-904-130c3fb-release.zip /data/local/tmp/zn.zip
adb shell "su -c '/data/adb/ksu/bin/ksud module install /data/local/tmp/zn.zip'"
adb reboot
adb shell "su -c 'cat /data/adb/modules/zygisksu/module.prop; /data/adb/ksu/bin/znctl status'"
```

`znctl status` 应包含：`zygote_states:1`、`inject_state:1`、`modules_with_issue:0`。
若安装报 `KernelSU UAPI 7 or newer is required`，回到第 3 节先升级 LKM。

### 4.2 配置

- 关闭 SukiSU Nova 设置里的“内置 Zygisk / BuiltZygisk”，同一时间只保留一种 Zygisk 实现：
  ```bash
  adb shell "su -c '/data/adb/ksu/bin/ksud zygisk off; /data/adb/ksu/bin/ksud zygisk status'"
  ```
- ZygiskNext 配置（WebUI，或 `znctl`）：
  - 匿名内存：开
  - 使用 Zygisk 链接器：开
  - 排除/挂载策略：仅还原挂载（`enforce-denylist just_umount`）
- 清理内置 Zygisk 残留目录（Maple/春秋会查 `NYA_DIR`）：
  ```bash
  adb shell "su -c 'rm -rf /data/system/nyazygisk'"
  ```
- 清理外挂/Root 工具残留（示例）：
  ```bash
  adb shell "su -c 'rm -f /sdcard/.oukdtft'"
  ```
- SukiSU Nova → 超级用户 → 目标检测 App → App Profile 改为“自定义”：关闭超级用户、临时 Root、卸载模块，
  强制停止后重测（解决 `Zygisk Detected(5)`）。

以上配置与清理可一键执行（幂等，不改分区）：

```bash
adb push scripts/harden-zygisk.sh /data/local/tmp/harden-zygisk.sh
adb shell "su -c 'sh /data/local/tmp/harden-zygisk.sh'"
```

## 5. 恢复备份后应用闪退（外部存储 UID 错位）

### 现象与根因

典型日志：

- 抖音：`SQLiteCantOpenDatabaseException: Permission denied ... /storage/emulated/0/Android/data/com.ss.android.ugc.aweme/...`
- 企业微信：`FORTIFY: fread: null FILE*`（原生层打开文件失败后继续读）

根因：整机恢复时 `/data/data` 与 `/data/user_de/0` 已按当前包 UID `chown`，但
**`/data/media/0/Android/{data,media,obb}` 下仍是重装前的旧 UID**。应用重装后 UID 会变，于是打不开自己的外部数据目录。

### 处理

脚本在工作目录 `scripts/`：

```bash
# 1) 只检查，不修改（会列出所有 UID 不一致的目录）
adb push scripts/check-extdata.sh /data/local/tmp/check-extdata.sh
adb shell "su -c 'sh /data/local/tmp/check-extdata.sh'"

# 2) 修复（默认 dry-run；确认后加 --apply）
adb push scripts/fix-extdata.sh /data/local/tmp/fix-extdata.sh
adb shell "su -c 'sh /data/local/tmp/fix-extdata.sh'"          # 仅打印计划
adb shell "su -c 'sh /data/local/tmp/fix-extdata.sh --apply'"  # 执行 chown -R <uid>:<ext_data_rw_gid>
```

脚本行为：

- 用 `pm list packages -U` 获取每个包当前 UID；
- 逐个扫描 `Android/data`、`Android/media`、`Android/obb/<pkg>`；
- 仅当目录或子项属主不是当前 UID 时，`chown -R <uid>:<gid>`（gid 取 `Android/data` 目录的组，通常 1078）；
- 跳过 `android` 这个系统特殊目录；
- 遇到 **root 所有且带 immutable 标志** 的空目录会跳过并提示——这类通常是 AdGuardHome 等广告拦截模块故意创建的占位目录，
  不是错误（例如 QQ `files/vas_ad`、美团外卖 `.../waimai/assets/promotion`）。

修复后强停并重启应用验证；建议再重启一次设备做最终确认。

## 6. 最终检查清单

运行 `scripts/verify-device.sh`（见脚本），或手动确认：

- [ ] `sys.boot_completed=1`
- [ ] `ro.boot.verifiedbootstate=green`、`ro.boot.flash.locked=1`、`ro.boot.vbmeta.device_state=locked`、`veritymode=enforcing`
- [ ] `getprop ro.boot.vbmeta.digest` == `/proc/bootconfig` 的 `androidboot.vbmeta.digest`
- [ ] `ksud --version` 为 `3.0.1 (uapi: 7)`，`kernelsu` 已在 `/proc/modules`
- [ ] `zygisksu` 版本 1.5.3 (904)，`znctl status` 正常、`modules_with_issue:0`
- [ ] 内置 Zygisk 关闭；`/data/system/nyazygisk` 不存在
- [ ] `check-extdata.sh` 无“非广告拦截占位”的 UID 错位
- [ ] `logcat -b crash -d` 无新的 `FATAL EXCEPTION` / `Fatal signal`
- [ ] 重启后以上全部保持

## 7. 踩坑速查

| 现象 | 原因 | 处理 |
|---|---|---|
| `KernelSU UAPI 7 or newer is required` | 旧 LKM 是 UAPI 6 | 升级 SukiSU Nova v3.0.1（APK + LKM） |
| `ksud boot-patch -f` 报 `Failed to set rw ... : 25` | `--flash` 把输入文件当块设备 | 离线 patch 后 `dd` 到 `init_boot_a` |
| `dd: ... Permission denied` | `boot_block_device` SELinux 拒绝 + 块设备只读 | `ksud sepolicy patch` + `blockdev --setrw` |
| 检测报 `NYA_DIR` 命中 | 内置 Zygisk 残留 `/data/system/nyazygisk` | 关闭内置 Zygisk，删除目录 |
| 检测报 `ro.boot.vbmeta.digest` 不一致 | 恢复的旧 `/data/adb/boot_hash` 被模块写回 | 用 `/proc/bootconfig` 当前值更新并重启 |
| 大量 App 启动闪退 | 外部存储目录仍属旧 UID | 运行 `fix-extdata.sh --apply` |
| 广告目录反复变成 root+immutable | AdGuardHome 等拦截模块 5 秒巡检重建 | 正常行为，跳过即可 |

## 免责声明

本仓库仅为个人设备研究与维护记录，不提供任何破解、绕过付费或规避授权的功能；所有涉及分区写入的操作均存在变砖风险，
请自行确认设备型号、固件版本与备份完整后再操作。
