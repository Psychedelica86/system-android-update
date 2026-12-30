#!/system/bin/sh

SAU_STORAGE_BUSYBOX="${SAU_BUSYBOX:-/system/xbin/busybox}"
SAU_MIN_PEAK_FREE_KB="${SAU_MIN_PEAK_FREE_KB:-307200}"
SAU_MIN_FINAL_FREE_KB="${SAU_MIN_FINAL_FREE_KB:-409600}"
SAU_MIN_DATA_RESERVE_KB="${SAU_MIN_DATA_RESERVE_KB:-512000}"

sau_free_kb() { "$SAU_STORAGE_BUSYBOX" df -k "$1" | awk 'END {print $(NF-2)}'; }
sau_free_inodes() { "$SAU_STORAGE_BUSYBOX" stat -f "$1" | awk '/Inodes:/ {for(i=1;i<=NF;i++) if($i=="Free:") {print $(i+1); exit}}'; }
sau_tree_kb() { "$SAU_STORAGE_BUSYBOX" du -sk "$1" | awk 'NR==1 {print $1}'; }
sau_count() { "$SAU_STORAGE_BUSYBOX" find "$1" -type "$2" | wc -l | awk '{print $1}'; }
sau_is_num() { case "$1" in ''|*[!0-9]*) return 1;; *) return 0;; esac; }

sau_storage_analyze() {
    SAU_OLD_DIR="$1"; SAU_NEW_DIR="$2"
    [ -d "$SAU_OLD_DIR" ] && [ -d "$SAU_NEW_DIR" ] || { sau_error "Storage: source directory missing."; return 1; }

    SAU_FREE_KB="$(sau_free_kb /system)"
    SAU_FREE_INODES="$(sau_free_inodes /system)"
    SAU_OLD_KB="$(sau_tree_kb "$SAU_OLD_DIR")"
    SAU_NEW_KB="$(sau_tree_kb "$SAU_NEW_DIR")"
    SAU_OLD_FILES="$(sau_count "$SAU_OLD_DIR" f)"
    SAU_OLD_DIRS="$(sau_count "$SAU_OLD_DIR" d)"
    SAU_NEW_FILES="$(sau_count "$SAU_NEW_DIR" f)"
    SAU_NEW_DIRS="$(sau_count "$SAU_NEW_DIR" d)"

    for SAU_N in "$SAU_FREE_KB" "$SAU_FREE_INODES" "$SAU_OLD_KB" "$SAU_NEW_KB"; do
        sau_is_num "$SAU_N" || { sau_error "Storage: invalid filesystem statistics."; return 1; }
    done

    SAU_CONFLICT=0
    "$SAU_STORAGE_BUSYBOX" find "$SAU_NEW_DIR" -type f | while IFS= read -r SAU_FILE; do
        SAU_REL="${SAU_FILE#"$SAU_NEW_DIR"/}"
        [ -d "$SAU_OLD_DIR/$SAU_REL" ] && echo "CONFLICT file-vs-dir: $SAU_REL"
    done > "$BASE/work/.conflicts"
    "$SAU_STORAGE_BUSYBOX" find "$SAU_NEW_DIR" -type d | while IFS= read -r SAU_DIR; do
        [ "$SAU_DIR" = "$SAU_NEW_DIR" ] && continue
        SAU_REL="${SAU_DIR#"$SAU_NEW_DIR"/}"
        [ -f "$SAU_OLD_DIR/$SAU_REL" ] && echo "CONFLICT dir-vs-file: $SAU_REL"
    done >> "$BASE/work/.conflicts"
    if [ -s "$BASE/work/.conflicts" ]; then
        cat "$BASE/work/.conflicts" | while IFS= read -r SAU_LINE; do sau_error "$SAU_LINE"; done
        rm -f "$BASE/work/.conflicts"
        return 3
    fi
    rm -f "$BASE/work/.conflicts"

    SAU_PEAK_FREE_KB=$((SAU_FREE_KB - SAU_NEW_KB))
    SAU_FINAL_FREE_KB=$((SAU_FREE_KB + SAU_OLD_KB - SAU_NEW_KB))
    SAU_REQUIRED_INODES=$((SAU_NEW_FILES + SAU_NEW_DIRS))

    sau_log "Storage: old=${SAU_OLD_KB}KiB/${SAU_OLD_FILES}f new=${SAU_NEW_KB}KiB/${SAU_NEW_FILES}f"
    sau_log "Storage: free=${SAU_FREE_KB}KiB peak=${SAU_PEAK_FREE_KB}KiB final=${SAU_FINAL_FREE_KB}KiB"
    sau_log "Storage: free inodes=$SAU_FREE_INODES required=$SAU_REQUIRED_INODES"

    [ "$SAU_PEAK_FREE_KB" -ge "$SAU_MIN_PEAK_FREE_KB" ] || { sau_error "Peak reserve below 300 MiB."; return 2; }
    [ "$SAU_FINAL_FREE_KB" -ge "$SAU_MIN_FINAL_FREE_KB" ] || { sau_error "Final free space below 400 MiB."; return 2; }
    [ "$SAU_FREE_INODES" -ge "$SAU_REQUIRED_INODES" ] || { sau_error "Insufficient free inodes at peak."; return 2; }

    sau_log "Storage check PASSED"
    return 0
}

sau_storage_check_data_backup() {
    [ -d "$1" ] || { sau_error "Data backup check: source missing."; return 1; }
    SAU_DATA_FREE_KB="$(sau_free_kb /data)"
    SAU_DATA_FREE_INODES="$(sau_free_inodes /data)"
    SAU_BACKUP_KB="$(sau_tree_kb "$1")"
    SAU_BACKUP_INODES=$(( $(sau_count "$1" f) + $(sau_count "$1" d) ))

    sau_is_num "$SAU_DATA_FREE_KB" && sau_is_num "$SAU_BACKUP_KB" || { sau_error "Data backup check: invalid statistics."; return 1; }

    sau_log "Data backup: size=${SAU_BACKUP_KB}KiB free=${SAU_DATA_FREE_KB}KiB reserve=${SAU_MIN_DATA_RESERVE_KB}KiB"
    [ "$SAU_DATA_FREE_KB" -ge $((SAU_BACKUP_KB + SAU_MIN_DATA_RESERVE_KB)) ] || { sau_error "Insufficient /data space for backup plus reserve."; return 2; }
    [ "$SAU_DATA_FREE_INODES" -ge "$SAU_BACKUP_INODES" ] || { sau_error "Insufficient /data inodes for backup."; return 2; }

    sau_log "Data backup capacity check PASSED"
    return 0
}
