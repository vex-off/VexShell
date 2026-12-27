#!/usr/bin/env bash
# Refuse la publication si un élément personnel ou une erreur de syntaxe se trouve dans les fichiers suivis par git.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"; ko=0
mail=$(git config --global user.email || true)
motifs=("/home/$USER" "$USER" "$(uname -n)" 'mind ?corpus' 'vexlab|vex-(mail|launch|toggle|maison|photos|ia)\b'
    'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY')
[ -n "$mail" ] && motifs+=("${mail//./\\.}")
while read -r d; do [ -n "$d" ] && motifs+=("desc:$d"); done < <(hyprctl monitors all -j 2>/dev/null | jq -r '.[].description' | grep -oE '^[A-Za-z0-9 ]+' || true)
for m in "${motifs[@]}"; do
    [ ${#m} -ge 4 ] || continue
    if git grep --cached -nIiE -e "$m" -- . ':!outils/controle.sh' | cut -c1-200; then echo "  ^ élément personnel interdit : $m"; ko=1; fi
done
if git ls-files | grep -E '\.(bak|pyc|env|log)$|\.bak'; then echo "  ^ fichiers à ne pas publier"; ko=1; fi
while read -r f; do bash -n "$f" || ko=1; done < <(git ls-files '*.sh' MacShell/macshell-update)
while read -r f; do luac -p "$f" || ko=1; done < <(git ls-files '*.lua')
while read -r f; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$f" || ko=1; done < <(git ls-files '*.py')
while read -r f; do /usr/lib/qt6/bin/qmlformat "$f" >/dev/null 2>&1 || { echo "  QML illisible : $f"; ko=1; }; done < <(git ls-files '*.qml')
[ $ko = 0 ] && echo "Contrôle : rien de personnel, syntaxe correcte."
exit $ko
