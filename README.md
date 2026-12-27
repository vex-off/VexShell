# VexShell

Un bureau façon macOS pour Arch Linux : Dock, barre de menus, Spotlight, Mission Control, widgets et écran de verrouillage.

VexShell est une version modifiée de [MacShell](https://github.com/0-ss/MacShell), créé par Rickky (licence MIT, voir `LICENSE`). Sa documentation d'origine est dans [docs/MACSHELL.md](docs/MACSHELL.md).

- **Tu pars de Windows ?** Suis le guide [De Windows à VexShell](docs/INSTALLATION.md).
- **Tu as déjà Arch Linux ?** Avec ton compte (pas root) :

```sh
curl -fsSL https://raw.githubusercontent.com/vex-off/VexShell/main/setup.sh | bash
```

La commande met le système à jour, installe Hyprland et ce qu'il faut autour, puis le shell. Une configuration Hyprland existante est mise de côté, pas effacée.

## Raccourcis utiles

La touche Windows remplace Cmd.

| Touches | Effet |
|---|---|
| `Windows + Espace` | Rechercher et lancer une application |
| `Windows + Entrée` | Ouvrir le terminal |
| `Windows + Tab` | Changer d'application |
| `Windows + Q` / `W` / `M` | Quitter l'application / fermer l'onglet / réduire |
| `Windows + C` / `V` / `Z` | Copier / coller / annuler |
| `F3` ou `Ctrl + Haut` | Mission Control |
| `Windows + Maj + 4` | Capturer une zone |
| `Ctrl + Windows + Q` | Verrouiller |

Pour changer le fond d'écran, mets des images dans `Pictures/Wallpapers`, puis choisis-en une depuis les réglages du shell.

## Mises à jour

Une notification apparaît quand une version sort : clique dessus pour l'installer. Sinon, ouvre les réglages du shell : **Software Update**. Tes réglages sont gardés.

En cas de problème, dans un terminal : `macshell-update rollback` remet la version précédente du shell, et `macshell-install --doctor` cherche ce qui ne va pas.

Cette mise à jour ne concerne que le shell. Pour le reste du système, tape `yay` dans un terminal, environ une fois par semaine.

Tes réglages Hyprland personnels vont dans `~/.config/hypr/perso.lua` : les mises à jour n'y touchent jamais.
