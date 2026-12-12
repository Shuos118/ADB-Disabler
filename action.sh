#!/system/bin/sh
# ADB Disabler — manager action button.
#
# Re-applies the full boot-time hardening immediately, without waiting for the
# next reboot. Handy after installing or after something re-enabled ADB.

case "$0" in
  */*) MODDIR=${0%/*} ;;
  *)   MODDIR=$(pwd) ;;
esac

if [ -f "$MODDIR/disable" ]; then
  echo "ADB Disabler is disabled."
  echo "Enable the module in your manager, then tap the action button again."
  exit 0
fi

VERSION=$(grep -m1 '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
echo "ADB Disabler ${VERSION:-unknown}"
echo "--------------------------------"

sh "$MODDIR/service.sh" --now
RC=$?

SETTINGS_BIN=/system/bin/settings
[ -x "$SETTINGS_BIN" ] || SETTINGS_BIN=settings
GETPROP_BIN=/system/bin/getprop
[ -x "$GETPROP_BIN" ] || GETPROP_BIN=getprop

echo "--------------------------------"
echo "adb_enabled : $("$SETTINGS_BIN" get global adb_enabled 2>/dev/null)"
echo "dev options : $("$SETTINGS_BIN" get global development_settings_enabled 2>/dev/null)"
echo "oem unlock  : $("$GETPROP_BIN" sys.oem_unlock_allowed 2>/dev/null)"
echo "adbd        : $("$GETPROP_BIN" init.svc.adbd 2>/dev/null)"

if [ "$RC" -eq 0 ]; then
  echo "--------------------------------"
  echo "Protections re-applied."
else
  echo "--------------------------------"
  echo "Failed (exit $RC). See /data/adb/adbdisabler/service.log"
fi

exit "$RC"
