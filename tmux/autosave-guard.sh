#!/usr/bin/env bash
# Autosave for tmux-resurrect, with one safeguard: a freshly started, nearly empty tmux server must not
# replace a much bigger save. (On Nov 29 an empty server was saved before any restore happened, and every
# restore after that loaded the empty state.)
#
# Rule: if the tmux server is younger than MIN_AGE seconds and the new save has less than half the panes of
# the previous good save, keep the previous save as "last" and set the new one aside.
set -u
DIR="${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect"
SAVE="$HOME/.config/tmux/plugins/tmux-resurrect/scripts/save.sh"
MIN_AGE=1200

tmux has-session 2>/dev/null || exit 0

panes() { local n; n=$(grep -c '^pane' "$1" 2>/dev/null) || true; echo "${n:-0}"; }

prev=$(readlink -f "$DIR/last" 2>/dev/null || true)
prev_panes=0
[ -n "$prev" ] && [ -f "$prev" ] && prev_panes=$(panes "$prev")

"$SAVE" quiet

new=$(readlink -f "$DIR/last" 2>/dev/null || true)
{ [ -n "$prev" ] && [ -n "$new" ] && [ "$new" != "$prev" ]; } || exit 0   # nothing new was written

new_panes=$(panes "$new")
start=$(tmux display-message -p '#{start_time}' 2>/dev/null || echo 0)
age=$(( $(date +%s) - start ))

if [ "$age" -lt "$MIN_AGE" ] && [ $(( new_panes * 2 )) -lt "$prev_panes" ]; then
  ln -sfn "$(basename "$prev")" "$DIR/last"
  mv -f "$new" "$DIR/skipped-fresh-server.txt.skipped"
  echo "guard: kept $(basename "$prev") ($prev_panes panes); set aside a fresh-server save with $new_panes panes"
fi
exit 0
