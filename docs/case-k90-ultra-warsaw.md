# 案例记录：Redmi K90 Ultra（warsaw）PABL-FB 环境修复

> 已脱敏：不含设备序列号、账号、本机用户名/路径、截图、备份文件与个人应用数据。

## 设备基线

- 机型：Redmi K90 Ultra（`warsaw` / `M332BF`，SM8750）
- 系统：OS4.0.8.0.XHPCNXM（Android 17）
- 内核：`6.6.118-android15-8-…`（KMI `android15-6.6`）
- 引导：PABL-FB v3.0.0 伪回锁（NO_AVB，`xbmeta_a` 已启用 `VERIFICATION_DISABLED`）
- Root：SukiSU Nova（LKM）

## 症状与根因

### 1. VBH 哈希不一致

- 现象：`getprop ro.boot.vbmeta.digest` 与 PABL 日志里的 `VbhSha256`、`/proc/bootconfig` 的值不同；
  检测类 App 报 Bootloader / TEE 异常。
- 根因：整机恢复备份带回了旧 `/data/adb/boot_hash`；`Tricky Addon Enhanced`（`.TA_enhanced`）模块的
  `prop.sh` 每次开机用该文件 `resetprop ro.boot.vbmeta.digest`，覆盖 PABL bootconfig 提供的当前值。
- 修复：将 `/data/adb/boot_hash` 更新为 `/proc/bootconfig` 中的当前 `androidboot.vbmeta.digest`，
  `resetprop` 立即生效并重启复核。旧值保留备份。
- 经验：PABL FBLOG 的 `VbhSource=avb2-live-chain(xbmeta_a)` 是当前链实时计算，可信；
  遇到不一致先比对 `/proc/bootconfig` 与 `getprop`，再找覆盖属性的模块/缓存文件。

### 2. ZygiskNext 904 安装失败（UAPI 6）

- 现象：`ksud module install` 报 `KernelSU UAPI 7 or newer is required`。
- 根因：SukiSU Nova v3.0.0（35000-6）内核 UAPI=6；ZygiskNext 1.5.3-904 要求 ≥7。
- 修复：升级到 SukiSU Nova v3.0.1 (35203) 的 APK + LKM（`android15-6.6`），并更新 `ksud/ksuinit`。
- 关键点：LKM 在 `init_boot_a`，与 PABL 的 `boot_a` 无关，因此**不要**使用管理器的“直接安装/刷 boot”，
  而是离线 `ksud boot-patch -b <stock_init_boot> -m <lkm.ko> --partition init_boot` 生成镜像后写入 `init_boot_a`。
- 写入拦路点：
  - `boot_block_device` SELinux 拒绝：`ksud sepolicy patch "allow ksu boot_block_device blk_file { read write open getattr }"`
  - 块设备只读：`blockdev --setrw /dev/block/by-name/init_boot_a`
  - 写入后核对 sha256。

### 3. 检测项 Zygisk Detected / NYA_DIR / 外挂残留

- `NYA_DIR` 命中：之前启用 SukiSU Nova 内置 Zygisk（NyaZygisk 2.5）留下 `/data/system/nyazygisk`。
  关闭内置 Zygisk（`ksud zygisk off`）+ 删除残留目录解决。
- `/sdcard/.oukdtft`：历史遗留加密文件，删除即可。
- ZygiskNext 配置：匿名内存开、内置链接器开、排除策略“仅还原挂载”；
  对检测 App 的 SukiSU App Profile 设“自定义”，关闭超级用户、临时 Root、卸载模块。

### 4. 恢复备份后大量 App 闪退（抖音、企业微信等）

- 现象：
  - 抖音：`SQLiteCantOpenDatabaseException: Permission denied ... Android/data/com.ss.android.ugc.aweme/...`
  - 企业微信：`FORTIFY: fread: null FILE*`
- 根因：恢复脚本只对 `/data/data`、`/data/user_de/0` 按当前 UID 做了 `chown`；
  `/data/media/0/Android/{data,media,obb}` 仍是重装前旧 UID。重装应用获得新 UID 后无法访问自己的外部目录。
- 修复：按 `pm list packages -U` 的当前 UID 递归 `chown <uid>:<ext_data_rw_gid>` 这三个目录树下的包目录
  （本案例修正 288 个目录）。
- 特例：QQ `files/vas_ad`、美团外卖 `.../waimai/assets/promotion` 反复恢复为 root 所有 + immutable，
  是 AdGuardHome 的 `NoAdsService.sh` 每 5 秒重建的广告拦截占位目录，属于正常行为，不应强修。

## 最终验证

- 伪回锁：`green / locked / enforcing`
- `ro.boot.vbmeta.digest` == `/proc/bootconfig` == KeyMint 注入值
- `ksud 3.0.1 (uapi: 7)`、`kernelsu` LKM 已加载、管理器 v3.0.1
- ZygiskNext 1.5.3-904：`zygote_states:1`、`inject_state:1`、`modules_with_issue:0`
- 内置 Zygisk 关闭、无 `nyazygisk` 残留
- 重启后抖音、企业微信正常存活，crash buffer 无新崩溃
