#!/system/bin/sh
# cortex-agent boot hook and supervisor.
#
# Magisk runs this at late_start service on every boot; `cortex-agent install`
# and `enroll` run it too. It starts one background supervisor that runs
# `cortex-agent start` and starts it again whenever it exits: after a crash,
# or after a self-update, where the agent exits so the new binary takes over.
#
#   /data/adb/cortex/disabled   while present, the agent is not started
#                               (cortex-agent uninstall / install)
#   /data/adb/cortex/wakelock   while present, hold a kernel wakelock so the
#                               phone stays reachable in deep sleep (costs
#                               battery)
#   /data/adb/cortex/agent.log  agent output, rotated at 5 MB

DATA=/data/adb/cortex
BIN="$DATA/bin/cortex-agent"
RUN="$DATA/run"
LOG="$DATA/agent.log"
WAKELOCK_NAME=cortex-agent

# alive <pidfile> <cmdline fragment>: the recorded process is running and is
# still ours (a pid file left from an earlier boot may name another process).
alive() {
  pid="$(cat "$1" 2>/dev/null)"
  [ -n "$pid" ] && tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -q -- "$2"
}

if [ "$1" != "--supervise" ]; then
  mkdir -p "$RUN"
  alive "$RUN/supervisor.pid" "service.sh --supervise" && exit 0
  if command -v setsid >/dev/null 2>&1; then
    setsid /system/bin/sh "$0" --supervise </dev/null >/dev/null 2>&1 &
  else
    nohup /system/bin/sh "$0" --supervise </dev/null >/dev/null 2>&1 &
  fi
  exit 0
fi

echo $$ > "$RUN/supervisor.pid"
rm -f "$RUN/agent.pid"

# Keep the low-memory killer off the supervisor and the agent (inherited).
echo -900 > /proc/self/oom_score_adj 2>/dev/null

# A plain Android environment, not Magisk's busybox one, for the agent and
# for terminal sessions it opens.
unset ASH_STANDALONE BB_ASH_VERSION
export PATH=/product/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/system_ext/bin:/system/bin:/system/xbin:/odm/bin:/vendor/bin:/vendor/xbin
export HOME="$DATA" TMPDIR="$DATA/tmp" SHELL=/system/bin/sh
mkdir -p "$TMPDIR"
umask 077

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 5; done

wakelock() {
  if [ -f "$DATA/wakelock" ]; then
    echo "$WAKELOCK_NAME" > /sys/power/wake_lock 2>/dev/null
  else
    echo "$WAKELOCK_NAME" > /sys/power/wake_unlock 2>/dev/null
  fi
}

fails=0
while :; do
  wakelock
  if [ -f "$DATA/disabled" ]; then
    break
  fi
  # Not installed or not enrolled yet: wait for `cortex-agent enroll`.
  if [ ! -x "$BIN" ] || [ ! -f "$DATA/config.toml" ]; then
    sleep 10
    continue
  fi
  if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 5242880 ]; then
    mv -f "$LOG" "$LOG.1"
  fi
  started="$(date +%s)"
  "$BIN" start >> "$LOG" 2>&1 &
  echo $! > "$RUN/agent.pid"
  wait $!
  rm -f "$RUN/agent.pid"
  # Back off when it keeps dying straight away (bad config, no network yet).
  if [ $(( $(date +%s) - started )) -lt 30 ]; then fails=$((fails + 1)); else fails=0; fi
  if [ "$fails" -gt 3 ]; then sleep 60; else sleep 5; fi
done

echo "$WAKELOCK_NAME" > /sys/power/wake_unlock 2>/dev/null
rm -f "$RUN/supervisor.pid"
