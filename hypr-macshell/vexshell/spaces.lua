-- One logical desktop spans every connected monitor; native workspaces are its screen parts.
macspaces = {}
local M = macspaces
local state = os.getenv('HOME') .. '/.config/hypr/macshell-spaces.state'
local desktops, rules = {}, {}
local current_group = 1
local syncing = false
local function selector(w) return 'address:' .. w.address end
local function move(w, workspace, follow)
    hl.dispatch(hl.dsp.window.move({ window = selector(w), workspace = tostring(workspace), follow = follow == true }))
end
local function reserved() return false end
local function normal(ws) return ws and not ws.special and not ws.name:match('^mac%-fullscreen:') end
local function fs_origin(ws) return ws and tonumber(ws.name:match('^mac%-fullscreen:(%d+):')) end
local function groups()
    local by_number, list = {}, {}
    for id, d in pairs(desktops) do
        if not by_number[d.group] then
            by_number[d.group] = { number = d.group, spaces = {} }
            table.insert(list, by_number[d.group])
        end
        by_number[d.group].spaces[d.monitor] = id
    end
    table.sort(list, function(a,b) return a.number < b.number end)
    return list, by_number
end
local function group_for(id)
    local d = desktops[tonumber(id)]
    if not d then return end
    local _, by_number = groups()
    return by_number[d.group]
end
local function save()
    local f = io.open(state .. '.tmp', 'w')
    if not f then return false end
    local ids = {}
    for id in pairs(desktops) do table.insert(ids, id) end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local d = desktops[id]
        f:write(id, '\t', d.monitor, '\t', d.group, '\n')
    end
    if not f:close() then return false end
    return os.rename(state .. '.tmp', state) ~= nil
end
local function register(id, monitor, group)
    desktops[id] = { monitor = monitor, group = group }
    rules[id] = hl.workspace_rule({ workspace = tostring(id), monitor = monitor, persistent = true })
end
local function next_id()
    local id = 12
    for n in pairs(desktops) do id = math.max(id, n) end
    for _, ws in ipairs(hl.get_workspaces()) do id = math.max(id, ws.id or 0) end
    return id + 1
end
local f = io.open(state, 'r')
if f then
    local rows, counts = {}, {}
    for line in f:lines() do
        local id, monitor, group = line:match('^(%d+)\t([%w_.-]+)\t(%d+)$')
        if not id then id, monitor = line:match('^(%d+)\t([%w_.-]+)$') end
        id, group = tonumber(id), tonumber(group)
        if id and id > 0 and id < 100000 and (not group or group > 0 and group < 100000) then
            table.insert(rows, {id=id, monitor=monitor, group=group})
        end
    end
    f:close()
    table.sort(rows, function(a,b) return a.id < b.id end)
    for _, row in ipairs(rows) do
        counts[row.monitor] = (counts[row.monitor] or 0) + 1
        register(row.id, row.monitor, row.group or counts[row.monitor])
    end
end
-- Only bootstrap the initial desktop. Additional groups come exclusively from M.add.
if next(desktops) == nil then
    for _, mon in ipairs(hl.get_monitors()) do
        local ws = mon.active_workspace
        local id = normal(ws) and (ws.id or 0) > 0 and ws.id or next_id()
        register(id, mon.name, 1)
    end
end
local function complete_groups()
    for _, g in ipairs(groups()) do
        for _, mon in ipairs(hl.get_monitors()) do
            if not g.spaces[mon.name] then register(next_id(), mon.name, g.number) end
        end
    end
    save()
end
complete_groups()
for _, mon in ipairs(hl.get_monitors()) do
    local d = mon.active_workspace and desktops[mon.active_workspace.id]
    if d then current_group = d.group; break end
end

-- ── Plein écran, comme sur macOS ──
-- Une application en plein écran occupe son écran seule. Choisir une autre fenêtre du même bureau la met de côté, toujours en plein
-- écran, dans un espace caché à son nom (special:macfull-<bureau>-<adresse>) : le bureau, la barre et le Dock reviennent. La choisir
-- de nouveau la ramène. Aucun bureau n'est créé.
local attached = {}   -- dialogues ouverts par-dessus une application en plein écran : ils la suivent partout
local OVERLAYS = { ['xdg-desktop-portal-gtk'] = true, hyprpolkitagent = true, ['hyprland-share-picker'] = true, ['gcr-prompter'] = true }
local function game(w)
    local class = (w.class or ''):lower()
    if w.content_type == 'game' then return true end
    for _, name in ipairs({ '^steam_app_', '%.exe$', '^gamescope$', '^wine.*preloader$', 'minecraft' }) do
        if class:match(name) then return true end
    end
    return false
end
local function aside(id, w) return 'special:macfull-' .. id .. '-' .. w.address end
local function parked(ws) return ws and tonumber(ws.name:match('^special:macfull%-(%d+)%-')) end
local function fullscreen_on(ws)
    local f = ws and not ws.special and not reserved(ws) and ws.fullscreen_window
    return f and f.fullscreen == 2 and f or nil
end
local function on(ws)
    local list = {}
    for _, w in ipairs(hl.get_windows()) do if w.workspace and w.workspace.name == ws.name then table.insert(list, w) end end
    return list
end
local function park(f)
    local ws, target = f.workspace, aside(f.workspace.id, f)
    for _, w in ipairs(on(ws)) do if attached[w.address] == f.address then move(w, target, false) end end
    move(f, target, false)
end
-- La place est libre pour w : l'application en plein écran qui occupe son bureau est mise de côté.
local function make_room(w)
    local f = fullscreen_on(w.workspace)
    if f and f.address ~= w.address and attached[w.address] ~= f.address and not w.pinned then park(f) end
end
local function unpark(ws, id)
    local f = fullscreen_on(hl.get_workspace(tostring(id)))
    if f then park(f) end
    for _, w in ipairs(on(ws)) do
        local full = w.fullscreen == 2
        move(w, id, false)
        if full and w.fullscreen ~= 2 then
            hl.dispatch(hl.dsp.window.fullscreen({ window = selector(w), mode = 'fullscreen', action = 'set' }))
        end
    end
end
-- Hyprland laisse au-dessus d'une fenêtre agrandie ou en plein écran celles choisies avant elle : les remettre dessous.
local function cover(w)
    if (w.fullscreen or 0) == 0 or not w.workspace or w.workspace.special then return end
    local list = on(w.workspace)
    for i = #list, 1, -1 do
        local other = list[i]
        if other.floating and not other.pinned and other.allowed_over_fullscreen and other.address ~= w.address
            and attached[other.address] ~= w.address then
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = 'bottom', window = selector(other) }))
        end
    end
end
hl.on('window.open', function(w)
    local f = w and fullscreen_on(w.workspace)
    if not f or f.address == w.address then return end
    if w.pid == f.pid or w.class == f.class or OVERLAYS[w.class] then attached[w.address] = f.address; return end
    if game(f) then return end   -- un lanceur ou un message ne doit pas faire disparaître une partie en cours
    local address = w.address
    hl.timer(function()
        local new, active = hl.get_window('address:' .. address), hl.get_active_window()
        if new and new.workspace and active and active.address == address then make_room(new) end
    end, { timeout = 1, type = 'oneshot' })
end)
hl.on('window.active', function(w)
    if not w or (w.fullscreen or 0) == 0 then return end
    local address = w.address
    hl.timer(function()
        local now = hl.get_active_window()
        if now and now.address == address then cover(now) end
    end, { timeout = 1, type = 'oneshot' })
end)

function M.add(monitor)
    local mon = hl.get_monitor(monitor)
    if not mon then return end
    local list, added = groups(), {}
    local number = #list > 0 and list[#list].number + 1 or 1
    for _, output in ipairs(hl.get_monitors()) do
        local id = next_id()
        register(id, output.name, number)
        table.insert(added, id)
    end
    if not save() then
        for _, id in ipairs(added) do rules[id]:set_enabled(false); rules[id] = nil; desktops[id] = nil end
        return
    end
    for _, id in ipairs(added) do if desktops[id].monitor == mon.name then return id end end
end
function M.focus(id)
    id = tonumber(id)
    local g = group_for(id)
    if not g then return end
    current_group = g.number
    local preferred = desktops[id].monitor
    syncing = true
    for name, part in pairs(g.spaces) do
        local mon = name ~= preferred and hl.get_monitor(name)
        if mon and not reserved(mon.active_workspace) then hl.dispatch(hl.dsp.focus({ workspace = tostring(part) })) end
    end
    hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
    syncing = false
end
-- Le bureau courant tel qu'il apparaît sur un écran donné.
function M.part(monitor)
    local _, by_number = groups()
    local g = by_number[current_group]
    return g and g.spaces[monitor]
end
function M.remove(id)
    local g = group_for(id)
    local list = groups()
    if not g or #list < 2 or g.number == list[1].number then return end
    local fallback = list[1]
    for _, candidate in ipairs(list) do if candidate.number < g.number then fallback = candidate end end
    local removed, was_active = {}, false
    local focused = hl.get_active_monitor()
    local preferred = focused and fallback.spaces[focused.name]
    for name, part in pairs(g.spaces) do
        removed[part] = desktops[part]; desktops[part] = nil
        local ws = hl.get_workspace(tostring(part))
        if ws and ws.active then
            was_active = true
            if not preferred then preferred = fallback.spaces[name] end
        end
    end
    if not save() then for part, d in pairs(removed) do desktops[part] = d end; return end
    -- Move windows instead of closing them; hidden windows keep their screen.
    for _, w in ipairs(hl.get_windows()) do
        local hidden = w.workspace and (tonumber(w.workspace.name:match('^special:macdesktop%-(%d+)$')) or parked(w.workspace))
        local d = w.workspace and removed[w.workspace.id] or removed[hidden]
        local home = d and fallback.spaces[d.monitor]
        -- Une application en plein écran le reste, de côté : elle ne prend pas la place de celle du bureau d'arrivée.
        if home then move(w, w.fullscreen == 2 and aside(home, w) or home, false) end
    end
    for part in pairs(removed) do if rules[part] then rules[part]:set_enabled(false); rules[part] = nil end end
    if was_active and preferred then M.focus(preferred) end
end
local function adjacent(direction)
    local mon = hl.get_active_monitor()
    local current = mon and mon.active_workspace and group_for(mon.active_workspace.id)
    if not current then return end
    local list = groups()
    for i, g in ipairs(list) do
        if g.number == current.number then
            local target = list[i + direction]
            return target and target.spaces[mon.name]
        end
    end
end
function M.step(direction)
    local id = adjacent(direction)
    if id then M.focus(id) end
end
function M.move_step(direction)
    local w, id = hl.get_active_window(), adjacent(direction)
    if w and id then M.move(w.address, id) end
end
function M.reveal(id)
    local g = group_for(id)
    if not g then return end
    local hidden = {}
    for _, part in pairs(g.spaces) do hidden['special:macdesktop-' .. part] = part end
    for _, w in ipairs(hl.get_windows()) do
        if w.workspace and hidden[w.workspace.name] then move(w, hidden[w.workspace.name], false) end
    end
end
function M.desktop()
    local ws = hl.get_active_workspace()
    local g = normal(ws) and group_for(ws.id)
    if not g then return end
    local parts, hidden = {}, {}
    for _, part in pairs(g.spaces) do parts[part] = true; hidden['special:macdesktop-' .. part] = true end
    for _, w in ipairs(hl.get_windows()) do
        if w.workspace and hidden[w.workspace.name] then M.reveal(ws.id); return end
    end
    for _, w in ipairs(hl.get_windows()) do
        if w.workspace and parts[w.workspace.id] and not w.pinned then move(w, 'special:macdesktop-' .. w.workspace.id, false) end
    end
end
-- Ramener une fenêtre devant, d'où qu'elle vienne. whole_app : toutes les fenêtres de l'application passent devant (Super + Tab).
function M.activate(address, whole_app)
    local w = hl.get_window('address:' .. address)
    if not w or not w.workspace then return end
    local origin, asleep = tonumber(w.workspace.name:match('^special:macdesktop%-(%d+)$')), parked(w.workspace)
    if origin then M.reveal(origin)
    elseif asleep and desktops[asleep] then unpark(w.workspace, asleep)
    elseif w.workspace.special then
        local mon = w.monitor or hl.get_active_monitor()
        local target = mon and M.part(mon.name)
        if target then move(w, target, false) end
    end
    if not w.workspace then return end
    M.focus(w.workspace.id)
    make_room(w)
    if whole_app and (w.fullscreen or 0) == 0 and w.class ~= '' then
        for _, other in ipairs(hl.get_windows()) do
            if other.class == w.class and other.floating and other.address ~= w.address and other.workspace
                and other.workspace.id and other.workspace.id == w.workspace.id then
                hl.dispatch(hl.dsp.window.alter_zorder({ mode = 'top', window = selector(other) }))
            end
        end
    end
    hl.dispatch(hl.dsp.focus({ window = selector(w) }))
    hl.dispatch(hl.dsp.window.bring_to_top())
    cover(w)
end
function M.minimize(address)
    local w = hl.get_window('address:' .. address)
    if not w or not w.workspace then return end
    if w.fullscreen == 2 then hl.dispatch(hl.dsp.window.fullscreen({ window = selector(w), mode = 'fullscreen', action = 'unset' })) end
    move(w, 'special:minimized', false)
end
-- Menu de placement d'une fenêtre (clic droit sur sa barre). before : place d'avant, pour « Taille précédente ».
local before = {}
local PARTS = { left = { 0, 0, .5, 1 }, right = { .5, 0, .5, 1 }, top = { 0, 0, 1, .5 }, bottom = { 0, .5, 1, .5 },
    topleft = { 0, 0, .5, .5 }, topright = { .5, 0, .5, .5 }, bottomleft = { 0, .5, .5, .5 }, bottomright = { .5, .5, .5, .5 } }
local function place(w, x, y, width, height)
    hl.dispatch(hl.dsp.window.resize({ window = selector(w), x = math.floor(width), y = math.floor(height) }))
    hl.dispatch(hl.dsp.window.move({ window = selector(w), x = math.floor(x), y = math.floor(y) }))
end
-- Ce que « Taille précédente » peut défaire : full (agrandie ou plein écran), placed (moitié ou quart), ou rien.
local function arranged(w) return (w.fullscreen or 0) > 0 and 'full' or before[w.address] and 'placed' or '' end
-- Ouvre le menu sous la souris, pour la fenêtre dont la barre vient d'être cliquée (hyprbars la sélectionne avant).
function M.menu()
    local w, c = hl.get_active_window(), hl.get_cursor_pos()
    if w and c then hl.dispatch(hl.dsp.event(string.format('macshell-menu,%s,%.0f,%.0f,%s', w.address, c.x, c.y, arranged(w)))) end
end
function M.arrange(address, where)
    local w = hl.get_window('address:' .. address)
    if not w or not w.monitor then return end
    local part = PARTS[where]
    if where == 'fill' or where == 'full' then
        hl.dispatch(hl.dsp.focus({ window = selector(w) }))
        hl.dispatch(hl.dsp.window.fullscreen({ window = selector(w), mode = where == 'fill' and 'maximized' or 'fullscreen', action = 'set' }))
        return
    end
    if not part and where ~= 'restore' then return end
    local was_full = (w.fullscreen or 0) > 0
    if was_full then hl.dispatch(hl.dsp.window.fullscreen({ window = selector(w), mode = w.fullscreen == 1 and 'maximized' or 'fullscreen', action = 'unset' })) end
    if where == 'restore' then
        local b = before[w.address]
        if b and not was_full then place(w, b[1], b[2], b[3], b[4]); before[w.address] = nil end
        return
    end
    if not w.floating then hl.dispatch(hl.dsp.window.float({ window = selector(w), action = 'set' })) end
    before[w.address] = before[w.address] or { w.at.x, w.at.y, w.size.x, w.size.y }
    local mon, gap, title = w.monitor, 4, hl.plugin and hl.plugin.hyprbars and 30 or 0
    local turned = mon.transform % 2 == 1
    local width = (turned and mon.height or mon.width) / mon.scale - mon.reserved.left - mon.reserved.right - gap
    local height = (turned and mon.width or mon.height) / mon.scale - mon.reserved.top - mon.reserved.bottom - gap
    place(w, mon.x + mon.reserved.left + gap + part[1] * width, mon.y + mon.reserved.top + gap + title + part[2] * height,
        part[3] * width - gap, part[4] * height - gap - title)
    hl.dispatch(hl.dsp.focus({ window = selector(w) }))
end
hl.on('window.close', function(w) if w then before[w.address] = nil end end)
function M.move(address, id)
    local w = hl.get_window('address:' .. address)
    local target = hl.get_workspace(tostring(id))
    if not w or not normal(target) or not desktops[tonumber(id)] then return end
    if w.fullscreen == 2 then hl.dispatch(hl.dsp.window.fullscreen({ window = selector(w), mode = 'fullscreen', action = 'unset' })) end
    move(w, id, false)
end
-- Reject native workspaces that did not come from the saved list or the + button.
-- Also return legacy automatic fullscreen Spaces without closing their windows.
local function reconcile()
    local list, by_number = groups()
    for _, ws in ipairs(hl.get_workspaces()) do
        if not ws.special and not reserved(ws) and not desktops[ws.id] and ws.monitor then
            local g = group_for(fs_origin(ws)) or by_number[current_group] or list[1]
            local target = g and g.spaces[ws.monitor.name]
            if target then
                local was_active, name = ws.active, ws.name
                for _, w in ipairs(hl.get_windows()) do
                    if w.workspace and w.workspace.name == name then
                        local full = w.fullscreen == 2
                        move(w, target, false)
                        if full and w.fullscreen ~= 2 then
                            hl.dispatch(hl.dsp.window.fullscreen({ window = selector(w), mode = 'fullscreen', action = 'set' }))
                        end
                    end
                end
                if was_active then M.focus(target) end
            end
        end
    end
end
local queued = false
local function reconcile_later()
    if queued then return end
    queued = true
    hl.timer(function() queued = false; reconcile() end, { timeout = 60, type = 'oneshot' })
end
hl.on('workspace.active', function(ws)
    if syncing or not ws or ws.special or reserved(ws) then return end
    if desktops[ws.id] then M.focus(ws.id) else reconcile_later() end
end)
hl.on('workspace.created', reconcile_later)
hl.on('window.open', reconcile_later)
hl.on('window.move_to_workspace', reconcile_later)
hl.on('monitor.added', function() hl.timer(complete_groups, { timeout=200, type='oneshot' }) end)
reconcile_later()
local function json_string(value)
    return '"' .. (value or ''):gsub('[%z\1-\31\\"]', function(c)
        if c == '\\' then return '\\\\' end
        if c == '"' then return '\\"' end
        return string.format('\\u%04x', c:byte())
    end) .. '"'
end
hl.on('window.close', function(w)
    if w then attached[w.address] = nil end
    -- socket2's closewindow arrives after removal; send the final geometry while it still exists.
    if w and w.floating and w.workspace and not w.workspace.special and w.monitor then
        local payload = string.format('{"class":%s,"title":%s,"at":[%.0f,%.0f],"size":[%.0f,%.0f],"monitor":%s,"fullscreen":%d}',
            json_string(w.class), json_string(w.title), w.at.x, w.at.y, w.size.x, w.size.y, json_string(w.monitor.name), w.fullscreen or 0)
        hl.dispatch(hl.dsp.event('macshell-window-close,' .. payload))
    end

end)

hl.config({ general = { resize_on_border = true, extend_border_grab_area = 6, hover_icon_on_border = true }, decoration = { dim_inactive = false }, misc = { focus_on_activate = false, mouse_move_focuses_monitor = false },
    -- Survoler ne sélectionne rien, ni fenêtre ni écran ; la molette agit sur la fenêtre survolée ; fermer rend la main à la précédente.
    input = { follow_mouse = 2, float_switch_override_focus = 0, focus_on_close = 2 }, gestures = { workspace_swipe_create_new = false } })
-- Games retain their own sizing and fullscreen requests.
-- Pas de « center » : il arrachait les menus de Steam et les dialogues à leur fenêtre. Hyprland centre déjà les autres.
o.window({ class = 'negative:^(steam_app_.*|.*\\.exe|gamescope|wine64-preloader|wine-preloader)$' }, { float = true })
hl.layer_rule({ name = 'macspaces', match = { namespace = 'macspaces' }, no_anim = true })
for _, key in ipairs({ 'CTRL + LEFT', 'CTRL + RIGHT', 'F11', 'SUPER + D', 'SUPER + F3' }) do hl.unbind(key) end
o.bind('CTRL + LEFT', 'Bureau précédent sur tous les écrans', function() M.step(-1) end)
o.bind('CTRL + RIGHT', 'Bureau suivant sur tous les écrans', function() M.step(1) end)
o.bind('SUPER + D', 'Afficher ou restaurer le bureau', M.desktop)
o.bind('SUPER + F3', 'Afficher ou restaurer le bureau', M.desktop)
o.bind('CTRL + UP', 'Mission Control', 'qs -c MacShell ipc call spaces toggleMission')
o.bind('F3', 'Mission Control', 'qs -c MacShell ipc call spaces toggleMission')
o.bind('CTRL + DOWN', "Fenêtres de l’application", 'qs -c MacShell ipc call spaces toggleExpose')
hl.gesture({ fingers = 3, direction = 'horizontal', action = 'workspace' })
hl.gesture({ fingers = 3, direction = 'up', action = function() hl.exec_cmd('qs -c MacShell ipc call spaces open') end })
hl.gesture({ fingers = 3, direction = 'down', action = function() hl.exec_cmd('qs -c MacShell ipc call spaces close') end })
