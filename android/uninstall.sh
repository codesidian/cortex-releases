#!/system/bin/sh
# Magisk runs this at the next boot after the module is removed in the
# Magisk app. It removes the binary and runtime files but keeps the agent's
# enrollment keys, policy and logs in /data/adb/cortex, as `cortex-agent
# uninstall` does on Linux. To forget the device completely, run
# `cortex-agent unenroll` before removing the module, or afterwards:
#   rm -rf /data/adb/cortex
rm -rf /data/adb/cortex/bin /data/adb/cortex/run /data/adb/cortex/tmp
