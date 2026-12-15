#!/usr/bin/env bash
set -eu

root=$(cd -- "$(dirname -- "$0")" && pwd -P)
key=$(tmux show-options -gqv @telescope-orbmux-key)
tmux bind-key -T prefix "${key:-Space}" display-popup -B -EE -w 85% -h 70% \
    -d '#{pane_current_path}' "$root/telescope.py" --tmux
