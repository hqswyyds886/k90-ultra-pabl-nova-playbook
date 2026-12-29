#!/system/bin/sh
# fix-vbh-boot-hash.sh - 将 /data/adb/boot_hash 对齐到 PABL 当前 bootconfig 的 vbmeta digest
# 用法: adb shell "su -c 'sh fix-vbh-boot-hash.sh'"           # 打印
#       adb shell "su -c 'sh fix-vbh-boot-hash.sh --apply'"   # 备份旧值并写入，立即 resetprop
# 适用: 恢复 /data 备份后旧 boot_hash 被模块写回 ro.boot.vbmeta.digest 的场景

MODE="dry-run"
[ "$1" = "--apply" ] && MODE="apply"

BC=$(grep -E '^androidboot\.vbmeta\.digest' /proc/bootconfig 2>/dev/null | sed 's/.*= *"//;s/".*//')
CUR=$(getprop ro.boot.vbmeta.digest 2>/dev/null)
echo "bootconfig digest : $BC"
echo "current property  : $CUR"

if ! echo "$BC" | grep -qE '^[0-9a-f]{64}$|^[0-9a-f]{128}$'; then
  echo "ERROR: /proc/bootconfig 中没有合法 digest，拒绝修改"
  exit 1
fi

if [ "$CUR" = "$BC" ]; then
  echo "OK: 已经一致，无需修改"
  exit 0
fi

[ "$MODE" = "dry-run" ] && { echo "DRY-RUN: 将把 $BC 写入 /data/adb/boot_hash 并 resetprop"; exit 0; }

[ -f /data/adb/boot_hash ] && cp -a /data/adb/boot_hash /data/adb/boot_hash.bak.$(date +%s)
echo "$BC" > /data/adb/boot_hash
chmod 644 /data/adb/boot_hash
resetprop -n ro.boot.vbmeta.digest "$BC" 2>/dev/null || /data/adb/ksu/bin/resetprop -n ro.boot.vbmeta.digest "$BC"

echo "now: $(getprop ro.boot.vbmeta.digest)"
echo "done. 重启后再确认 getprop 与 /proc/bootconfig 一致。"
