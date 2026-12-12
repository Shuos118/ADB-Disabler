#!/system/bin/sh
# ADB Disabler — uninstall cleanup.
#
# Put the OEM-unlock related properties back to their permissive defaults and
# remove the module's runtime directory. ADB / Developer options are left as
# they are: the user can toggle those in Settings after the module is gone.

RP=
for _c in resetprop \
          /data/adb/magisk/resetprop \
          /data/adb/ksu/bin/resetprop \
          /data/adb/ap/bin/resetprop; do
  if command -v "$_c" >/dev/null 2>&1; then RP=$_c; break; fi
  [ -x "$_c" ] && { RP=$_c; break; }
done
unset _c

if [ -n "$RP" ]; then
  "$RP" -n ro.adb.secure 1 2>/dev/null
  "$RP" -n sys.oem_unlock_allowed 1 2>/dev/null
  "$RP" -n ro.oem_unlock_supported 1 2>/dev/null
  "$RP" -n ro.debuggable 0 2>/dev/null
  "$RP" -n ro.force.debuggable 0 2>/dev/null
fi

rm -rf /data/adb/adbdisabler

exit 0
