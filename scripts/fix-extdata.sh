#!/system/bin/sh
# fix-extdata.sh - 修复恢复备份后 Android/data|media|obb 应用目录属主与当前包 UID 不一致
# 用法:
#   adb shell "su -c 'sh fix-extdata.sh'"          # dry-run，只列出需要修复的包
#   adb shell "su -c 'sh fix-extdata.sh --apply'"  # 实际执行 chown -R <uid>:<ext_data_rw_gid>
#
# 说明:
# - gid 取 /data/media/0/Android/data 的组，通常为 1078(ext_data_rw)
# - 跳过系统特殊目录 Android/data/android
# - root 所有且带 immutable(i) 标志的空目录通常是广告拦截模块的占位，跳过并提示
# - 不删除任何文件，不触碰 /data/data 与分区

MODE="dry-run"
[ "$1" = "--apply" ] && MODE="apply"

PM_LIST=/data/local/tmp/uidmap.$$
trap 'rm -f "$PM_LIST"' EXIT

pm list packages -U > "$PM_LIST" || { echo "pm list failed"; exit 2; }

GID=$(stat -c %g /data/media/0/Android/data 2>/dev/null)
[ -z "$GID" ] && GID=1078
echo "MODE=$MODE GID=$GID"

uid_of() {
  awk -v p="package:$1" '$1==p { sub("uid:","",$2); print $2; exit }' "$PM_LIST"
}

is_protected_placeholder() {
  # root 所有且带 immutable 标志 -> 视为广告拦截占位
  [ "$(stat -c %u "$1" 2>/dev/null)" = "0" ] || return 1
  lsattr -d "$1" 2>/dev/null | awk '{print $1}' | grep -q 'i'
}

fixed=0
skipped=0

for base in data media obb; do
  for d in /data/media/0/Android/$base/*; do
    [ -d "$d" ] || continue
    pkg="${d##*/}"
    [ "$pkg" = "android" ] && continue
    uid=$(uid_of "$pkg")
    [ -z "$uid" ] && continue

    bad=$(find "$d" ! -user "$uid" -print -quit 2>/dev/null)
    [ -z "$bad" ] && continue

    printf 'NEED %-5s %s uid=%s first=%s\n' "$base" "$pkg" "$uid" "$bad"
    [ "$MODE" = "dry-run" ] && continue

    chown -R "$uid:$GID" "$d" 2>/dev/null

    left=$(find "$d" ! -user "$uid" -print 2>/dev/null | head -5)
    if [ -z "$left" ]; then
      echo "FIXED $pkg"
      fixed=$((fixed + 1))
    else
      echo "REMAIN $pkg:"
      for p in $left; do
        if is_protected_placeholder "$p"; then
          echo "  SKIP(adblock placeholder) $p"
          skipped=$((skipped + 1))
        else
          echo "  STILL_BAD $p"
        fi
      done
    fi
  done
done

if [ "$MODE" = "dry-run" ]; then
  echo "Dry-run finished. Re-run with --apply to chown."
else
  echo "Apply finished: fixed_pkgs=$fixed protected_placeholders=$skipped"
fi
