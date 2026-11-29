SKIPMOUNT=false
LATESTARTSERVICE=true
POSTFSDATA=false
PROPFILE=false

print_modname() {
  ui_print "***********************************************"
  ui_print "                ADB Disabler"
  ui_print "     什么都是短暂的 只有失去的永久的"
  ui_print "***********************************************"
  ui_print "                ___           "
  ui_print "               | _ \__ _ _  _ "
  ui_print "               |   / _\` | || | "
  ui_print "               |_|_\__,_|\_, | "
  ui_print "                         |___/ "
  ui_print "***********************************************"
}

on_install() {
  ui_print "- 安装开机禁用组件 (service.sh)..."
}

set_permissions() {
  set_perm_recursive $MODPATH 0 0 0755 0644
  set_perm $MODPATH/service.sh 0 0 0755
}
