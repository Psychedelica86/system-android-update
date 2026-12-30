#!/system/bin/sh
BASE="${BASE:-/data/adb/sau/data}"
SAU_STATE_FILE="$BASE/work/state.txt"

sau_state_set() {
    mkdir -p "$BASE/work" || return 1
    touch "$SAU_STATE_FILE"
    grep -v "^$1=" "$SAU_STATE_FILE" > "$SAU_STATE_FILE.tmp" 2>/dev/null
    echo "$1=$2" >> "$SAU_STATE_FILE.tmp"
    mv "$SAU_STATE_FILE.tmp" "$SAU_STATE_FILE"
}

sau_state_get() {
    [ -f "$SAU_STATE_FILE" ] || return 1
    grep "^$1=" "$SAU_STATE_FILE" | tail -1 | cut -d= -f2-
}

sau_state_phase() {
    sau_state_set phase "$1"
    sau_state_set phase_time "$(date '+%Y-%m-%d %H:%M:%S')"
    sau_log "State: phase=$1"
}
