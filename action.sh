#!/system/bin/sh
MODDIR="${0%/*}"
echo "SAU - System Android Update"
echo "---------------------------"
if [ -f "/data/adb/sau/data/work/state.txt" ]; then
  cat "/data/adb/sau/data/work/state.txt"
else
  echo "phase=idle (not run yet)"
fi
echo ""
echo "Menu is in Termux. First time, run ONE command in Termux:"
echo "su -c 'mkdir -p /data/data/com.termux/files/home/.shortcuts; cp /data/adb/modules/system-android-update/sau-ui.sh /data/data/com.termux/files/home/.shortcuts/SAU.sh; chown -R \$(stat -c %u:%g /data/data/com.termux/files/home) /data/data/com.termux/files/home/.shortcuts; chmod 700 /data/data/com.termux/files/home/.shortcuts/SAU.sh'"
echo ""
echo "Then tap Termux:Widget SAU, or run in Termux:"
echo "bash ~/.shortcuts/SAU.sh"
