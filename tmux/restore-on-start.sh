#!/usr/bin/env bash
# Restore the saved tmux sessions when a fresh tmux server starts.
# Replaces continuum's auto-restore, whose "is another tmux running?" check can be fooled by short-lived
# `tmux` commands that fish runs while the first pane starts (config.fish calls tmux show-env etc.).
#
# Runs in the background from tmux.conf. It only restores when the server is brand new and has a single pane.
sleep 2
start=$(tmux display-message -p '#{start_time}' 2>/dev/null) || exit 0
[ $(( $(date +%s) - start )) -lt 60 ] || exit 0                     # only for a freshly started server
[ "$(tmux list-panes -a 2>/dev/null | wc -l)" -le 1 ] || exit 0     # only if nothing is open yet
exec "$HOME/.config/tmux/plugins/tmux-resurrect/scripts/restore.sh"
