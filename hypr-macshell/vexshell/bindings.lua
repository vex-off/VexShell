-- Windows/Super = Command; Alt = Option. Loaded after MacShell's hardware keys.
local ipc = "qs -c MacShell ipc call "
for _, key in ipairs({ "SUPER + Z", "SUPER + V", "SUPER + period", "SUPER + Space", "ALT + TAB", "CTRL + ALT + W", "PRINT", "SUPER + L" }) do hl.unbind(key) end

local function terminal()
    local w = hl.get_active_window()
    if not w then return false end
    for _, tag in ipairs(type(w.tags) == "table" and w.tags or { w.tags }) do
        if tag:gsub("%*$", "") == "terminal" then return true end
    end
    for _, name in ipairs({ "kitty", "alacritty", "ghostty", "foot" }) do
        if (w.class or ""):lower():find(name, 1, true) then return true end
    end
    return false
end

-- Send directly to the focused client; Control stays available to terminal programs.
local function chord(mods, key)
    hl.dispatch(hl.dsp.send_shortcut({ mods = mods, key = key }))
end

local function app_key(binding, description, mods, key, terminal_mods, terminal_key)
    o.bind(binding, description, function()
        if terminal() then
            -- Unsupported app actions must not become shell controls such as Ctrl+S.
            if terminal_mods then chord(terminal_mods, terminal_key or key) end
        else chord(mods, key) end
    end)
end

for _, item in ipairs({
    { "C", "Copier", "CTRL", "C", "CTRL SHIFT" },
    { "V", "Coller", "CTRL", "V", "CTRL SHIFT" },
    { "X", "Couper", "CTRL", "X", "CTRL SHIFT" },
    { "Z", "Annuler", "CTRL", "Z", "CTRL", "underscore" },
    { "SHIFT + Z", "Rétablir", "CTRL SHIFT", "Z", "ALT", "slash" },
    { "A", "Tout sélectionner", "CTRL", "A" },
    { "N", "Nouveau document ou fenêtre", "CTRL", "N", "CTRL SHIFT" },
    { "T", "Nouvel onglet", "CTRL", "T", "CTRL SHIFT" },
    { "W", "Fermer le document ou l'onglet", "CTRL", "W", "CTRL SHIFT" },
    { "SHIFT + T", "Rouvrir l'onglet fermé", "CTRL SHIFT", "T" },
    { "S", "Enregistrer", "CTRL", "S" },
    { "SHIFT + S", "Enregistrer sous", "CTRL SHIFT", "S" },
    { "O", "Ouvrir", "CTRL", "O" },
    { "P", "Imprimer", "CTRL", "P" },
    { "G", "Occurrence suivante", "CTRL", "G" },
    { "SHIFT + G", "Occurrence précédente", "CTRL SHIFT", "G" },
    { "L", "Barre d'adresse", "CTRL", "L" },
    { "K", "Lien ou effacer l'affichage du terminal", "CTRL", "K", "CTRL", "L" },
    { "R", "Actualiser", "CTRL", "R" },
    { "SHIFT + R", "Actualiser sans cache", "CTRL SHIFT", "R" },
    { "B", "Gras", "CTRL", "B" }, { "I", "Italique", "CTRL", "I" },
    { "U", "Souligner", "CTRL", "U" },
    { "comma", "Préférences de l'application", "CTRL", "comma" },
    { "ALT + SHIFT + V", "Coller sans mise en forme", "CTRL SHIFT", "V", "CTRL SHIFT" },
    { "LEFT", "Début de ligne", "", "Home", "CTRL", "A" },
    { "RIGHT", "Fin de ligne", "", "End", "CTRL", "E" },
    { "UP", "Début du document", "CTRL", "Home", "CTRL SHIFT" },
    { "DOWN", "Fin du document", "CTRL", "End", "CTRL SHIFT" },
    { "SHIFT + LEFT", "Sélectionner jusqu'au début de ligne", "SHIFT", "Home" },
    { "SHIFT + RIGHT", "Sélectionner jusqu'à la fin de ligne", "SHIFT", "End" },
    { "SHIFT + UP", "Sélectionner jusqu'au début du document", "CTRL SHIFT", "Home" },
    { "SHIFT + DOWN", "Sélectionner jusqu'à la fin du document", "CTRL SHIFT", "End" },
    { "bracketleft", "Page précédente", "ALT", "LEFT" },
    { "bracketright", "Page suivante", "ALT", "RIGHT" },
    { "equal", "Agrandir", "CTRL", "equal", "CTRL SHIFT" }, { "minus", "Réduire", "CTRL", "minus", "CTRL SHIFT" },
    { "0", "Taille réelle", "CTRL", "0", "CTRL SHIFT", "BackSpace" },
}) do app_key("SUPER + " .. item[1], item[2], item[3], item[4], item[5], item[6]) end
for _, key in ipairs({ "LEFT", "RIGHT", "BACKSPACE", "DELETE" }) do app_key("ALT + " .. key, "Navigation ou suppression par mot", "CTRL", key, "CTRL") end
for _, key in ipairs({ "LEFT", "RIGHT" }) do app_key("ALT + SHIFT + " .. key, "Sélectionner par mot", "CTRL SHIFT", key, "CTRL SHIFT") end

local function app_windows(action, others)
    local active = hl.get_active_window()
    if not active or not active.class or active.class == "" then return end
    for _, w in ipairs(hl.get_windows()) do
        if (w.class == active.class) ~= (others == true) then
            if action == "close" then hl.dispatch(hl.dsp.window.close({ window = "address:" .. w.address }))
            elseif w.workspace and (w.workspace.id or 0) > 0 then macspaces.minimize(w.address) end
        end
    end
end
local function cycle_window(backward)
    local active = hl.get_active_window()
    if not active or not active.class or active.class == "" then return end
    local windows = {}
    for _, w in ipairs(hl.get_windows()) do if w.class == active.class then table.insert(windows, w) end end
    if #windows < 2 then return end
    table.sort(windows, function(a, b) return a.address < b.address end)
    for i, w in ipairs(windows) do
        if w.address == active.address then
            macspaces.activate(windows[((i - 1 + (backward and -1 or 1)) % #windows) + 1].address)
            return
        end
    end
end

o.bind("SUPER + Q", "Quitter l'application", function() app_windows("close") end)
o.bind("SUPER + ALT + W", "Fermer les fenêtres de l'application", function() app_windows("close") end)
o.bind("SUPER + SHIFT + W", "Fermer la fenêtre", hl.dsp.window.close())
o.bind("SUPER + M", "Réduire la fenêtre", function() local w = hl.get_active_window(); if w then macspaces.minimize(w.address) end end)
o.bind("SUPER + H", "Masquer l'application", function() app_windows("minimize") end)
o.bind("SUPER + ALT + H", "Masquer les autres applications", function() app_windows("minimize", true) end)
o.bind("SUPER + ALT + M", "Réduire les fenêtres de l'application", function() app_windows("minimize") end)
o.rebind("SUPER + F", "Plein écran", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
o.bind("CTRL + SUPER + Q", "Verrouiller l'écran", "sh ~/.config/quickshell/MacLock/lock-via-ipc.sh")
o.bind("SUPER + Space", "Spotlight", ipc .. "spotlight toggle")
o.bind("CTRL + SUPER + Space", "Emoji et symboles", ipc .. "spotlight emoji")
-- Envoyé directement à MacShell, sans lancer de programme : l'ordre des touches est toujours respecté, même très vite.
local function switcher(action) return hl.dsp.global("macshell:switcher-" .. action) end
o.bind("SUPER + TAB", "Application suivante", switcher("next"), { repeating = true, dont_inhibit = true })
o.bind("SUPER + SHIFT + TAB", "Application précédente", switcher("prev"), { repeating = true, dont_inhibit = true })
for _, meta in ipairs({ "Super_L", "Super_R" }) do
    for _, mods in ipairs({ "SUPER", "SUPER + SHIFT" }) do o.bind(mods .. " + " .. meta, "Activer l'application sélectionnée", switcher("commit"), { release = true, non_consuming = true, transparent = true, dont_inhibit = true }) end
end
-- La touche à gauche du 1 : ² sur un clavier français, ` sur un clavier américain.
for _, key in ipairs({ "twosuperior", "grave" }) do
    o.bind("SUPER + " .. key, "Fenêtre suivante de l'application", function() cycle_window(false) end)
    o.bind("SUPER + SHIFT + " .. key, "Fenêtre précédente de l'application", function() cycle_window(true) end)
end
o.bind("SUPER + SHIFT + 3", "Capturer l'écran", ipc .. "screenshot screen")
o.bind("SUPER + SHIFT + 4", "Capturer une zone", ipc .. "screenshot region")
o.bind("SUPER + SHIFT + H", "Dossier personnel", "xdg-open \"$HOME\"")
o.bind("SUPER + SHIFT + D", "Dossier Bureau", "xdg-open \"$(xdg-user-dir DESKTOP)\"")
o.bind("SUPER + SHIFT + A", "Applications", ipc .. "spotlight apps")
o.bind("SUPER + ALT + L", "Téléchargements", "xdg-open \"$(xdg-user-dir DOWNLOAD)\"")
o.bind("ALT + mouse:272", "Déplacer la fenêtre", hl.dsp.window.drag(), { mouse = true })
o.bind("ALT + mouse:273", "Redimensionner la fenêtre", hl.dsp.window.resize(), { mouse = true })

