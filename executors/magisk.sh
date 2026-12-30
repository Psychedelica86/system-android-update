#!/system/bin/sh

SAU_BUSYBOX="${SAU_BUSYBOX:-/system/xbin/busybox}"

sau_system_mount_state() {
    awk '$2 == "/system" {print $4; exit}' /proc/mounts
}

sau_executor_init() {
    [ "$(id -u)" = "0" ] || { sau_error "Magisk executor: root unavailable."; return 1; }

    SAU_MAGISK_VERSION="$(magisk -v 2>/dev/null)"
    if [ -z "$SAU_MAGISK_VERSION" ] || [ ! -d /data/adb/magisk ]; then
        sau_error "Magisk executor: Magisk not detected."
        return 1
    fi

    sau_log "Executor: MAGISK $SAU_MAGISK_VERSION"
    sau_log "Executor root access: OK"
    sau_log "System write path: TWRP (Android mount namespace is not trusted)"
    return 0
}
