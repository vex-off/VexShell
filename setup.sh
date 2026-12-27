#!/usr/bin/env bash
# VexShell : transforme un Arch Linux tout neuf en bureau complet.
#   curl -fsSL https://raw.githubusercontent.com/vex-off/VexShell/main/setup.sh | bash
# Peut être relancé sans risque. VEXSHELL_FROM=<dossier> : installer depuis une copie locale au lieu de GitHub.
set -euo pipefail

main() {
REPO=vex-off/VexShell
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
LOG="$HOME/vexshell-installation.log"
G=$'\033[1;32m'; Y=$'\033[1;33m'; R=$'\033[1;31m'; N=$'\033[0m'
etape() { printf '\n%s==> %s%s\n' "$G" "$*" "$N"; }
attention() { printf '%s  ! %s%s\n' "$Y" "$*" "$N"; }
stop() { printf '\n%sArrêt : %s%s\n' "$R" "$*" "$N" >&2; exit 1; }
trap 'printf "\n%sL’installation s’est arrêtée. Relance la même commande ; si ça recommence, envoie le fichier %s%s\n" "$R" "$LOG" "$N" >&2' ERR
exec > >(tee -a "$LOG") 2>&1

[ "$(id -u)" -ne 0 ] || stop "lance cette commande avec ton compte, pas avec root."
command -v pacman >/dev/null && [ "$(uname -m)" = x86_64 ] || stop "il faut Arch Linux sur un PC 64 bits."
command -v sudo >/dev/null || stop "sudo n'est pas installé, ou ton compte n'est pas administrateur."
curl -fsSI --max-time 15 https://github.com >/dev/null || stop "pas d'accès à Internet. En Wi-Fi : lance nmtui, connecte-toi, puis recommence."
echo "Ton mot de passe va être demandé (rien ne s'affiche quand tu le tapes, c'est normal)."
sudo -v || stop "mot de passe refusé."
( while kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) &
VEILLE=$!; TMP=$(mktemp -d); trap 'kill $VEILLE 2>/dev/null; rm -rf "$TMP"' EXIT

etape "Mise à jour du système et installation des programmes"
paquets=(base-devel git rsync pciutils hyprland hyprlock quickshell hyprpolkitagent xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    pipewire pipewire-pulse pipewire-alsa wireplumber networkmanager bluez bluez-utils mesa qt6-wayland
    nautilus gvfs kitty firefox udiskie xdg-user-dirs xdg-utils gsettings-desktop-schemas dconf
    inter-font noto-fonts noto-fonts-emoji noto-fonts-cjk papirus-icon-theme python-numpy)
if lspci -n | grep -Eq ' 03[0-9a-f]{2}: 1002:'; then paquets+=(vulkan-radeon); fi
if lspci -n | grep -Eq ' 03[0-9a-f]{2}: 8086:'; then paquets+=(vulkan-intel); fi
if lspci -n | grep -Eq ' 03[0-9a-f]{2}: 10de:'; then attention "Carte NVIDIA : son pilote n'est pas installé par ce script (voir le wiki Arch, page NVIDIA)."; fi
sudo pacman -Syu --needed --noconfirm "${paquets[@]}"

if ! command -v yay >/dev/null; then
    etape "Installation de yay (programmes de la communauté Arch)"
    git clone -q --depth 1 https://aur.archlinux.org/yay-bin.git "$TMP/yay"
    (cd "$TMP/yay" && makepkg -si --noconfirm)
fi
etape "Icônes et barres de titre"
for p in whitesur-icon-theme hyprland-plugin-hyprbars; do
    yay -S --needed --noconfirm "$p" || attention "$p n'a pas pu être installé : le bureau marchera sans."
done

etape "Téléchargement de VexShell"
if [ -n "${VEXSHELL_FROM:-}" ]; then SRC="$VEXSHELL_FROM"; id=(--local)
else
    url=$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest"); tag="${url##*/}"
    [[ "$tag" =~ ^v[0-9]+(\.[0-9]+)*$ ]] || stop "version introuvable sur GitHub."
    SRC="$TMP/src"; mkdir "$SRC"
    curl -fsSL "https://github.com/$REPO/archive/refs/tags/$tag.tar.gz" | tar -xz --strip-components=1 -C "$SRC"
    id=(--resolved-id "$tag" --resolved-type release)
fi

etape "Configuration du bureau"
if ! grep -q 'Bureau VexShell' "$CONFIG/hypr/hyprland.lua" 2>/dev/null; then
    if [ -d "$CONFIG/hypr" ]; then
        vieux="$CONFIG/hypr.avant-vexshell-$(date +%Y%m%d-%H%M%S)"; mv "$CONFIG/hypr" "$vieux"; echo "  ancienne configuration gardée dans $vieux"
    fi
    clavier=$(sed -n 's/^KEYMAP=//p' /etc/vconsole.conf 2>/dev/null | tr -d '"' | grep -oE '^[a-z]{2}' || true)
    mkdir -p "$CONFIG/hypr"
    sed "s/@CLAVIER@/${clavier:-fr}/" "$SRC/hypr-macshell/vexshell/hyprland.lua" > "$CONFIG/hypr/hyprland.lua"
fi
mkdir -p "$CONFIG/macdock"
[ -f "$CONFIG/macdock/settings.json" ] || cp "$SRC/hypr-macshell/vexshell/reglages.json" "$CONFIG/macdock/settings.json"
xdg-user-dirs-update || true
gsettings set org.gnome.desktop.interface color-scheme prefer-dark || true
[ -d /usr/share/icons/WhiteSur ] && gsettings set org.gnome.desktop.interface icon-theme WhiteSur || true
mkdir -p "$CONFIG/gtk-3.0"
[ -f "$CONFIG/gtk-3.0/settings.ini" ] || printf '[Settings]\ngtk-icon-theme-name=%s\ngtk-application-prefer-dark-theme=1\n' \
    "$([ -d /usr/share/icons/WhiteSur ] && echo WhiteSur || echo Papirus-Dark)" > "$CONFIG/gtk-3.0/settings.ini"

etape "Installation du shell"
bash "$SRC/install.sh" --yes --no-gui --no-start --from-dir "$SRC" "${id[@]}" < /dev/null

etape "Écran de connexion"
bash "$SRC/install.sh" --yes --login-screen || attention "l'écran de connexion n'a pas pu être installé."

grep -q '.local/bin' "$HOME/.bashrc" 2>/dev/null || printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$HOME/.bashrc"

etape "Vérification"
for f in "$CONFIG/quickshell/MacShell/shell.qml" "$CONFIG/hypr/macshell.lua" "$CONFIG/hypr-macshell/vexshell/init.lua" "$HOME/.local/bin/macshell-start"; do
    [ -s "$f" ] || stop "il manque $f"
done
echo "  tout est en place"
printf '\n%sC’est prêt ! Redémarre avec :  sudo reboot%s\n' "$G" "$N"
}
main "$@"
