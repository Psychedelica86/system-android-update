#!/system/bin/sh
# SAU boot trigger: verify after TWRP apply, max 3 tries
SAU_BOOT_SCRIPT="/data/adb/service.d/sau-verify.sh"

sau_boot_install() {
    [ -d /data/adb/service.d ] || { sau_error "Boot: service.d not found"; return 1; }
    sau_state_set boot_tries 0
    cat > "$SAU_BOOT_SCRIPT" <<BOOT
#!/system/bin/sh
BASE="$BASE"
CODE="$CODE"
while [ "\$(getprop sys.boot_completed)" != "1" ]; do sleep 5; done
while ! pm path android >/dev/null 2>&1; do sleep 5; done
sleep 10
sh "\$CODE/sau.sh" boot-verify >> "\$BASE/logs/boot.log" 2>&1
BOOT
    chmod 755 "$SAU_BOOT_SCRIPT" || return 1
    sau_log "Boot: trigger installed"
}

sau_boot_remove() {
    rm -f "$SAU_BOOT_SCRIPT"
    sau_log "Boot: trigger removed"
}

sau_boot_try() {
    SAU_BT="$(sau_state_get boot_tries)"; SAU_BT="${SAU_BT:-0}"
    SAU_BT=$((SAU_BT + 1))
    sau_state_set boot_tries "$SAU_BT"
    sau_log "Boot: verify try $SAU_BT/3"
    [ "$SAU_BT" -le 3 ]
}
