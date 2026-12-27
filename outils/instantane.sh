#!/usr/bin/env bash
# Copie le shell que Vex utilise dans le dossier donné (disposition du dépôt).
set -euo pipefail
D="$1"; C="${XDG_CONFIG_HOME:-$HOME/.config}"
X=(--exclude=__pycache__ --exclude='*.pyc' --exclude='*.bak*' --exclude='system-settings.*')
rsync -a --checksum --delete "${X[@]}" --exclude=/macshell-update "$C/quickshell/MacShell/" "$D/MacShell/"
rsync -a --checksum --delete "${X[@]}" "$C/quickshell/MacLock/" "$D/MacLock/"
rsync -a --checksum --delete "${X[@]}" --exclude=/scripts/maclock.sh --exclude=/vexshell "$C/hypr-macshell/" "$D/hypr-macshell/"
V="$D/hypr-macshell/vexshell"; mkdir -p "$V"
for f in bindings spaces titlebars; do cp "$C/hypr/macshell-$f.lua" "$V/$f.lua"; done
cp "$C/hypr/looknfeel.lua" "$V/look.lua"
cp "$C/hypr/gaming.lua" "$V/gaming.lua"
cp "$HOME/.local/bin/vex-winstate" "$V/winstate.py"
cp "$HOME/.local/lib/macshell/capture-guard.c" "$V/capture-guard.c"
