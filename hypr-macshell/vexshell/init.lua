-- VexShell : chargé par ~/.config/hypr/macshell.lua. Remplacé à chaque mise à jour ;
-- les réglages personnels vont dans ~/.config/hypr/perso.lua, chargé en dernier et jamais touché.
local home = os.getenv("HOME")
local here = home .. "/.config/hypr-macshell/vexshell/"

o = {}
function o.bind(keys, description, action, options)
    local opts = options or {}
    opts.description = description
    if type(action) == "string" then action = hl.dsp.exec_cmd(action) end
    hl.bind(keys, action, opts)
end
function o.rebind(keys, ...) hl.unbind(keys); o.bind(keys, ...) end
function o.window(match, rules)
    rules.match = type(match) == "string" and { class = match } or match
    hl.window_rule(rules)
end

for _, name in ipairs({ "macdock", "macspot", "macbarbg", "macswitch" }) do
    hl.layer_rule({ name = name, match = { namespace = name }, blur = true, ignore_alpha = name == "macdock" and 0.2 or 0.05, no_anim = true })
end
hl.layer_rule({ name = "macshot", match = { namespace = "macshot" }, no_anim = true })

for _, part in ipairs({ "look", "gaming", "bindings", "spaces", "titlebars" }) do dofile(here .. part .. ".lua") end
o.bind("SUPER + RETURN", "Ouvrir le terminal", "kitty")

hl.on("hyprland.start", function()
    local vars = "WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_TYPE"
    hl.exec_cmd("dbus-update-activation-environment --systemd " .. vars)
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("udiskie --automount --no-notify --no-tray")
    hl.exec_cmd("python3 " .. here .. "winstate.py")
end)

local perso = io.open(home .. "/.config/hypr/perso.lua")
if perso then perso:close(); dofile(home .. "/.config/hypr/perso.lua") end
