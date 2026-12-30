#!/system/bin/sh
BASE="${BASE:-/data/adb/sau/data}"

sau_bridge_prepare() {
    SAU_PLAN="$BASE/work/payload/plan.txt"
    [ -s "$SAU_PLAN" ] || { sau_error "Bridge: plan empty."; return 2; }
    mkdir -p /cache/sau /cache/recovery || return 3
    cp "$SAU_PLAN" /cache/sau/plan.txt || return 3
    echo "BASE=$BASE" > /cache/sau/apply.sh
    cat >> /cache/sau/apply.sh <<'APPLY'
#!/sbin/sh
LOG=/cache/sau/apply.log
exec >>"$LOG" 2>&1
echo "=== SAU apply $(date) ==="
fail() { echo "FAIL: $1"; echo "failed|$1" > /cache/sau/result.txt; sync; exit 1; }
[ -f "$BASE/work/payload/plan.txt" ] || fail "payload not accessible, data not decrypted"
mount /system 2>/dev/null
mount -o rw,remount /system 2>/dev/null || mount -o rw /system
grep ' /system ' /proc/mounts | grep -q 'rw' || fail "system not RW"
while IFS='|' read -r PKG SRC DEST DV SV; do
    [ -n "$PKG" ] || continue
    PAY="$BASE/work/payload$DEST"
    [ -f "$PAY/base.apk" ] || fail "payload missing $PKG"
    [ -d "$DEST" ] || fail "dest missing $DEST"
    rm -rf "$DEST.sau-old"
    mv "$DEST" "$DEST.sau-old" || fail "cannot move old $PKG"
    if ! cp -R "$PAY" "$DEST"; then
        rm -rf "$DEST"; mv "$DEST.sau-old" "$DEST"; fail "copy failed $PKG, rolled back"
    fi
    chown -R 0:0 "$DEST"
    find "$DEST" -type d -exec chmod 755 {} \;
    find "$DEST" -type f -name '*.apk' -exec chmod 644 {} \;
    find "$DEST" -type f -name '*.so' -exec chmod 755 {} \;
    chcon -R u:object_r:system_file:s0 "$DEST" 2>/dev/null
    [ -f "$DEST/base.apk" ] || { rm -rf "$DEST"; mv "$DEST.sau-old" "$DEST"; fail "verify failed $PKG, rolled back"; }
    rm -rf "$DEST.sau-old"
    echo "OK $PKG -> $DEST"
done < /cache/sau/plan.txt
echo "success|$(date '+%Y-%m-%d %H:%M:%S')" > /cache/sau/result.txt
cp /cache/sau/result.txt "$BASE/work/result.txt" 2>/dev/null
cp "$LOG" "$BASE/logs/apply.log" 2>/dev/null
sync
echo "=== SAU apply done, rebooting ==="
reboot
APPLY
    chmod 755 /cache/sau/apply.sh
    printf 'print SAU: applying system updates\ncmd sh /cache/sau/apply.sh\n' > /cache/recovery/openrecoveryscript
    sau_log "Bridge: apply.sh and OpenRecoveryScript ready"
    return 0
}

sau_bridge_cleanup() {
    rm -rf /cache/sau /cache/recovery/openrecoveryscript
    sau_log "Bridge: cleaned"
}
