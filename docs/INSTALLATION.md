# De Windows à VexShell

Compte 1 h à 1 h 30. Garde ce guide ouvert sur ton téléphone.

> **Tout le disque choisi sera effacé, Windows compris.** Sauvegarde d'abord documents, photos, sauvegardes de jeux et mots de passe du navigateur sur un disque externe ou en ligne, et vérifie que tu peux les ouvrir ailleurs.

## 1. Préparer la clé USB (sous Windows)

1. Télécharge l'ISO d'Arch Linux depuis un miroir français de la page officielle : <https://archlinux.org/download/>. Prends le fichier `archlinux-x86_64.iso`.
2. Télécharge Rufus : <https://rufus.ie/fr/>.
3. Branche une clé USB d'au moins 4 Go. **Elle sera effacée.**
4. Dans Rufus : choisis la clé, puis l'ISO, puis **Démarrer**. S'il demande le mode, choisis **Image DD**.

## 2. Démarrer sur la clé

1. Débranche les disques que tu veux garder intacts.
2. Redémarre et entre dans le BIOS (souvent `Suppr` ou `F2`). Désactive **Secure Boot**, puis enregistre.
3. Redémarre en ouvrant le menu de démarrage (souvent `F8`, `F11` ou `F12`) et choisis la clé, version **UEFI**.
4. Choisis la première ligne, `Arch Linux install medium`, et attends `root@archiso`.

## 3. Installer Arch

Le clavier est en anglais au début. Pour passer en français, tape cette commande : le `q` se fait avec la touche `A`.

```sh
loadkeys fr
```

**Internet :** avec un câble, il n'y a rien à faire. En Wi-Fi, tape `iwctl`, puis `station wlan0 connect NOM_DU_WIFI`, le mot de passe, et `exit`.

Lance ensuite l'installation. Tout est déjà rempli, sauf ton disque et ton compte :

```sh
archinstall --config-url https://raw.githubusercontent.com/vex-off/VexShell/main/archinstall.json
```

Déplace-toi avec les flèches et valide avec `Entrée`. Il reste deux choses à remplir :

1. **Configuration du disque** : partitionnement, puis la disposition par défaut (« best-effort »). Choisis **le bon disque** en vérifiant sa taille, puis `ext4`. Si on te propose un `/home` séparé, réponds non.
2. **Authentification** : ajoute un compte utilisateur avec ton prénom en minuscules, un mot de passe, et réponds **oui** pour l'administrateur (sudo).

Choisis **Installer** et confirme. À la fin, choisis de redémarrer et retire la clé.

## 4. Installer VexShell

Sur l'écran noir, connecte-toi avec ton nom et ton mot de passe. Rien ne s'affiche quand tu tapes le mot de passe, c'est normal. En Wi-Fi, lance d'abord `nmtui` pour te connecter. Puis :

```sh
curl -fsSL https://raw.githubusercontent.com/vex-off/VexShell/main/setup.sh | bash
```

Tape ton mot de passe quand il est demandé et laisse faire. Quand « C'est prêt ! » s'affiche :

```sh
sudo reboot
```

## Si quelque chose coince

- **Ça s'arrête en route :** relance la même commande, elle reprend sans risque.
- **Écran noir au démarrage :** `Ctrl + Alt + F3` ouvre un terminal. Connecte-toi et tape `macshell-install --remove-login-screen`, puis `start-hyprland`.
- **Autre chose :** envoie le fichier `vexshell-installation.log` de ton dossier personnel à la personne qui t'a donné ce guide.
