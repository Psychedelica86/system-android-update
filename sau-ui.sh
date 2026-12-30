#!/data/data/com.termux/files/usr/bin/bash
# SAU Termux UI
BASE="/data/adb/sau/data"; MOD="/data/adb/modules/system-android-update"
sau() { su -c "sh $MOD/sau.sh $1"; }
sau_cat() { su -c "cat $1 2>/dev/null"; }

status_line() {
    PH="$(sau_cat $BASE/work/state.txt | grep '^phase=' | cut -d= -f2)"
    N="$(sau_cat $BASE/work/payload/plan.txt | grep -c .)"
    echo "SAU | phase: ${PH:-unknown} | plan packages: ${N:-0}"
}

confirm() {
    printf '%s [y/N] ' "$1"; read -r A
    [ "$A" = "y" ] || [ "$A" = "Y" ]
}

select_packages() {
    CAND="$(sau_cat $BASE/work/candidates.txt)"
    [ -n "$CAND" ] || { echo "No candidates. Run scan first."; return; }
    echo "$CAND" | awk -F'|' '{printf "%d) %s %s -> %s\n", NR, $1, $5, $4}'
    printf 'Numbers to include (e.g. 1 3), or press Enter to select ALL packages: '; read -r SEL
    if [ -z "$SEL" ]; then
        su -c "rm -f $BASE/work/selection.txt"; echo "All packages selected"
    else
        echo "$CAND" | awk -F'|' -v s=" $SEL " '{if (index(s, " " NR " ")) print $1}' > /data/data/com.termux/files/home/.sau-selection.tmp
        su -c "cp /data/data/com.termux/files/home/.sau-selection.tmp $BASE/work/selection.txt"
        echo "Selected:"; cat /data/data/com.termux/files/home/.sau-selection.tmp
    fi
}

backups_menu() {
    NAMES="$(su -c "ls $BASE/backups 2>/dev/null")"
    [ -n "$NAMES" ] || { echo "No backups."; return; }
    echo "Backups:"
    I=0
    for N in $NAMES; do
        I=$((I+1))
        SZ="$(su -c "du -sh $BASE/backups/$N" | cut -f1)"
        PK="$(sau_cat $BASE/backups/$N/plan.txt | awk -F'|' '{printf "%s %s->%s; ", $1, $5, $4}')"
        echo "$I) $N  $SZ  $PK"
    done
    echo "Numbers to delete (e.g. 1 3)"
    echo "Press Enter to delete ALL backups"
    printf 'q = back: '; read -r SEL
    [ "$SEL" = "q" ] && return
    if [ -z "$SEL" ]; then
        confirm "Delete ALL backups? Rollback will be impossible." && sau "purge-backups all"
    else
        DEL=""; I=0
        for N in $NAMES; do I=$((I+1)); case " $SEL " in *" $I "*) DEL="$DEL $N" ;; esac; done
        [ -n "$DEL" ] || { echo "Nothing selected"; return; }
        confirm "Delete backup(s):$DEL ?" && sau "purge-backups$DEL"
    fi
}

while true; do
    echo; status_line
    echo "1) Scan  2) Select packages  3) Prepare  4) Apply (TWRP)"
    echo "5) Finish (verify+finalize)  6) Status  7) Rollback  8) Backups  0) Exit"
    printf '> '; read -r M
    case "$M" in
    1) sau scan ;;
    2) select_packages ;;
    3) sau prepare ;;
    4) sau_cat $BASE/work/payload/plan.txt; confirm "Apply and reboot to TWRP?" && sau apply ;;
    5) confirm "Verify and remove /data updates?" && sau finish ;;
    6) sau status ;;
    7) confirm "Rollback to latest backup?" && sau rollback ;;
    8) backups_menu ;;
    0) exit 0 ;;
    *) echo "?" ;;
    esac
done
