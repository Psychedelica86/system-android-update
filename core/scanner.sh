#!/system/bin/sh

BASE="${BASE:-/data/adb/sau/data}"

sau_scan_is_blacklisted() {
    [ -r "$CODE/profiles/blacklist.conf" ] || return 2
    grep -Fqx "$1" "$CODE/profiles/blacklist.conf"
}

sau_scan_version_for() {
    awk -v target="$2" '
        /codePath=/ { active = index($0, target) > 0 }
        active && /versionCode=/ {
            for (i=1; i<=NF; i++) if ($i ~ /^versionCode=/) {
                sub(/^versionCode=/, "", $i); print $i; exit
            }
        }' "$1"
}

sau_scan_codepath() {
    sed -n "s|^[[:space:]]*codePath=\\($1[^[:space:]]*\\).*|\\1|p" "$2" | head -1
}

sau_scan_package() {
    SAU_PKG="$1"
    [ -n "$SAU_PKG" ] || { sau_error "Scanner: empty package name."; return 2; }

    sau_scan_is_blacklisted "$SAU_PKG"
    case $? in
        0) sau_log "Scanner: SKIP $SAU_PKG - blacklisted."; return 0 ;;
        1) ;;
        *) sau_error "Scanner: blacklist read failed."; return 2 ;;
    esac

    SAU_DUMP="$BASE/work/scanner-$$.dump"
    dumpsys package "$SAU_PKG" > "$SAU_DUMP" 2>/dev/null
    [ -s "$SAU_DUMP" ] || { rm -f "$SAU_DUMP"; sau_log "Scanner: SKIP $SAU_PKG - not found."; return 0; }

    SAU_DATA_PATH="$(sau_scan_codepath '/data/app/' "$SAU_DUMP")"
    SAU_SYSTEM_PATH="$(sau_scan_codepath '/system/app/' "$SAU_DUMP")"
    [ -n "$SAU_SYSTEM_PATH" ] || SAU_SYSTEM_PATH="$(sau_scan_codepath '/system/priv-app/' "$SAU_DUMP")"

    if [ -z "$SAU_DATA_PATH" ] || [ -z "$SAU_SYSTEM_PATH" ] || ! grep -q 'UPDATED_SYSTEM_APP' "$SAU_DUMP"; then
        rm -f "$SAU_DUMP"
        sau_log "Scanner: SKIP $SAU_PKG - no confirmed system update."
        return 0
    fi

    SAU_DATA_VER="$(sau_scan_version_for "$SAU_DUMP" "$SAU_DATA_PATH")"
    SAU_SYSTEM_VER="$(sau_scan_version_for "$SAU_DUMP" "$SAU_SYSTEM_PATH")"
    rm -f "$SAU_DUMP"

    case "$SAU_DATA_VER:$SAU_SYSTEM_VER" in
        *[!0-9:]*|:*|*:) sau_error "Scanner: invalid version data for $SAU_PKG."; return 2 ;;
    esac

    [ "$SAU_DATA_VER" -gt "$SAU_SYSTEM_VER" ] || { sau_log "Scanner: SKIP $SAU_PKG - data version not newer."; return 0; }

    SAU_SCAN_CANDIDATES=$((SAU_SCAN_CANDIDATES + 1))
    sau_log "Scanner: CANDIDATE $SAU_PKG $SAU_SYSTEM_VER -> $SAU_DATA_VER"
    sau_log "  Source: $SAU_DATA_PATH"
    sau_log "  Destination: $SAU_SYSTEM_PATH"

    command -v sau_candidate_found >/dev/null 2>&1 || { sau_error "Scanner: candidate handler unavailable."; return 2; }
    sau_candidate_found "$SAU_PKG" "$SAU_DATA_PATH" "$SAU_SYSTEM_PATH" "$SAU_DATA_VER" "$SAU_SYSTEM_VER" || { sau_error "Scanner: candidate handoff failed for $SAU_PKG."; return 2; }
    return 0
}

sau_scan_run() {
    sau_log "===== SCANNER START ====="
    SAU_SCAN_TOTAL=0; SAU_SCAN_ERRORS=0; SAU_SCAN_CANDIDATES=0

    SAU_PACKAGES="$(pm list packages -s 2>/dev/null | sed 's/^package://')"
    [ -n "$SAU_PACKAGES" ] || { sau_error "Scanner: failed to retrieve system package list."; return 2; }

    for SAU_PKG in $SAU_PACKAGES; do
        SAU_SCAN_TOTAL=$((SAU_SCAN_TOTAL + 1))
        sau_scan_package "$SAU_PKG" || SAU_SCAN_ERRORS=$((SAU_SCAN_ERRORS + 1))
    done

    rm -f "$BASE/work/scanner-$$.dump"
    sau_log "Scanner: checked=$SAU_SCAN_TOTAL errors=$SAU_SCAN_ERRORS candidates=$SAU_SCAN_CANDIDATES"
    sau_log "===== SCANNER FINISHED ====="
    [ "$SAU_SCAN_ERRORS" -eq 0 ] || return 3
    return 0
}
