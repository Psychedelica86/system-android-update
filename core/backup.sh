#!/system/bin/sh
BASE="${BASE:-/data/adb/sau/data}"

# sau_backup_create PLAN_FILE -> echoes backup dir
sau_backup_create() {
    [ -f "$1" ] || { sau_error "Backup: plan not found."; return 2; }
    SAU_BK_DIR="$BASE/backups/$(date '+%Y%m%d-%H%M%S')"
    mkdir -p "$SAU_BK_DIR" || return 3
    cp "$1" "$SAU_BK_DIR/plan.txt" || return 3
    while IFS='|' read -r SAU_BK_PKG SAU_BK_SRC SAU_BK_DEST SAU_BK_DV SAU_BK_SV; do
        [ -n "$SAU_BK_PKG" ] || continue
        [ -d "$SAU_BK_DEST" ] || { sau_error "Backup: dest missing: $SAU_BK_DEST"; return 4; }
        mkdir -p "$SAU_BK_DIR${SAU_BK_DEST%/*}" || return 3
        cp -R "$SAU_BK_DEST" "$SAU_BK_DIR$SAU_BK_DEST" || { sau_error "Backup: copy failed: $SAU_BK_PKG"; return 5; }
        sau_integrity_manage create "$SAU_BK_DIR$SAU_BK_DEST" "$SAU_BK_DIR$SAU_BK_DEST.manifest" || return 6
        sau_integrity_manage verify "$SAU_BK_DIR$SAU_BK_DEST" "$SAU_BK_DIR$SAU_BK_DEST.manifest" || return 6
        sau_log "Backup: $SAU_BK_PKG saved"
    done < "$1"
    echo "$SAU_BK_DIR"
}

# sau_rollback_prepare BACKUP_DIR -> verify manifests, write swapped plan
sau_rollback_prepare() {
    while IFS="|" read -r RB_P RB_S RB_D RB_DV RB_SV; do
        [ -n "$RB_P" ] || continue
        sau_integrity_manage verify "$1$RB_D" "$1$RB_D.manifest" || { sau_error "Rollback: manifest verify failed $RB_P"; return 1; }
        sau_log "Rollback: $RB_P manifest OK, restore v$RB_SV"
    done < "$1/plan.txt"
    while IFS="|" read -r RB_P RB_S RB_D RB_DV RB_SV; do [ -n "$RB_P" ] && echo "$RB_P|$RB_S|$RB_D|$RB_SV|$RB_DV"; done < "$1/plan.txt" > "$BASE/work/payload/plan.txt"
}

# sau_backup_purge [all|NAME...] -> delete backups, free user space
sau_backup_purge() {
    case "$BASE" in */sau/data) ;; *) sau_error "Purge: bad BASE $BASE"; return 1 ;; esac
    if [ $# -eq 0 ] || [ "$1" = "all" ]; then
        set -- $(ls "$BASE/backups" 2>/dev/null)
    fi
    [ $# -eq 0 ] && { echo "No backups to delete"; return 0; }
    SAU_PG_KB=0; SAU_PG_N=0
    for SAU_PG_NAME in "$@"; do
        case "$SAU_PG_NAME" in */*|.*) sau_error "Purge: bad name $SAU_PG_NAME"; return 1 ;; esac
        [ -d "$BASE/backups/$SAU_PG_NAME" ] || { sau_error "Purge: not found $SAU_PG_NAME"; return 1; }
        SAU_PG_KB=$((SAU_PG_KB + $(du -sk "$BASE/backups/$SAU_PG_NAME" | awk '{print $1}')))
        SAU_PG_N=$((SAU_PG_N + 1))
    done
    for SAU_PG_NAME in "$@"; do rm -rf "$BASE/backups/$SAU_PG_NAME" || return 1; echo "Deleted backup $SAU_PG_NAME"; done
    SAU_PG_CUR="$(grep '^backup_dir=' "$BASE/work/state.txt" 2>/dev/null | cut -d= -f2-)"
    if [ -n "$SAU_PG_CUR" ] && [ ! -d "$SAU_PG_CUR" ]; then
        SAU_PG_LAST="$(ls -dt "$BASE"/backups/*/ 2>/dev/null | head -1)"
        sau_state_set backup_dir "${SAU_PG_LAST%/}" 2>/dev/null
        echo "Rollback point: ${SAU_PG_LAST:-none}"
    fi
    echo "Deleted $SAU_PG_N backup(s), freed ${SAU_PG_KB}K"
    sau_log "Backup: purged $SAU_PG_N backup(s), freed ${SAU_PG_KB}K"
}
