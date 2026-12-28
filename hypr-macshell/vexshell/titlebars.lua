-- The plugin is loaded after startup; loading a binary during config parsing hangs Hyprland.
if hl.plugin and hl.plugin.hyprbars then
    hl.config({ plugin = { hyprbars = {
        bar_height = 30, bar_color = 'rgba(1c1c1ee6)', bar_blur = true,
        ['col.text'] = 'rgba(f5f5f7cc)', bar_text_font = 'Inter', bar_text_size = 11,
        bar_text_weight = 'medium', bar_text_align = 'center',
        bar_buttons_alignment = 'left', bar_padding = 14, bar_button_padding = 8,
        bar_part_of_window = true, bar_precedence_over_border = true,
        icon_on_hover = true, inactive_button_color = 'rgba(ffffff33)',
        -- action ajoutée à hyprbars pour MacShell (~/.local/share/macshell/hyprbars-source) : le menu MacWindowMenu.qml
        on_right_click = [[hyprctl eval 'macspaces.menu()']],
        on_double_click = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
    } } })
    hl.plugin.hyprbars.add_button({ bg_color = 'rgb(ff5f57)', fg_color = 'rgba(000000e6)', size = 13, icon = '×', action = [[hyprctl dispatch 'hl.dsp.window.close()']] })
    hl.plugin.hyprbars.add_button({ bg_color = 'rgb(febc2e)', fg_color = 'rgba(000000e6)', size = 13, icon = '−', action = [[hyprctl eval 'local w=hl.get_active_window(); if w then macspaces.minimize(w.address) end']] })
    hl.plugin.hyprbars.add_button({ bg_color = 'rgb(28c840)', fg_color = 'rgba(000000e6)', size = 13, icon = '+', action = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })']] })
    -- MacShell's own windows already draw these three controls.
    o.window({ class = 'org.quickshell', title = '^(macshell Settings|About.*|Clock)$' }, { ['hyprbars:no_bar'] = true })
end
hl.on('hyprland.start', function() hl.exec_cmd('sh ' .. os.getenv('HOME') .. '/.config/hypr-macshell/vexshell/titlebars.sh') end)

-- Floating windows must keep their titlebar below the menu bar, including while moving.
-- Vérifié à chaque image pendant un déplacement, sept fois par seconde sinon.
local clamp, seen = nil, ''
local function keep_below_bar()
    local active = hl.get_active_window()
    local now = active and string.format('%s %d %d %d %d', active.address, active.at.x, active.at.y, active.size.x, active.size.y) or ''
    if clamp then clamp:set_timeout(now == seen and 140 or 16) end
    seen = now
    for _, w in ipairs(hl.get_windows()) do
        local mon = w.monitor
        if w.mapped and w.floating and w.workspace and not w.workspace.special and mon
            and (w.fullscreen or 0) == 0 then
            local own_bar = w.class == 'org.quickshell' and
                (w.title == 'macshell Settings' or w.title == 'Clock' or (w.title or ''):match('^About'))
            local titlebar = hl.plugin and hl.plugin.hyprbars and not own_bar and 30 or 0
            local reserved = mon.reserved
            local top = mon.y + reserved.top + titlebar
            local height = (mon.transform % 2 == 1 and mon.width or mon.height) / mon.scale
            local max_height = math.max(1, math.floor(height - reserved.top - reserved.bottom - titlebar))
            local x, y = w.at.x, math.max(w.at.y, top)
            if w.size.y > max_height then
                hl.dispatch(hl.dsp.window.resize({ window = 'address:' .. w.address, x = w.size.x, y = max_height }))
                hl.dispatch(hl.dsp.window.move({ window = 'address:' .. w.address, x = x, y = y }))
            elseif w.at.y < top then
                hl.dispatch(hl.dsp.window.move({ window = 'address:' .. w.address, x = x, y = y }))
            end
        end
    end
end
clamp = hl.timer(keep_below_bar, { timeout = 140, type = 'repeat' })

hl.layer_rule({ name = 'macwindowmenu', match = { namespace = 'macwindowmenu' }, blur = true, ignore_alpha = 0.3, no_anim = true })
