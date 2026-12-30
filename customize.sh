#!/system/bin/sh
ui_print "- SAU: System Android Update"
ui_print "- Needs: Magisk root + TWRP + Termux (+ Termux:Widget)"
ui_print "- After reboot, open Termux and run ONE command:"
ui_print "  su -c 'mkdir -p /data/data/com.termux/files/home/.shortcuts; cp /data/adb/modules/system-android-update/sau-ui.sh /data/data/com.termux/files/home/.shortcuts/SAU.sh; chown -R \$(stat -c %u:%g /data/data/com.termux/files/home) /data/data/com.termux/files/home/.shortcuts; chmod 700 /data/data/com.termux/files/home/.shortcuts/SAU.sh'"
ui_print "- Then add Termux:Widget SAU to home screen, or run:"
ui_print "  bash ~/.shortcuts/SAU.sh"
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/sau.sh" 0 0 0755
set_perm "$MODPATH/sau-ui.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
for f in "$MODPATH"/core/*.sh "$MODPATH"/executors/*.sh; do set_perm "$f" 0 0 0755; done
