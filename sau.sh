#!/system/bin/sh
# SAU - System Android Update v2.4
CODE="$(cd "$(dirname "$0")" && pwd)"; BASE="${SAU_DATA:-/data/adb/sau/data}"
export BASE CODE
mkdir -p "$BASE/work" "$BASE/logs" "$BASE/backups"
for m in logger state device preflight storage integrity integrity_manager scanner installer backup bridge cleanup boot; do
    . "$CODE/core/$m.sh" || { echo "cannot load $m" >&2; exit 1; }
done
sau_logger_init "$BASE/logs/sau.log"

SAU_MODE="scan"
sau_candidate_found() {
    if [ -s "$BASE/work/selection.txt" ] && ! grep -qx "$1" "$BASE/work/selection.txt"; then echo "skip $1 (not selected)"; return 0; fi
    if [ "$SAU_MODE" = "prepare" ]; then
        sau_install_prepare "$@"
    else
        echo "$1|$2|$3|$4|$5" >> "$BASE/work/candidates.txt"
    fi
}

sau_space_check() {
    SAU_PAY_KB="$(du -sk "$BASE/work/payload" | cut -f1)"
    SAU_DEST_KB=0
    while IFS='|' read -r P S D DV SV; do
        [ -n "$P" ] && SAU_DEST_KB=$((SAU_DEST_KB + $(du -sk "$D" 2>/dev/null | cut -f1)))
    done < "$BASE/work/payload/plan.txt"
    SAU_FREE_KB="$(sau_free_kb /system)"
    SAU_NEED_KB=$((SAU_PAY_KB - SAU_DEST_KB))
    sau_log "Space: payload=${SAU_PAY_KB}K old=${SAU_DEST_KB}K free=${SAU_FREE_KB}K delta=${SAU_NEED_KB}K"
    [ "$SAU_NEED_KB" -lt $((SAU_FREE_KB - 10240)) ] || { sau_error "Not enough space in /system"; return 1; }
    sau_log "Space: OK"
}

sau_reboot_prompt() {
    printf 'Reboot to TWRP now? [y/N] '; read SAU_ANS
    [ "$SAU_ANS" = "y" ] && { sau_state_phase rebooting; reboot recovery; }
}

case "$1" in
scan)
    sau_preflight || exit 1
    sau_device_info || exit 1
    rm -f "$BASE/work/candidates.txt"
    sau_scan_run || exit $?
    sau_state_phase scanned
    echo "--- candidates ---"; cat "$BASE/work/candidates.txt" 2>/dev/null || echo none
    ;;
prepare)
    sau_preflight || exit 1
    rm -rf "$BASE/work/payload"; mkdir -p "$BASE/work/payload"
    SAU_MODE="prepare"
    sau_scan_run || { sau_state_phase failed; exit $?; }
    [ -s "$BASE/work/payload/plan.txt" ] || { echo "no candidates"; sau_state_phase idle; exit 0; }
    sau_space_check || { sau_state_phase failed; exit 1; }
    sau_state_phase prepared
    echo "--- plan ---"; cat "$BASE/work/payload/plan.txt"
    ;;
apply)
    [ -s "$BASE/work/payload/plan.txt" ] || { echo "run prepare first"; exit 2; }
    sau_space_check || exit 1
    SAU_BK="$(sau_backup_create "$BASE/work/payload/plan.txt")" || { sau_state_phase failed; exit 1; }
    sau_state_set backup_dir "$SAU_BK"
    sau_state_phase backed_up
    sau_bridge_prepare || { sau_state_phase failed; exit 1; }
    sau_state_phase bridge_ready
    sau_boot_install || { sau_state_phase failed; exit 1; }
    echo "Backup: $SAU_BK"
    sau_reboot_prompt
    ;;
rollback)
    SAU_BK="${2:-$(ls -dt "$BASE"/backups/*/ 2>/dev/null | head -1)}"
    SAU_BK="${SAU_BK%/}"
    [ -f "$SAU_BK/plan.txt" ] || { echo "backup not found: $SAU_BK"; exit 2; }
    echo "Rolling back from $SAU_BK"; cat "$SAU_BK/plan.txt"
    rm -rf "$BASE/work/payload"; mkdir -p "$BASE/work/payload"
    cp -R "$SAU_BK/system" "$BASE/work/payload/system" || exit 1
    sau_rollback_prepare "$SAU_BK" || exit 1
    sau_bridge_prepare || exit 1
    sau_boot_install || exit 1
    sau_state_set backup_dir "$SAU_BK"
    sau_state_phase rollback_ready
    sau_reboot_prompt
    ;;
verify)
    cat "$BASE/work/result.txt" 2>/dev/null || cat /cache/sau/result.txt 2>/dev/null || echo "no result"
    SAU_OK=1
    while IFS='|' read -r P S D DV SV; do
        [ -n "$P" ] || continue
        M="$(sau_installer_apk_meta "$D/base.apk")"
        if [ "$M" = "$P|$DV" ]; then echo "OK $P $M"; else echo "MISMATCH $P got $M want $P|$DV"; SAU_OK=0; fi
    done < "$BASE/work/payload/plan.txt"
    [ "$SAU_OK" = 1 ] && { sau_bridge_cleanup; sau_boot_remove; sau_state_phase done; echo "All verified. Run: sh sau.sh finalize"; }
    [ "$SAU_OK" = 1 ] || exit 1
    ;;
finalize)
    [ -s "$BASE/work/payload/plan.txt" ] || { echo "no plan, run prepare first"; exit 2; }
    sau_cleanup_run "$BASE/work/payload/plan.txt"
    SAU_RC=$?
    case "$SAU_RC" in
    0) cp "$BASE/work/payload/plan.txt" "$BASE/work/last-plan.txt"; rm -rf "$BASE/work/payload" "$BASE/work/selection.txt"; sau_state_phase idle; echo Done ;;
    3) sau_state_phase finalize_pending; exit 3 ;;
    *) sau_state_phase finalize_failed; exit 1 ;;
    esac
    ;;
boot-verify)
    if ! sau_boot_try; then sau_boot_remove; sau_state_phase verify_failed; echo "verify failed after 3 tries"; exit 1; fi
    if sh "$0" verify; then echo "boot verify OK, run: sh sau.sh finalize"; else sau_state_phase verify_pending; echo "boot verify not ready"; exit 1; fi
    ;;
finish)
    sh "$0" verify && sh "$0" finalize
    ;;
status)
    sau_device_info
    cat "$BASE/work/state.txt" 2>/dev/null; if [ -s "$BASE/work/payload/plan.txt" ]; then echo "--- plan ---"; cat "$BASE/work/payload/plan.txt"; else echo "--- last plan ---"; cat "$BASE/work/last-plan.txt" 2>/dev/null; fi
    df -h /system /data | tail -2
    ;;
purge-backups) shift; sau_backup_purge "$@" ;;
clean)
    sau_bridge_cleanup; sau_boot_remove; rm -rf "$BASE/work/payload" "$BASE/work/candidates.txt" "$BASE/work/selection.txt"; sau_state_phase idle; echo cleaned
    ;;
*)
    echo "SAU v2.4 usage: sh sau.sh scan|prepare|apply|finish|verify|finalize|rollback [backup]|status|clean|purge-backups [all|NAME...]"; exit 2
    ;;
esac
