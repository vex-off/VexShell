#!/usr/bin/env bash
# vexshell-update.sh announce <version> : une notification par version ; cliquer dessus l'installe
# vexshell-update.sh install            : télécharge et installe la dernière version
set -uo pipefail
STATE="${XDG_DATA_HOME:-$HOME/.local/share}/macshell"; LOG="$STATE/update.log"
mkdir -p "$STATE"
dire() { notify-send -a VexShell -i software-update-available "$@"; }

if [ "${1:-}" = announce ]; then
    v="${2:-}"; [[ "$v" =~ ^[0-9]+(\.[0-9]+)*$ ]] || exit 2
    [ "$(cat "$STATE/annonce" 2>/dev/null)" = "$v" ] && exit 0
    printf '%s\n' "$v" > "$STATE/annonce"
    [ "$(dire -A default=Installer "Mise à jour $v disponible" "Clique ici pour l'installer, ou plus tard depuis les réglages.")" = default ] || exit 0
fi

exec 9>"$STATE/update.lock"; flock -n 9 || exit 0
dire "Mise à jour en cours…" "Le bureau va se recharger tout seul."
if "$STATE/bin/macshell-update" update --yes > "$LOG" 2>&1 9>&-; then
    hyprctl reload >/dev/null 2>&1
    sleep 4      # le shell se recharge : attendre qu'il affiche de nouveau les notifications
    dire "Mise à jour installée" "Version $(sed -n 's/^installed_version=//p' "$STATE/state.env")"
else
    dire -u critical "La mise à jour a échoué" "Rien n'est perdu. Détails : $LOG"
    exit 1
fi
