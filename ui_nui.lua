--[[
    ui_nui.lua - Ailment's game window, drawn with nui (github.com/jintawk/nui).

    Ailment.lua builds a model of what to show and calls draw(model) every refresh:

        {title = 'Apex Bat', rows = {
            {name = 'Dia II', remains = 41.2, duration = 120, mine = true, color = 'FFFFFFFF'}, ...}}

    model = nil hides the window. Everything is laid out in Lua units; one unit is `f` window
    pixels (the game's UI scale by default, snapped to whole pixels with `crisp`). The saved spot
    is in UI pixels, the same space as the old text box, so switching between the two keeps it.
]]

local L = require('layer')
local U = {}

local floor, max, min = math.floor, math.max, math.min
local fmt = string.format

local PAD = 10       -- left / right inside the frame
local TOP = 18       -- frame top edge to the first row (room for the title)
local BOTTOM = 8
local GAP = 14       -- between a name and its timer
local GAUGE_H = 5
-- nui draws the frame's title the game's way, ending 47 px left of the right edge (ui.cpp). So the
-- window must be at least TITLE_LEFT + title + TITLE_END wide, or a long name starts at (or past)
-- the left edge (Valdimar's "Slaughterous Scorpion" screenshot, 2.10: width was title + 44).
local TITLE_END = 47   -- right edge to the title's end
local TITLE_LEFT = 24  -- left edge to the title's start at the least: clear of the frame's corner
local LAYER = 1

local COL = {
    label = 'C0C0C0FF',
    timer = 'C0C0C0FF',
    soon = 'FF8C8CFF',
    expired = '7F7F7FFF',
    none = 'A8A8A8FF',
    high = '7CD97CFF',
    mid = 'FFD98AFF',
    low = 'FF7C7CFF',
}

local s                 -- settings (whole table; the window's part is s.nui)
local hooks = {}
local nui               -- the module table from _ailment.dll, or nil
local load_err
local started, failed = false, false
local next_try, said_wait = 0, false
local f, uiscale = 1, 1
local screen_set = false
local next_check = 0
local wtype
local moji              -- body font advances, ASCII 0x20..0x7F
local wtitle            -- window-title font advances, same range
local last_text
local rect              -- {x, y, w, h} of the drawn window, Lua units
local drag              -- {dx, dy} while dragging
local last_model

------------------------------------------------------------------------------------------

local function load_dll()
    local ok, mod = pcall(function()
        local path = (windower.addon_path:gsub('\\', '/'))
        package.cpath = path .. 'libs/?.dll;' .. package.cpath
        return require('_ailment')
    end)
    if ok and type(mod) == 'table' then return mod end
    load_err = ok and 'not a module' or tostring(mod)
end

local function compute_scale()
    local ws = windower.get_windower_settings()
    local us = (ws.ui_x_res and ws.ui_x_res > 0) and ws.x_res / ws.ui_x_res or 1
    local n = s.nui
    local base
    if n.scale == 'one' then
        base = 1
    elseif tonumber(n.scale) then
        base = tonumber(n.scale)
    else
        base = us
    end
    base = base * (tonumber(n.size) or 100) / 100
    if n.crisp then base = max(1, floor(base + 0.5)) end
    return base, us, ws
end

local function apply_screen()
    local nf, us, ws = compute_scale()
    if nf ~= f or us ~= uiscale or not screen_set then
        f, uiscale, screen_set = nf, us, true
        nui.screen(ws.x_res, ws.y_res, true, f)
        last_text = nil
    end
end

local function measure(adv, str, fallback)
    if type(adv) ~= 'table' then return #str * fallback end
    local w = 0
    for i = 1, #str do
        local c = str:byte(i)
        w = w + (adv[(c >= 0x20 and c <= 0x7F) and (c - 0x1F) or 0] or fallback)
    end
    return w
end

local function text_w(str) return measure(moji, str, 7) end
local function title_w(str) return measure(wtitle, str, 7) end

local function ascii(str)
    return (tostring(str or ''):gsub('[^\32-\126]', '?'))
end

-- UI pixels <-> Lua units
local function to_lua(v) return v * uiscale / f end
local function to_ui(v) return v * f / uiscale end

-- The window's spot in UI pixels. Until it has been dragged (or set with pos) it opens where
-- the text box is, which config reloads per character at login.
local function spot()
    local p = s.nui.pos
    if p.x < 0 or p.y < 0 then
        return (s.pos and s.pos.x or 0), (s.pos and s.pos.y or 0)
    end
    return p.x, p.y
end

------------------------------------------------------------------------------------------
-- Docking (needs Nexus 1.1): Nexus tells us where the other addons' windows are, as boxes in
-- window pixels with room for the frame's title, the same way we report ours (nexus.box). Drag
-- Ailment near an edge of one and it snaps flush (corners line up when they're close); let go
-- and it's docked: from then on it follows that window. s.nui.dock = {to, side, off, rect}:
-- the window's name, which side of it Ailment sits on (top / bottom / left / right), how far
-- along that edge (Lua units), and which of its boxes (1 for most addons).
------------------------------------------------------------------------------------------

local SNAP = 10          -- Lua units: how close an edge has to be to snap

-- The boxes Nexus passes on are each window's frame plus room: 4 units each side and below, 16
-- above for the title (nexus.box, which every addon in the suite uses). Docking lines up the
-- frames themselves, so that room is taken off again: flush means frame touching frame.
local SIDE, TITLE, UNDER = 4, 16, 4

local function host_frame(H)
    return H[1] + SIDE * f, H[2] + TITLE * f, H[3] - 2 * SIDE * f, H[4] - (TITLE + UNDER) * f
end

local function host_box(d)
    local list = hooks.windows and hooks.windows() or {}
    local boxes = d and d.to ~= '' and list[d.to]
    return boxes and (boxes[tonumber(d.rect) or 1] or boxes[1])
end

-- Where Ailment goes for dock d, as Lua x, y, given its frame size (Lua units); nil when its host
-- isn't showing (then it stays where it is).
local function dock_place(d, w, h)
    local H = host_box(d)
    if not H then return nil end
    local hx, hy, hw, hh = host_frame(H)
    local mw, mh = w * f, h * f
    local gap, off = (tonumber(s.nui.dock_gap) or 0) * f, (tonumber(d.off) or 0) * f
    local fx, fy
    if d.side == 'top' then fx, fy = hx + off, hy - mh - gap
    elseif d.side == 'left' then fx, fy = hx - mw - gap, hy + off
    elseif d.side == 'right' then fx, fy = hx + hw + gap, hy + off
    else fx, fy = hx + off, hy + hh + gap end
    return floor(fx / f + 0.5), floor(fy / f + 0.5)
end

-- The nearest edge to snap to from Lua x, y (Ailment's frame w, h), or nil.
local function find_snap(lx, ly, w, h)
    local list = hooks.windows and hooks.windows() or {}
    local mx, my, mw, mh = lx * f, ly * f, w * f, h * f
    local reach = SNAP * f
    local best, best_d
    local function try(name, idx, side, dist, along_from, along_to, my_from, my_to, host_from, host_to)
        if dist > reach or along_to <= along_from - reach then return end   -- too far, or not side by side
        local off = (my_from - host_from) / f
        if math.abs(my_from - host_from) < reach then off = 0                         -- line up the near corner
        elseif math.abs(my_to - host_to) < reach then off = ((host_to - host_from) - (my_to - my_from)) / f end
        if not best_d or dist < best_d then
            best, best_d = {to = name, rect = idx, side = side, off = off}, dist
        end
    end
    for name, boxes in pairs(list) do
        for idx, H in ipairs(boxes) do
            local hx, hy, hw, hh = host_frame(H)
            local ox1, ox2 = max(mx, hx), min(mx + mw, hx + hw)       -- overlap left-right
            local oy1, oy2 = max(my, hy), min(my + mh, hy + hh)       -- overlap up-down
            try(name, idx, 'bottom', math.abs(my - (hy + hh)), ox1, ox2, mx, mx + mw, hx, hx + hw)
            try(name, idx, 'top', math.abs((my + mh) - hy), ox1, ox2, mx, mx + mw, hx, hx + hw)
            try(name, idx, 'right', math.abs(mx - (hx + hw)), oy1, oy2, my, my + mh, hy, hy + hh)
            try(name, idx, 'left', math.abs((mx + mw) - hx), oy1, oy2, my, my + mh, hy, hy + hh)
        end
    end
    return best
end

local function docked()
    local d = s.nui.dock
    return d and d.to and d.to ~= '' and d or nil
end

function U.dock_status()
    local d = docked()
    if not d then return nil end
    return d, host_box(d) ~= nil
end

local function fmt_time(r)
    r = math.ceil(r)
    if r >= 60 then return fmt('%d:%02d', floor(r / 60), r % 60) end
    return fmt('%d', r)
end

local function frac_colour(frac)
    if frac > 0.5 then return COL.high end
    if frac > 0.2 then return COL.mid end
    return COL.low
end

------------------------------------------------------------------------------------------

function U.init(settings, h)
    s, hooks = settings, h or {}
    nui = load_dll()
    if not nui then
        failed = true
        if s.nui.ui == 'nui' then
            log('libs/_ailment.dll isn\'t built or didn\'t load: using the text box. '
                .. 'See README.md, "Building the DLL".')
        end
    end
end

function U.usable()
    return nui ~= nil and not failed
end

function U.tick(t)
    if not nui or failed then return end
    if not started then
        if t < next_try then return end
        local ok, msg, retry = nui.start()
        if ok then
            started = true
            local m = nui.metrics and nui.metrics()
            moji = m and m.moji
            wtitle = m and m.wtitle
            wtype = nil
            screen_set = false
            apply_screen()
        elseif retry then
            next_try = t + retry / 1000
            if not said_wait then
                said_wait = true
                log('Waiting for the game\'s renderer before drawing the window...')
            end
        else
            failed = true
            if hooks.on_fail then hooks.on_fail(msg) end
        end
        return
    end
    if t >= next_check then
        next_check = t + 2
        apply_screen()
        local wt = nui.wtread()
        if wt and wt ~= wtype then
            wtype = wt
            nui.wintype(wt)
            last_text = nil
        end
    end
end

-- What the game is doing that the window should stay out of (2.7): a cutscene or an NPC
-- conversation (status 4), a game menu open (main menu, items, equipment, trades, shops...),
-- or zoning (no player yet). The text box uses it too.
-- 2.8: the game reports a menu as open while you fight (Valdimar's Locus Dire Bat, 2.7 hid the
-- window for the whole fight), so the menu check is skipped while engaged (status 1).
-- Returns the reason as a second value, for //ail ui.
-- Zoning (2.9): Windower still hands out the old player while the next zone loads, so the
-- window stayed up zoning into the Mog House. Zoning starts at the game's zone-out request
-- (outgoing 0x00D) or the server's answer (incoming 0x00B) and ends once your character is
-- in the new zone (a minute at most, in case a packet is missed).
local zoning_since

function U.zone_out()
    zoning_since = os.clock()
end

U.testing = false      -- set by Ailment.lua while //ail test runs: shows in the Mog House too

local function zoning()
    if not zoning_since then return false end
    local me = windower.ffxi.get_mob_by_target and windower.ffxi.get_mob_by_target('me')
    if (me and os.clock() - zoning_since > 3) or os.clock() - zoning_since > 60 then
        zoning_since = nil
        return false
    end
    return true
end

function U.game_hidden()
    local p = windower.ffxi.get_player()
    if not p or zoning() then return true, 'zoning' end
    if s.nui.hide_in_mog_house and not U.testing then
        local info = windower.ffxi.get_info()
        if info and info.mog_house then return true, 'in the Mog House' end
    end
    if s.nui.hide_in_cutscene and p.status == 4 then return true, 'cutscene or NPC conversation' end
    if s.nui.hide_in_menus and p.status ~= 1 then
        local info = windower.ffxi.get_info()
        if info and info.menu_open then return true, 'a game menu is open' end
    end
    return false
end

function U.hidden_line()
    local p = windower.ffxi.get_player() or {}
    local info = windower.ffxi.get_info() or {}
    local h, why = U.game_hidden()
    return fmt('Player status %s, game says menu open: %s. %s', tostring(p.status),
        tostring(info.menu_open), h and ('Hidden now: ' .. why .. '.') or 'Not hidden by the game.')
end

local function hidden()
    if not s.nui.visible then return true end
    return U.game_hidden()
end

local function remove()
    if started and last_text ~= false then nui.layer(LAYER) end
    last_text = false
    rect = nil
end

function U.clear()
    if started then remove() end
end

local function build(model)
    local n = s.nui
    local line = tonumber(n.spacing) or 16
    local bars = n.bars and s.timers
    local rows = model.rows

    -- Width: the setting, or wider when the title or a name and its timer need it. A timer's
    -- room is measured at its full duration (the widest it gets, 12:00 for Full Break), so the
    -- window doesn't change width as timers count down.
    local title = ascii(model.title):sub(1, 32)
    local w = max(n.width, TITLE_LEFT + title_w(title) + TITLE_END)
    for _, r in ipairs(rows) do
        local tw = 0
        if r.tag then
            tw = text_w(r.tag)
        elseif s.timers and r.remains then
            tw = text_w((s.overtime and '+' or '') .. fmt_time(math.max(r.duration or 0, r.remains or 0, r.over or 0)))
        end
        w = max(w, PAD * 2 + text_w(ascii(r.name)) + GAP + tw)
    end
    w = floor(w + 0.5)

    local rowh = function(r) return line + ((bars and r.duration) and (GAUGE_H + 2) or 0) end
    local h = TOP + BOTTOM
    if #rows == 0 then
        h = h + line
    else
        for _, r in ipairs(rows) do h = h + rowh(r) end
    end

    local x, y
    local d = not drag and docked()
    if d then x, y = dock_place(d, w, h) end
    if x then
        -- docked: follow the host, and keep the spot so an undock leaves the window here
        n.pos.x, n.pos.y = floor(to_ui(x) + 0.5), floor(to_ui(y) + 0.5)
    else
        local px, py = spot()
        x, y = floor(to_lua(px) + 0.5), floor(to_lua(py) + 0.5)
    end
    local b = L.new()
    b:window(x, y, w, h, title)

    local left, right = x + PAD, x + w - PAD
    local cy = y + TOP

    if #rows == 0 then
        if not model.blank and s.nui.empty then b:text(left, cy, 'No debuffs', COL.none) end
    end

    for _, r in ipairs(rows) do
        local name = ascii(r.name)
        local expired = r.remains and r.remains <= 0
        -- flashing in its last seconds: bright red, then dim, four times a second
        local flash = r.flash == 'on' and COL.soon or (r.flash == 'off' and COL.expired) or nil
        if r.tag then         -- immune / resisted: greyed, the word on the right
            b:text(left, cy, name, COL.expired)
            b:text(right - text_w(r.tag), cy, r.tag, COL.expired)
        else
            b:text(left, cy, name, flash or (expired and COL.expired) or r.color)
        end
        if s.timers and r.remains then
            local str = expired and (r.over and ('+' .. fmt_time(r.over)) or '--') or fmt_time(r.remains)
            local col = flash or (expired and COL.expired) or (r.remains <= 10 and COL.soon or COL.timer)
            b:text(right - text_w(str), cy, str, col)
        end
        if bars and r.duration then
            -- rounded to whole screen pixels, so the layer only changes when the gauge visibly does
            local px_w = (w - PAD * 2) * f
            local frac = max(0, min(1, (r.remains or 0) / r.duration))
            frac = floor(frac * px_w + 0.5) / px_w
            b:gauge(left, cy + line - 1, w - PAD * 2, GAUGE_H, frac, frac_colour(frac))
        end
        cy = cy + rowh(r)
    end

    rect = {x = x, y = y, w = w, h = h}
    return b:out()
end

function U.draw(model)
    if not started then return end
    last_model = model
    if not model or hidden() or (#model.rows == 0 and not s.nui.empty and not s.nui.always) then
        if not drag then remove() end
        return
    end
    local text = build(model)
    if text ~= last_text then
        local ok, err = nui.layer(LAYER, 0, text)
        if not ok and err then
            windower.add_to_chat(167, 'Ailment: nui refused the layer: ' .. tostring(err))
        end
        last_text = text
    end
end

-- Windower mouse event: 0 move, 1/2 left down/up, 3/4 right down/up, 5/6 middle down/up
function U.mouse(type, mx, my, blocked)
    if not started or blocked then return end
    local n = s.nui
    local ux, uy = mx, my
    if n.mouse ~= 'ui' then ux, uy = mx / uiscale, my / uiscale end
    local lx, ly = to_lua(ux), to_lua(uy)

    if drag then
        if type == 0 then
            local nx, ny = lx - drag.dx, ly - drag.dy
            drag.snap, drag.moved = nil, true
            if n.dock_snap and rect then
                local cand = find_snap(nx, ny, rect.w, rect.h)
                if cand then
                    local sx, sy = dock_place(cand, rect.w, rect.h)
                    if sx then nx, ny, drag.snap = sx, sy, cand end
                end
            end
            n.pos.x = floor(to_ui(nx) + 0.5)
            n.pos.y = floor(to_ui(ny) + 0.5)
            U.draw(last_model)
            return true
        elseif type == 2 then
            local was = docked()
            if drag.snap then
                local c = drag.snap
                n.dock = {to = c.to, side = c.side, off = c.off, rect = c.rect}
                if hooks.on_dock and not (was and was.to == c.to and was.side == c.side) then hooks.on_dock(n.dock) end
            elseif was and drag.moved then
                n.dock = {to = '', side = 'bottom', off = 0, rect = 1}
                if hooks.on_dock then hooks.on_dock(nil) end
            end
            drag = nil
            if hooks.save then hooks.save() end
            return true
        end
        return true
    end

    if not rect then return end
    local inside = lx >= rect.x and lx < rect.x + rect.w and ly >= rect.y and ly < rect.y + rect.h
    if not inside then return end
    if type == 1 and not n.locked then
        drag = {dx = lx - rect.x, dy = ly - rect.y, moved = false}
        return true
    end
    if type >= 1 and type <= 6 then return true end   -- clicks on the window don't reach the game
end

-- For Nexus: the nui module while it's drawing, and the window's box in window pixels.
function U.module()
    return (started and not failed) and nui or nil
end

function U.rect()
    return rect, f
end

function U.status_line()
    if not nui then return 'nui DLL not loaded' .. (load_err and (': ' .. load_err) or '') .. '.' end
    if failed then return 'nui failed to start.' end
    if not started then return 'nui is waiting for the game\'s renderer.' end
    local st = nui.status()
    return fmt('nui %s: %s', tostring(nui.version and nui.version() or '?'),
        tostring(st.describe or st.message or st.hook_state))
end

function U.scale_line()
    if not started then return 'nui not running' end
    return fmt('%g window pixels per unit, UI scale %g', f, uiscale)
end

function U.unload()
    if nui and started then
        nui.stop()
        started = false
    end
end

return U
