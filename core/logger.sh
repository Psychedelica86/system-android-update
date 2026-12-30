#!/system/bin/sh

SAU_LOG_KEEP="${SAU_LOG_KEEP:-10}"
LOG_FILE="${LOG_FILE:-}"

sau_logger_init() {
    [ -n "$1" ] && LOG_FILE="$1"
    [ -n "$LOG_FILE" ] || LOG_FILE="${BASE:-/data/adb/modules/system-android-update}/logs/sau-$(date '+%Y%m%d-%H%M%S').log"

    SAU_LOG_DIR="${LOG_FILE%/*}"
    if ! mkdir -p "$SAU_LOG_DIR" 2>/dev/null || ! : >> "$LOG_FILE" 2>/dev/null; then
        echo "WARNING: cannot write log file: $LOG_FILE" >&2
        LOG_FILE=""
        return 1
    fi

    SAU_LOG_COUNT=0
    for SAU_LOG_OLD in $(ls -t "$SAU_LOG_DIR"/sau-*.log 2>/dev/null); do
        SAU_LOG_COUNT=$((SAU_LOG_COUNT + 1))
        [ "$SAU_LOG_COUNT" -gt "$SAU_LOG_KEEP" ] && rm -f "$SAU_LOG_OLD"
    done

    return 0
}

sau_log() {
    SAU_MSG="$(date '+%Y-%m-%d %H:%M:%S') | $*"
    echo "$SAU_MSG" >&2
    [ -n "$LOG_FILE" ] && echo "$SAU_MSG" >> "$LOG_FILE" 2>/dev/null
    return 0
}

sau_error() {
    SAU_MSG="$(date '+%Y-%m-%d %H:%M:%S') | ERROR: $*"
    echo "$SAU_MSG" >&2
    [ -n "$LOG_FILE" ] && echo "$SAU_MSG" >> "$LOG_FILE" 2>/dev/null
    return 0
}
