local home = os.getenv("HOME")
package.path = home .. "/.config/lvim/lua/?.lua;" .. package.path
local pal = require("user.palette")

local function rgba(hex, alpha)
    return ("rgba(%s%s)"):format((hex:gsub("#", "")):lower(), alpha)
end

local terminal    = "alacritty"
local fileManager = "nautilus --new-window"
local menu        = "rofi -show drun"
local mainMod     = "SUPER"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.0 })

local internal_outputs, internal_off, pending = {}, nil, false

local function apply_monitors()
    pending = false
    local has_external, discovered = false, false
    for _, m in ipairs(hl.get_monitors()) do
        if m.name:find("^eDP") or m.name:find("^LVDS") or m.name:find("^DSI") then
            if not internal_outputs[m.name] then
                internal_outputs[m.name] = true
                discovered = true
            end
        elseif not (m.name:find("^FALLBACK") or m.name:find("^HEADLESS")) then
            has_external = true
        end
    end

    if internal_off == has_external and not discovered then return end
    internal_off = has_external

    for name in pairs(internal_outputs) do
        hl.monitor({
            output = name,
            mode = "preferred",
            position = "auto",
            scale = 1.5,
            disabled = has_external,
        })
    end
end

local function sync_monitors()
    if pending then return end
    pending = true
    hl.timer(apply_monitors, { timeout = 250, type = "oneshot" })
end

hl.on("monitor.added", sync_monitors)
hl.on("monitor.removed", sync_monitors)
apply_monitors()

hl.env("PATH", home .. "/.local/bin:/usr/local/bin:/usr/bin")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct")

hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("waybar")
    hl.exec_cmd("systemctl --user start swaync")
    hl.exec_cmd(home .. "/.hyprland/nightshift.sh")
    hl.exec_cmd("hypridle")
    hl.exec_cmd(home .. "/.hyprland/start_slack.sh")
    hl.exec_cmd("/usr/bin/thunderbird", { workspace = "special:mail silent" })
end)

hl.exec_cmd("sh -c 'echo $HYPRLAND_INSTANCE_SIGNATURE > " .. home .. "/.config/hypr/hyprland_signature.txt'")

local tiles, main_side = {}, {}
local tiles_before_drag

local function swap_windows(a, b)
    -- a swap moves the cursor, which could change the focus
    hl.config({ cursor = { no_warps = true } })
    hl.dispatch(hl.dsp.window.swap({ window = "address:" .. a, target = "address:" .. b }))
    hl.config({ cursor = { no_warps = false } })
end

-- when one of four windows goes away, the one sharing its half takes the whole half
local function fill_gap(ws_id, before)
    local now, left = tiles[ws_id], {}
    if not now or #now ~= 3 then return end
    for _, slot in ipairs(now) do
        if slot.address then left[slot.address] = true end
    end

    local gone
    for i, slot in ipairs(before) do
        if not left[slot.address] then
            if gone then return end
            gone = i
        end
    end
    if not gone then return end

    local main_half = gone == 1 or gone == 4
    local order = { before[5 - gone], before[main_half and 2 or 1], before[main_half and 3 or 4] }
    if not main_half then main_side[ws_id] = main_side[ws_id] == "left" and "right" or "left" end

    local current = { now[1].address, now[2].address, now[3].address }
    for i = 1, 2 do
        local want = order[i].address
        if current[i] ~= want then
            swap_windows(current[i], want)
            for j = i + 1, 3 do
                if current[j] == want then current[j] = current[i] end
            end
            current[i] = want
        end
    end
end

hl.layout.register("even_master", {
    recalculate = function(ctx)
        local targets, n = ctx.targets, #ctx.targets
        if n == 0 then return end

        local first = targets[1].window
        local ws_id = first and first.workspace and first.workspace.id

        if n <= 2 then
            if n == 1 and ws_id and not tiles_before_drag then main_side[ws_id] = nil end
            local main_left = main_side[ws_id] == "left"
            for i, t in ipairs(targets) do t:place(ctx:column(main_left and i or n - i + 1, n)) end
        elseif n == 4 then
            -- the fourth window splits the main one, the other two stay where they were
            local cells = main_side[ws_id] == "left" and { 1, 2, 4, 3 } or { 2, 1, 3, 4 }
            for i, t in ipairs(targets) do t:place(ctx:grid_cell(cells[i], 2, 2)) end
        else
            local main_width = n == 3 and 0.5 or 0.55
            local side = n == 3 and main_side[ws_id] or "right"
            local stack = ctx:split(ctx.area, side == "right" and "left" or "right", 1 - main_width)
            local h = stack.h / (n - 1)
            targets[1]:place(ctx:split(ctx.area, side, main_width))
            for i = 2, n do
                targets[i]:place({ x = stack.x, y = stack.y + (i - 2) * h, w = stack.w, h = h })
            end
        end

        if not ws_id then return end
        local before = tiles[ws_id]
        tiles[ws_id] = {}
        for i, t in ipairs(targets) do
            tiles[ws_id][i] = { address = t.window and t.window.address, box = t.box }
        end
        if n == 3 and before and #before == 4 and not tiles_before_drag then
            hl.timer(function() fill_gap(ws_id, before) end, { timeout = 1, type = "oneshot" })
        end
    end,
    layout_msg = function(ctx, msg)
        local side = msg:match("^mainside (%a+)$")
        if side ~= "left" and side ~= "right" then return "unknown message: " .. msg end
        local first = ctx.targets[1] and ctx.targets[1].window
        if #ctx.targets == 3 and first and first.workspace then main_side[first.workspace.id] = side end
        return true
    end,
})

local function swap_with_main()
    local w = hl.get_active_window()
    local slots = w and w.workspace and tiles[w.workspace.id]
    local main = slots and slots[1] and slots[1].address
    if main and not w.floating and main ~= w.address then
        hl.dispatch(hl.dsp.window.swap({ target = "address:" .. main }))
    end
end

-- a third window splits the window it was opened from; a small one is split by default
local function split_opener(win)
    if not win or not win.mapped or win.floating or not win.workspace then return end
    local ws_id = win.workspace.id
    local slots = tiles[ws_id]
    if not slots or #slots ~= 3 or slots[3].address ~= win.address then return end

    local main, other, focus = slots[1].address, slots[2].address, {}
    for _, w in ipairs(hl.get_workspace_windows(win.workspace)) do focus[w.address] = w.focus_history_id end
    if not focus[main] or not focus[other] or focus[main] > focus[other] then return end

    main_side[ws_id] = main_side[ws_id] == "left" and "right" or "left"
    swap_windows(main, other)
end

hl.on("window.open", function(win)
    hl.timer(function() split_opener(win) end, { timeout = 1, type = "oneshot" })
end)

local function slot_at(slots, pos)
    local best, best_dist
    for i, slot in ipairs(slots) do
        local b = slot.box
        local dx = math.max(b.x - pos.x, 0, pos.x - b.x - b.w)
        local dy = math.max(b.y - pos.y, 0, pos.y - b.y - b.h)
        local dist = dx * dx + dy * dy
        if not best or dist < best_dist then best, best_dist = i, dist end
    end
    return best
end

-- Hyprland re-adds a dropped window as the last tile, so put it where the cursor is instead
local function place_dropped(before)
    local w, pos = hl.get_active_window(), hl.get_cursor_pos()
    if not w or not pos or w.floating or not w.workspace then return end

    local slots, now = before[w.workspace.id], tiles[w.workspace.id]
    if not slots or not now or #slots ~= #now or now[#now].address ~= w.address then return end

    local from
    for i, slot in ipairs(slots) do
        if slot.address == w.address then from = i end
    end
    if not from then return end

    local function swap(a, b)
        hl.dispatch(hl.dsp.window.swap({ window = "address:" .. a, target = "address:" .. b }))
    end

    for i = #slots, from + 1, -1 do swap(w.address, slots[i].address) end

    local to = slot_at(slots, pos)
    if #slots == 3 and to ~= from and (from == 1 or to == 1) then
        local main = slots[1]
        if to == 1 then
            -- split the main window's half and give the other half to the remaining window
            swap(main.address, slots[from == 2 and 3 or 2].address)
            local want = pos.y < main.box.y + main.box.h / 2 and 2 or 3
            if want ~= from then swap(w.address, main.address) end
        end
        hl.dispatch(hl.dsp.layout("mainside " .. (slots[2].box.x < main.box.x and "left" or "right")))
    elseif to ~= from then
        swap(w.address, slots[to].address)
    end
    hl.dispatch(hl.dsp.cursor.move({ x = pos.x, y = pos.y }))
end

-- the bind runs once on press and once on release, after the window has been dropped
local function drag_window()
    local before = tiles_before_drag
    if not before then
        tiles_before_drag = {}
        for id, slots in pairs(tiles) do tiles_before_drag[id] = slots end
    end
    hl.dispatch(hl.dsp.window.drag())
    if before then
        tiles_before_drag = nil
        place_dropped(before)
    end
end

local max_tiles = 4

local function limit_tiles(win)
    if not win or not win.mapped or win.floating or not win.workspace then return end

    local tiles, others = 0, {}
    for _, w in ipairs(hl.get_workspace_windows(win.workspace)) do
        if w.mapped and not w.floating then
            local group = w.group
            if not group or group.current == w then tiles = tiles + 1 end
            if w ~= win and not (group and group == win.group) then table.insert(others, w) end
        end
    end
    if tiles <= max_tiles then return end

    table.sort(others, function(a, b) return a.focus_history_id < b.focus_history_id end)
    for _, w in ipairs(others) do
        if not (w.group and (w.group.locked or w.group.denied)) then
            if not w.group then
                hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. w.address }))
            end
            if w.group then
                w.group:add(win)
                return
            end
        end
    end
end

local function limit_tiles_soon(win)
    hl.timer(function() limit_tiles(win) end, { timeout = 1, type = "oneshot" })
end

hl.on("window.open", limit_tiles_soon)
hl.on("window.move_to_workspace", limit_tiles_soon)

local had_tabs = {}

local function tidy_groups()
    local seen = {}
    for _, w in ipairs(hl.get_windows()) do
        local addr, group = w.address, w.group
        if group and group.size > 1 then
            seen[addr] = true
        elseif group and had_tabs[addr] then
            hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. addr }))
        end
    end
    had_tabs = seen
end

local function tidy_groups_soon()
    hl.timer(tidy_groups, { timeout = 20, type = "oneshot" })
end

for _, event in ipairs({ "window.open", "window.close", "window.destroy", "window.active", "window.move_to_workspace" }) do
    hl.on(event, tidy_groups_soon)
end
tidy_groups_soon()

local function toggle_group()
    hl.dispatch(hl.dsp.group.toggle())
    tidy_groups()
end

-- Thunderbird quits when its main window closes, so hide that window instead
local function close_window()
    local w = hl.get_active_window()
    if w and w.class == "org.mozilla.Thunderbird" and w.initial_title == "Mozilla Thunderbird" then
        hl.dispatch(hl.dsp.window.move({ workspace = "special:mail", follow = false }))
    else
        hl.dispatch(hl.dsp.window.close())
    end
end

-- client = 0: apps aren't told they are fullscreen, so Chrome keeps its tabs and toolbar
local function toggle_fullscreen()
    local w = hl.get_active_window()
    if not w then return end
    local mode = w.fullscreen == 0 and 2 or 0
    hl.dispatch(hl.dsp.window.fullscreen_state({ internal = mode, client = 0 }))
end

local function toggle_float()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    limit_tiles_soon(hl.get_active_window())
end

hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 20,
        border_size = 2,
        col = {
            active_border = { colors = { rgba(pal.accent, "ee"), rgba(pal.teal, "ee") }, angle = 45 },
            inactive_border = rgba(pal.bg_alt, "aa"),
        },
        resize_on_border = false,
        allow_tearing = false,
        layout = "lua:even_master",
    },
    decoration = {
        rounding = 10,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        blur = { enabled = true, size = 3, passes = 1, vibrancy = 0.1696 },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    group = {
        col = {
            border_active = rgba(pal.yellow, "ee"),
            border_inactive = rgba(pal.mauve, "ee"),
            border_locked_active = rgba(pal.red, "ee"),
            border_locked_inactive = rgba(pal.red, "99"),
        },
        groupbar = {
            render_titles = false,
            indicator_height = 4,
            rounding = 2,
            round_only_edges = false,
            gaps_in = 8,
            gaps_out = 6,
            col = {
                active = rgba(pal.yellow, "ff"),
                inactive = rgba(pal.mauve, "ff"),
                locked_active = rgba(pal.red, "ff"),
                locked_inactive = rgba(pal.bg_alt, "99"),
            },
        },
    },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true, allow_session_lock_restore = true },
    input = {
        kb_layout = "us,cz",
        kb_variant = "",
        kb_model = "",
        kb_options = "grp:win_space_toggle",
        kb_rules = "",
        follow_mouse = 1,
        sensitivity = 0,
        numlock_by_default = true,
    },
    cursor = { no_hardware_cursors = 1, inactive_timeout = 1 },
    render = { cm_auto_hdr = 0 }, -- auto HDR shifts Chrome's colours in fullscreen
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up", action = function()
    hl.dispatch(hl.dsp.window.fullscreen({ action = "set" }))
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
    hl.dispatch(hl.dsp.window.fullscreen({ action = "unset" }))
end })

hl.curve("myBezier", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })

hl.animation({ leaf = "windows",     enabled = true, speed = 7,  bezier = "myBezier" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 7,  bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border",      enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8,  bezier = "default" })
hl.animation({ leaf = "fade",        enabled = true, speed = 7,  bezier = "default" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 6,  bezier = "default" })

hl.bind(mainMod .. " + D", hl.dsp.exec_cmd('nwg-drawer -fm "nautilus" -nocats -nofs -term "alacritty"'))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"))
hl.bind(mainMod .. " + M", toggle_fullscreen)
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("hyprpicker -a"))
hl.bind(mainMod .. " + Q", close_window)
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + V", toggle_float)

hl.bind(mainMod .. " + Return", swap_with_main)
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.layout("mainside left"))
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.layout("mainside right"))
hl.bind(mainMod .. " + G", toggle_group)
hl.bind(mainMod .. " + grave", hl.dsp.group.next())

hl.bind(mainMod .. " + SHIFT + G", hl.dsp.exec_cmd("gimp"))
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.exec_cmd("inkscape"))
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.exec_cmd("kicad"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("slack"))
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("Telegram"))

hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exit())
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("poweroff"))
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("reboot"))

hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,           hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key,   hl.dsp.window.move({ workspace = i, follow = true }))
end

hl.bind(mainMod .. " + TAB",        hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

hl.bind(mainMod .. " + mouse:272", drag_window,             { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("PRINT",         hl.dsp.exec_cmd("hyprshot -m output -m active"))
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd("hyprshot -m window"))
hl.bind("CTRL + PRINT",  hl.dsp.exec_cmd("hyprshot -m region"))

hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(home .. "/.local/bin/ddc-brightness down"), { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(home .. "/.local/bin/ddc-brightness up"),   { locked = true })
hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),                      { locked = true })
hl.bind("XF86AudioPlay",         hl.dsp.exec_cmd("playerctl play-pause"),                    { locked = true })
hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),                          { locked = true })
hl.bind("XF86AudioStop",         hl.dsp.exec_cmd("playerctl stop"),                          { locked = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),        { locked = true, repeating = true })
hl.bind(mainMod .. " + H",       hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),     { locked = true })
