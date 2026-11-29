# cortex-agent Magisk module installer. Magisk sources this from its own
# busybox ash after unpacking the zip into $MODPATH.
#
# The binary lives in /data/adb/cortex/bin, not in the module, because the
# agent replaces itself on a signed self-update and the module's files are
# mounted read-only into /system. /system/bin/cortex-agent is a symlink to it,
# so a root shell finds `cortex-agent` on PATH after the reboot.

DATA=/data/adb/cortex

[ "$ARCH" = "arm64" ] || abort "! cortex-agent needs a 64-bit ARM (arm64) device; this one is $ARCH"
[ -f "$MODPATH/cortex-agent" ] || abort "! the zip has no cortex-agent binary"

ui_print "- Installing cortex-agent to $DATA/bin"
mkdir -p "$DATA/bin" "$DATA/run" "$DATA/tmp" || abort "! cannot create $DATA"
chmod 0700 "$DATA"
cp -f "$MODPATH/cortex-agent" "$DATA/bin/cortex-agent.new" || abort "! cannot copy the binary"
chmod 0755 "$DATA/bin/cortex-agent.new"
mv -f "$DATA/bin/cortex-agent.new" "$DATA/bin/cortex-agent" || abort "! cannot install the binary"
rm -f "$MODPATH/cortex-agent"

mkdir -p "$MODPATH/system/bin"
ln -sf "$DATA/bin/cortex-agent" "$MODPATH/system/bin/cortex-agent"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755

# A new device gets the read-only local policy before it enrolls (same as
# install.sh): no terminal, no scheduled jobs, files read-only, until someone
# on the phone allows more. An existing policy is kept.
if "$DATA/bin/cortex-agent" policy show 2>/dev/null | grep -q '^# No policy file'; then
  if "$DATA/bin/cortex-agent" policy init --preset read-only >/dev/null 2>&1; then
    ui_print "- Local policy: read-only preset"
  else
    ui_print "! Could not write the local policy; after the reboot run:"
    ui_print "!   cortex-agent policy init --preset read-only"
  fi
else
  ui_print "- Keeping the existing local policy"
fi

# An agent already running (module update) restarts on the new binary now;
# the supervisor brings it back within seconds.
if [ -f "$DATA/run/agent.pid" ]; then
  pid="$(cat "$DATA/run/agent.pid" 2>/dev/null)"
  if [ -n "$pid" ] && tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -q 'cortex-agent start'; then
    kill "$pid" 2>/dev/null && ui_print "- Restarted the running agent on the new binary"
  fi
fi

if [ -f "$DATA/config.toml" ]; then
  ui_print "- Already enrolled; the agent starts on every boot"
else
  ui_print "- Reboot, then enroll from a root shell:"
  ui_print "    cortex-agent enroll --code <CODE> --fingerprint <FP>"
fi
