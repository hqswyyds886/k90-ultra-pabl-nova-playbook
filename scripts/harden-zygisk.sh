#!/system/bin/sh
# harden-zygisk.sh - 关闭 SukiSU Nova 内置 Zygisk，统一配置 ZygiskNext（904）并清理残留
# 用法: adb shell "su -c 'sh harden-zygisk.sh'"
# 幂等、只改配置与删除已知残留目录，不触碰分区。

KSUD=/data/adb/ksu/bin/ksud
ZNCTL=/data/adb/ksu/bin/znctl

if [ ! -x "$KSUD" ]; then
  echo "ERROR: 缺少 $KSUD"
  exit 1
fi

echo "== 1) 关闭内置 Zygisk =="
$KSUD zygisk off 2>&1 | tail -2
$KSUD zygisk status 2>&1

echo "== 2) 清理内置 Zygisk 残留目录（Maple/春秋 NYA_DIR 检测点） =="
rm -rf /data/system/nyazygisk
[ -e /data/system/nyazygisk ] && echo "WARN: 仍存在 /data/system/nyazygisk" || echo "OK: 无 /data/system/nyazygisk"

echo "== 3) 常见外挂/隐藏工具残留 =="
[ -e /sdcard/.oukdtft ] && rm -f /sdcard/.oukdtft
[ -e /sdcard/.oukdtft ] && echo "WARN: 仍存在 /sdcard/.oukdtft" || echo "OK: 无 /sdcard/.oukdtft"

echo "== 4) 配置 ZygiskNext =="
if [ -x "$ZNCTL" ]; then
  "$ZNCTL" memory-type anonymous 2>&1 | tail -2
  "$ZNCTL" linker builtin 2>&1 | tail -2
  "$ZNCTL" enforce-denylist just_umount 2>&1 | tail -2
  echo "--- status ---"
  "$ZNCTL" status 2>&1 | grep -E 'version|zygote_states|inject_state|root_status|memory_type|linker|enforce_denylist|modules_with_issue'
else
  echo "WARN: 未找到 znctl（ZygiskNext 未安装？）"
fi

echo "done. 建议重启后运行 verify-device.sh 复核。"
