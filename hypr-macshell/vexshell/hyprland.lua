-- Bureau VexShell. Ce fichier est à toi : les mises à jour ne le modifient pas, sauf le bloc MacShell à la fin.
-- Pour tes réglages à toi, crée plutôt ~/.config/hypr/perso.lua.
hl.env("XCURSOR_SIZE", "24")
hl.monitor({ output = "", mode = "highrr", position = "auto", scale = "auto" })
hl.config({
    input = { kb_layout = "@CLAVIER@", numlock_by_default = true },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0 },
})
package.loaded.macshell = nil
