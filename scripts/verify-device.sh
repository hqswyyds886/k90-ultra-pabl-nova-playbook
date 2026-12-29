#!/system/bin/sh
# verify-device.sh - 只读体检：伪回锁属性、VBH 一致性、Root、Zygisk、残留项
# 用法: adb shell "su -c 'sh verify-device.sh'"

PASS=0; WARN=0
p() { echo "PASS  $*"; PASS=$((PASS+1)); }
w() { echo "WARN  $*"; WARN=$((WARN+1)); }
v() { getprop "$1" 2>/dev/null | tr -d '\r'; }

echo "== Boot / 伪回锁 / VBH =="
BC=$(v sys.boot_completed); [ "$BC" = "1" ] && p "sys.boot_completed=1" || w "sys.boot_completed=$BC"
VBS=$(v ro.boot.verifiedbootstate); [ "$VBS" = "green" ] && p "verifiedbootstate=green" || w "verifiedbootstate=$VBS"
FL=$(v ro.boot.flash.locked); [ "$FL" = "1" ] && p "flash.locked=1" || w "flash.locked=$FL"
DS=$(v ro.boot.vbmeta.device_state); [ "$DS" = "locked" ] && p "vbmeta.device_state=locked" || w "vbmeta.device_state=$DS"
VM=$(v ro.boot.veritymode); [ "$VM" = "enforcing" ] && p "veritymode=enforcing" || w "veritymode=$VM"

DIG=$(v ro.boot.vbmeta.digest)
BCD=$(grep -E '^androidboot\.vbmeta\.digest' /proc/bootconfig 2>/dev/null | sed 's/.*= *"//;s/".*//')
SZ=$(v ro.boot.vbmeta.size)
ALG=$(v ro.boot.vbmeta.hash_alg)
echo "      digest=$DIG"
echo "      bootconfig=$BCD"
echo "      size=$SZ alg=$ALG"
[ -n "$DIG" ] && [ "$DIG" = "$BCD" ] && p "VBH 一致" || w "VBH 不一致或缺失（检查 /data/adb/boot_hash 等模块覆盖）"
[ -n "$SZ" ] && [ "$SZ" -gt 0 ] 2>/dev/null && p "vbmeta.size=$SZ" || w "vbmeta.size=$SZ"
[ "$ALG" = "sha256" ] || [ "$ALG" = "sha512" ] && p "hash_alg=$ALG" || w "hash_alg=$ALG"

echo "== Root =="
KSUD=/data/adb/ksu/bin/ksud
if [ -x "$KSUD" ]; then
  VER=$($KSUD --version 2>/dev/null | tr -d '\r')
  echo "      $VER"
  echo "$VER" | grep -q 'uapi: 7' && p "ksud UAPI 7" || w "ksud 不是 UAPI 7（ZygiskNext 904 需要 >=7）"
else
  w "缺少 $KSUD"
fi
grep -q '^kernelsu ' /proc/modules 2>/dev/null && p "kernelsu 模块已加载" || w "kernelsu 未加载"

echo "== Zygisk =="
ZP=/data/adb/modules/zygisksu/module.prop
if [ -f "$ZP" ]; then
  grep -E '^(version|versionCode)=' "$ZP" | sed 's/^/      /'
  grep -q '904' "$ZP" && p "ZygiskNext 904" || w "ZygiskNext 不是 904"
else
  w "未安装 zygisksu 模块"
fi
ZN=/data/adb/ksu/bin/znctl
if [ -x "$ZN" ]; then
  ST=$($ZN status 2>/dev/null)
  echo "$ST" | grep -q 'inject_state:1' && p "ZygiskNext inject_state:1" || w "ZygiskNext 未注入"
  echo "$ST" | grep -q 'modules_with_issue:0' && p "ZygiskNext modules_with_issue:0" || w "ZygiskNext 有模块加载问题"
  echo "$ST" | grep -q 'memory_type:1' && p "匿名内存开启" || w "匿名内存未开启"
  echo "$ST" | grep -q 'linker:1' && p "内置链接器开启" || w "链接器未开启"
  echo "$ST" | grep -q 'enforce_denylist:2' && p "仅还原挂载策略" || w "排除策略不是 just_umount"
fi
if [ -x "$KSUD" ]; then
  $KSUD zygisk info 2>/dev/null | grep -q 'zygisksu' && p "当前 Zygisk 实现为 ZygiskNext" || w "当前未识别到 ZygiskNext 提供者"
fi
[ -e /data/system/nyazygisk ] && w "存在内置 Zygisk 残留 /data/system/nyazygisk" || p "无 /data/system/nyazygisk 残留"
[ -e /sdcard/.oukdtft ] && w "存在 /sdcard/.oukdtft 残留" || p "无 /sdcard/.oukdtft 残留"

echo "== 模块 =="
ls /data/adb/modules_update 2>/dev/null | grep -q . && w "modules_update 非空（需重启完成安装）" || p "modules_update 无残留"

echo "== Crash =="
CR=$(logcat -b crash -d -t 80 2>/dev/null | grep -acE 'FATAL EXCEPTION|Fatal signal')
[ "$CR" = "0" ] && p "crash buffer 无最近崩溃" || w "crash buffer 有 $CR 条最近崩溃（需看是否旧日志）"

echo
echo "SUMMARY: PASS=$PASS WARN=$WARN"
[ "$WARN" -eq 0 ]
