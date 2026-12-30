#!/system/bin/sh

SAU_BUSYBOX="${SAU_BUSYBOX:-/system/xbin/busybox}"
SAU_MIN_BATTERY="${SAU_MIN_BATTERY:-30}"

sau_preflight() {
    sau_log "Starting preflight checks."

    [ "$(id -u)" = "0" ] || { sau_error "Root access unavailable."; return 1; }
    sau_log "Root access: OK"

    [ -x "$SAU_BUSYBOX" ] || { sau_error "BusyBox unavailable: $SAU_BUSYBOX"; return 1; }
    sau_log "BusyBox: OK"

    for SAU_DIR in "$BASE" "$CODE/core" "$CODE/executors" "$CODE/profiles" "$BASE/backups" "$BASE/logs" "$BASE/work"; do
        [ -d "$SAU_DIR" ] || { sau_error "Missing directory: $SAU_DIR"; return 1; }
    done
    sau_log "Directory structure: OK"

    [ -r "$CODE/profiles/blacklist.conf" ] || { sau_error "Blacklist unreadable."; return 1; }
    sau_log "Blacklist: OK"

    for SAU_CMD in pm dumpsys reboot; do
        command -v "$SAU_CMD" >/dev/null 2>&1 || { sau_error "Required command missing: $SAU_CMD"; return 1; }
    done
    sau_log "Dependencies: OK"

    SAU_BATTERY="$(cat /sys/class/power_supply/battery/capacity 2>/dev/null)"
    case "$SAU_BATTERY" in
        ''|*[!0-9]*) sau_log "Battery: unknown, skipping check" ;;
        *)
            sau_log "Battery: $SAU_BATTERY%"
            [ "$SAU_BATTERY" -ge "$SAU_MIN_BATTERY" ] || { sau_error "Battery below $SAU_MIN_BATTERY%, charge before update."; return 1; }
            ;;
    esac

    SAU_RECOVERY="$(find /dev/block -name recovery 2>/dev/null | head -1)"; if [ -n "$SAU_RECOVERY" ]; then
        sau_log "Recovery partition: $SAU_RECOVERY"
    else
        sau_log "Recovery partition: not found by name, Bridge will verify"
    fi

    SAU_SYSTEM_OPTS="$(awk '$2 == "/system" {print $4; exit}' /proc/mounts)"
    sau_log "System mount options: ${SAU_SYSTEM_OPTS:-unknown} (write happens in TWRP)"

    sau_log "Preflight checks: PASSED"
    return 0
}
