#!/usr/bin/env bash
# Re-evaluate dock policy on monitor hot-plug, plus an initial-state check at
# start. The lid binds can't catch the case where the lid is ALREADY closed and
# an external is then connected (or disconnected) — the lid state never changes,
# so no event fires. This watcher subscribes to Hyprland's IPC and applies the
# policy on every monitor add/remove. The policy itself, and why it is what it
# is, lives in monitor-policy.sh.
#
# On top of the policy this adds two heals, because a dock transition can leave
# the shell or the wallpaper alive but not painting. Both are cooldown-guarded.
#
# Run under systemd user manager (Restart=always) — see
# ../../systemd/user/monitor-watcher.service. stdout/stderr go to the journal:
#   journalctl --user -u monitor-watcher.service

set -u

source "$(dirname "$0")/monitor-policy.sh"

# Cooldown timestamp for the heal below (epoch seconds; 0 = never). A lid/dock
# transition fires a BURST of monitor events; without a cooldown each one would
# re-restart quickshell before the fresh instance can map its surface, so
# nothing ever comes back (the "monitor went dark" on a lid-close, 2026-07-10).
# It persists across iterations of the socat while-loop.
#
# There is no wallpaper heal any more (2026-12-23). It existed for mpvpaper,
# the video wallpaper daemon. The shell paints the background now, so the
# shell heal below covers it.
_last_qs_restart=0

# The shell (quickshell) sometimes survives a dock transition as a process
# but loses its layer surfaces — the bar disappears even though the process
# is alive (observed 2026-06-10 on the GlassPill bar; same failure mode).
# Check for the omarchy-bar layer surface; if none, restart the shell via
# omarchy-restart-shell. Normal events where the surface survives are no-ops.
heal_shell() {
    hyprctl layers 2>/dev/null | grep -q 'namespace: omarchy-bar' && return
    # The shell loses its layer surfaces when its output is reconfigured during
    # a dock/lid transition and does NOT re-anchor on its own — it needs a
    # restart to repaint. Do it promptly (a grace window just prolongs the dark
    # screen), but debounce with a cooldown: the transition fires a burst of
    # monitor events, and restarting on each one (4x in 5s observed 2026-07-10)
    # kills the shell before it can map its surfaces, so it never comes back.
    # One restart per window; a fresh instance gets the whole window to come up.
    local now; now=$(date +%s)
    (( now - _last_qs_restart < 8 )) && return
    _last_qs_restart=$now
    log "shell has no bar layer post-event; restarting via omarchy-restart-shell"
    omarchy-restart-shell >/dev/null 2>&1
}

# Wait for Hyprland socket. Under systemd user manager the service may be
# (re)started before HYPRLAND_INSTANCE_SIGNATURE is exported into the user
# environment, or before the socket itself exists. Poll for up to 30s.
sock=""
for _ in $(seq 1 60); do
    sig="${HYPRLAND_INSTANCE_SIGNATURE:-$(systemctl --user show-environment 2>/dev/null | sed -n 's/^HYPRLAND_INSTANCE_SIGNATURE=//p')}"
    if [ -n "$sig" ]; then
        candidate="$XDG_RUNTIME_DIR/hypr/$sig/.socket2.sock"
        if [ -S "$candidate" ]; then
            sock="$candidate"
            export HYPRLAND_INSTANCE_SIGNATURE="$sig"
            break
        fi
    fi
    sleep 0.5
done

if [ -z "$sock" ]; then
    log "timed out waiting for Hyprland socket; exiting"
    exit 1
fi

log "socket ready at $sock; applying initial policy"
apply_monitor_policy

socat -U - "UNIX-CONNECT:$sock" | while IFS= read -r line; do
    case "$line" in
        monitoradded*|monitorremoved*) apply_monitor_policy; heal_shell ;;
    esac
done

log "socat exited; service will restart"
