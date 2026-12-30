#!/system/bin/sh
# SAU cleanup: remove /data update only after system copy verified

sau_cleanup_check_system() {
    # $1 pkg $2 dest dir $3 expected versionCode
    SAU_CL_META="$(sau_installer_apk_meta "$2/base.apk")"
    [ "$SAU_CL_META" = "$1|$3" ] || { sau_error "Cleanup: $1 system APK meta $SAU_CL_META want $1|$3"; return 1; }
    SAU_CL_SYSVER="$(sau_scan_version_for "$SAU_CL_DUMP" "$2")"
    [ "$SAU_CL_SYSVER" = "$3" ] || { sau_error "Cleanup: $1 system version $SAU_CL_SYSVER want $3"; return 1; }
    sau_log "Cleanup: $1 system copy verified v$3"
    return 0
}

sau_cleanup_run() {
    SAU_CL_PLAN="$1"
    [ -s "$SAU_CL_PLAN" ] || { sau_error "Cleanup: plan not found"; return 1; }
    SAU_CL_RC=0
    while IFS='|' read -r P S D DV SV; do
        [ -n "$P" ] || continue
        [ "$SAU_CL_RC" = 1 ] && { sau_error "Cleanup: stopping on failure"; break; }
        SAU_CL_DUMP="$BASE/work/cleanup-$$.dump"
        dumpsys package "$P" > "$SAU_CL_DUMP" 2>/dev/null
        [ -s "$SAU_CL_DUMP" ] || { sau_error "Cleanup: $P not found"; SAU_CL_RC=1; continue; }
        SAU_CL_DATA="$(sau_scan_codepath '/data/app/' "$SAU_CL_DUMP")"
        if [ -z "$SAU_CL_DATA" ]; then
            sau_cleanup_check_system "$P" "$D" "$DV" && sau_log "Cleanup: $P already clean" || SAU_CL_RC=1
            rm -f "$SAU_CL_DUMP"; continue
        fi
        if ! sau_cleanup_check_system "$P" "$D" "$DV"; then
            sau_error "Cleanup: $P NOT removed, checks failed"
            rm -f "$SAU_CL_DUMP"; SAU_CL_RC=1; continue
        fi
        echo "Removing /data update for $P"
        SAU_CL_R="$(pm uninstall "$P" 2>&1)"; echo "$SAU_CL_R"
        case "$SAU_CL_R" in
        Success)
            dumpsys package "$P" > "$SAU_CL_DUMP" 2>/dev/null
            if [ -n "$(sau_scan_codepath '/data/app/' "$SAU_CL_DUMP")" ]; then
                sau_error "Cleanup: $P still in /data after uninstall"; SAU_CL_RC=1
            else
                sau_cleanup_check_system "$P" "$D" "$DV" || SAU_CL_RC=1
                sau_log "Cleanup: $P done"
            fi ;;
        *DEVICE_POLICY*)
            echo "Device admin blocks removal, stripping $P from device_policies.xml"
            cp /data/system/device_policies.xml "$BASE/work/device_policies.xml.bak"
            awk -v p="$P/" '/<admin /{skip=(index($0,p)>0)} !skip{print} /<\/admin>/{skip=0}' /data/system/device_policies.xml > /data/system/device_policies.xml.new
            cat /data/system/device_policies.xml.new > /data/system/device_policies.xml
            rm -f /data/system/device_policies.xml.new
            chmod 600 /data/system/device_policies.xml; chown system:system /data/system/device_policies.xml
            restorecon /data/system/device_policies.xml 2>/dev/null
            echo "Reboot, then run: sh sau.sh finalize"
            [ "$SAU_CL_RC" = 0 ] && SAU_CL_RC=3 ;;
        *) sau_error "Cleanup: $P uninstall failed: $SAU_CL_R"; SAU_CL_RC=1 ;;
        esac
        rm -f "$SAU_CL_DUMP"
    done < "$SAU_CL_PLAN"
    return $SAU_CL_RC
}
