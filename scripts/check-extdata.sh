#!/system/bin/sh
# check-extdata.sh - 只读检查 Android/data|media|obb 下应用目录的属主是否与当前包 UID 一致
# 用法: adb shell "su -c 'sh check-extdata.sh'"
# 退出码: 0 = 无不一致; 1 = 存在不一致

PM_LIST=/data/local/tmp/uidmap.$$
trap 'rm -f "$PM_LIST"' EXIT

pm list packages -U > "$PM_LIST" || { echo "pm list failed"; exit 2; }

uid_of() {
  awk -v p="package:$1" '$1==p { sub("uid:","",$2); print $2; exit }' "$PM_LIST"
}

bad_count=0

for base in data media obb; do
  for d in /data/media/0/Android/$base/*; do
    [ -d "$d" ] || continue
    pkg="${d##*/}"
    [ "$pkg" = "android" ] && continue
    uid=$(uid_of "$pkg")
    [ -z "$uid" ] && continue
    while IFS= read -r line; do
      [ -z "$line" ] && continue
      p="${line#* }"
      owner="${line%% *}"
      printf 'BAD %-5s %s uid=%s owner=%s path=%s\n' "$base" "$pkg" "$uid" "$owner" "$p"
      bad_count=$((bad_count + 1))
    done <<EOF
$(find "$d" ! -user "$uid" -exec stat -c '%u %n' {} \; 2>/dev/null | head -20)
EOF
  done
done

echo "BAD_TOTAL=$bad_count"
[ "$bad_count" -eq 0 ]
