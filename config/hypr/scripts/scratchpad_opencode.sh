#!/usr/bin/env bash
set -euo pipefail

export PATH="/run/current-system/sw/bin:${HOME}/.nix-profile/bin:${HOME}/.local/bin:${PATH:-}"

workspace_name="opencode"
class_name="scratchpad-opencode"

if [[ "${1:-}" == "--self-test" ]]; then
    command -v hyprctl >/dev/null 2>&1 || exit 1
    command -v foot >/dev/null 2>&1 || exit 1
    command -v jq >/dev/null 2>&1 || exit 1
    echo "ok"
    exit 0
fi

if hyprctl -j clients 2>/dev/null | jq -e ".[] | select((.class == \"${class_name}\") or (.workspace.name == \"special:${workspace_name}\"))" >/dev/null 2>&1; then
    hyprctl dispatch "hl.dsp.workspace.toggle_special(\"${workspace_name}\")" >/dev/null || true
    exit 0
fi

foot --app-id "$class_name" --title "OpenCode Scratchpad" opencode >/dev/null 2>&1 & disown
sleep 0.2
hyprctl dispatch "hl.dsp.workspace.toggle_special(\"${workspace_name}\")" >/dev/null || true
