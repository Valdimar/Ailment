--[[
    ail_debug.lua - //ail debug: shows, in chat and in data/debug/ailment_<date>_<time>_<zone>.log
    (one file per //ail debug, named when it starts), every action
    that involves you or your target, what the game said about it (message id and text, param),
    and what Ailment did with it (tracked, removed, or nothing and why).

    //ail debug        on / off
    //ail debug all    also melee hits, ranged attacks, mob TP moves and "starts casting" lines

    Ailment.lua calls before(act) and after(act) around its own handling of each 0x028 action,
    and message(arr) / message_after(arr) around each 0x029 message, and diffs what it tracks.
]]

local D = {on = false, all = false, quiet = false}

-- What landed but wasn't tracked this session: ["<kind>: <name>"] = count (shown at //ail debug off)
local missed = {}

local ctx            -- set by setup: {is_ja_msg, tracked_ws, tracked_ja}
local file, file_name
local snapshot = {}

local CAT = {
    [1] = 'melee', [2] = 'ranged', [3] = 'ws/ability', [4] = 'spell', [5] = 'item',
    [6] = 'ability', [7] = 'ws start', [8] = 'cast start', [9] = 'item start', [11] = 'mob move',
    [12] = 'ranged start', [13] = 'pet', [14] = 'step/flourish', [15] = 'rune',
}
-- 0x029 messages whose param is a status: wears off (64, 204, 206, 350, 531), "effect disappears"
-- (159, 168), "time left" (202) and "not enough TP for" (192 names an ability, not a status).
local STATUS_MSGS = {[64] = true, [159] = true, [168] = true, [202] = true, [204] = true,
    [206] = true, [350] = true, [531] = true}
local QUIET = {[1] = true, [2] = true, [7] = true, [8] = true, [9] = true, [11] = true, [12] = true}

-- Each //ail debug gets its own file: the date and time it started, and the zone you were in,
-- so a Sortie run and a later Peach Power run don't land in one file.
local function new_file_name()
    local info = windower.ffxi.get_info and windower.ffxi.get_info()
    local z = info and res.zones and res.zones[info.zone]
    local zone = z and (z.en or z.name) or ''
    zone = zone:gsub("'", ''):gsub("[^%w%-]+", '_'):gsub('^_+', ''):gsub('_+$', '')
    return 'ailment_' .. os.date('%Y-%m-%d_%H-%M-%S') .. (zone ~= '' and ('_' .. zone) or '') .. '.log'
end

local function open_file()
    if file then return file end
    if not file_name then file_name = new_file_name() end
    local dir = windower.addon_path .. 'data/debug/'
    pcall(windower.create_dir, windower.addon_path .. 'data')
    pcall(windower.create_dir, dir)
    file = io.open(dir .. file_name, 'a')
    return file
end

-- The chat line leaves out the game's message text (the log file has it).
local function out(line, always)
    if always or not D.quiet then
        windower.add_to_chat(207, 'Ailment debug: ' .. line:gsub(' "[^"]*"', ''))
    end
    local f = open_file()
    if f then
        f:write(os.date('%H:%M:%S ') .. line .. '\n')
        f:flush()
    end
end

local function mob_name(id)
    if id == player_id then return 'you' end
    local m = windower.ffxi.get_mob_by_id(id)
    return m and m.name or ('#' .. tostring(id))
end

local function rname(r) return r and (r.en or r.name) end

local function action_name(act, msg)
    local c, p = act.category, act.param
    local r
    if c == 4 or c == 8 then
        r = res.spells[p]
    elseif c == 3 then
        r = (ctx.is_ja_msg(msg) and res.job_abilities or res.weapon_skills)[p]
    elseif c == 6 or c == 14 or c == 15 then
        r = res.job_abilities[p]
    elseif c == 13 then
        r = res.job_abilities[p] or (res.monster_abilities and res.monster_abilities[p])
    elseif c == 11 then
        r = res.monster_abilities and res.monster_abilities[p]
    elseif c == 5 then
        r = res.items and res.items[p]
    end
    return rname(r) or ('#' .. tostring(p))
end

local function msg_text(id)
    local m = res.action_messages and res.action_messages[id]
    local t = m and (m.en or m.english)
    if not t then return '' end
    t = t:gsub('%${lb}', ' '):gsub('%s+', ' ')
    if #t > 70 then t = t:sub(1, 67) .. '...' end
    return ' "' .. t .. '"'
end

local function fmt_time(r)
    if not r then return 'no timer' end
    r = math.ceil(r)
    if r >= 60 then return string.format('%d:%02d', math.floor(r / 60), r % 60) end
    return string.format('%ds', r)
end

local function entry_name(e)
    if e.label then return e.label end
    if e.kind == 'spell' then return rname(res.spells[e.id]) or ('spell #' .. e.id) end
    return e.name or '?'
end

local function take(id)
    local t = {}
    for k, e in pairs(ailing[id] or {}) do t[k] = {seq = e.seq, e = e, id = e.id, shots = e.shots or 0} end
    snapshot[id] = t
end

local function diff(id)
    local before, now_t = snapshot[id] or {}, ailing[id] or {}
    local parts = {}
    for k, e in pairs(now_t) do
        local b = before[k]
        if not b or b.seq ~= e.seq then
            parts[#parts + 1] = 'tracked ' .. entry_name(e) .. ' (' .. fmt_time(e.duration)
                .. (e.learned and (', learned for ' .. tostring(e.caster)) or '')
                .. (e.sab and ', Saboteur' or '') .. (e.shared and ', from ' .. tostring(e.caster) or '') .. ')'
        elseif (e.shots or 0) ~= b.shots then
            parts[#parts + 1] = 'boosted ' .. entry_name(e) .. ' (+' .. tostring(e.shot_name)
                .. ((e.shots or 0) > 1 and ' x2' or '') .. ')'
        end
    end
    for k, b in pairs(before) do
        if not now_t[k] then parts[#parts + 1] = 'removed ' .. entry_name(b.e) end
    end
    snapshot[id] = nil
    return parts
end

local function interesting(act)
    if not D.all and QUIET[act.category] then return false end
    if act.actor_id == player_id then return true end
    local t = get_target and get_target()
    for _, tg in ipairs(act.targets or {}) do
        if (t and tg.id == t.id) or ailing[tg.id] then return true end
    end
    return D.all
end

function D.setup(c) ctx = c end

-- mode: 'on' (your actions and your target's, in chat and the file), 'all' (every action, chat
-- and file), 'file' (every action, file only: for a busy run like Sortie), or off.
function D.set(mode)
    if not mode then
        if D.on then
            local landed, ws = {}, {}
            for k, n in pairs(missed) do
                local wsname = k:match('^ws: (.*)')
                if wsname then ws[#ws + 1] = string.format('%s (x%d)', wsname, n)
                else landed[#landed + 1] = string.format('%s (x%d)', k, n) end
            end
            table.sort(landed)
            table.sort(ws)
            out('off. ' .. (#landed == 0 and 'Nothing seen landing without being tracked.'
                or ('Landed but not tracked: ' .. table.concat(landed, ', '))), true)
            if #ws > 0 then
                out('Your weapon skills not on the list (only matters if they debuff): '
                    .. table.concat(ws, ', '), true)
            end
        end
        D.on, D.all, D.quiet = false, false, false
        missed = {}
        if file then file:close() file = nil end
        file_name = nil
        return
    end
    if not D.on then
        if file then file:close() file = nil end
        file_name = new_file_name()     -- a new file for each start
    end
    D.on, D.all, D.quiet = true, mode ~= 'on', mode == 'file'
    out((mode == 'file' and 'on, every action, to the file only' or mode == 'all' and 'on (all actions)' or 'on')
        .. ' - Ailment ' .. tostring(_addon.version) .. ' - data/debug/' .. file_name, true)
end

-- 0x028 ---------------------------------------------------------------------------------

local pending

-- The acting mob's own rows: a mob that acts loses its sleep / stun rows, and that removal is
-- logged even when the action itself isn't (2.6).
local actor_snap

function D.before(act)
    actor_snap = nil
    if ailing[act.actor_id] then
        actor_snap = {}
        for k, e in pairs(ailing[act.actor_id]) do actor_snap[k] = e end
    end
    pending = interesting(act) and act or nil
    if not pending then return end
    for _, tg in ipairs(act.targets or {}) do take(tg.id) end
end

local function actor_removed(act)
    local snap = actor_snap
    actor_snap = nil
    if not snap then return end
    local now_t, gone = ailing[act.actor_id] or {}, {}
    for k, e in pairs(snap) do
        if not now_t[k] then gone[#gone + 1] = 'removed ' .. entry_name(e) end
    end
    for _, tg in ipairs(act.targets or {}) do
        if tg.id == act.actor_id then return end     -- already in that target's own line
    end
    if #gone == 0 then return end
    local a = act.targets and act.targets[1] and act.targets[1].actions and act.targets[1].actions[1] or {}
    local c, what = act.category
    if c == 1 then what = 'melee attack'
    elseif c == 7 then
        local r = res.monster_abilities and res.monster_abilities[a.param] or res.weapon_skills[a.param]
        what = 'readies ' .. (rname(r) or ('#' .. tostring(a.param)))
    elseif c == 8 then what = 'starts casting ' .. (rname(res.spells[a.param]) or ('#' .. tostring(a.param)))
    else what = action_name(act, a.message) end
    out(string.format('[%s] %s acts: %s (param %s) | %s (a mob that acts isn\'t asleep or stunned)',
        CAT[c] or ('cat ' .. c), mob_name(act.actor_id), what, tostring(act.param),
        table.concat(gone, ', ')))
end

function D.after(act)
    actor_removed(act)
    if pending ~= act then return end
    pending = nil
    local head = string.format('[%s] %s: %s', CAT[act.category] or ('cat ' .. act.category),
        mob_name(act.actor_id), '%s')
    for _, tg in ipairs(act.targets or {}) do
        local a = tg.actions and tg.actions[1] or {}
        local name = action_name(act, a.message)
        local parts = diff(tg.id)
        local result
        if #parts > 0 then
            result = table.concat(parts, ', ')
        else
            result = 'nothing tracked'
            local c = act.category
            if c == 3 and not ctx.is_ja_msg(a.message) and not ctx.tracked_ws(act.param) then
                result = result .. ' (weapon skill not on Ailment\'s list)'
            elseif (c == 6 or c == 14 or c == 15 or c == 3) and ctx.is_ja_msg(a.message)
                    and not ctx.tracked_ja(act.param) then
                result = result .. ' (ability not on Ailment\'s list)'
            elseif c == 4 and res.spells[act.param] and not res.spells[act.param].status then
                result = result .. ' (spell has no status in the resources)'
            end
            -- a debuff landed on a mob (the message names the status) but nothing was tracked
            local buff = ctx.status_msg(a.message) and a.param and res.buffs and res.buffs[a.param]
            local tm = windower.ffxi.get_mob_by_id(tg.id)
            if buff and tm and tm.spawn_type == 16 then
                result = result .. ' (landed: ' .. tostring(rname(buff)) .. ')'
                local k = (CAT[c] or ('cat ' .. c)) .. ': ' .. name .. ' -> ' .. tostring(rname(buff))
                missed[k] = (missed[k] or 0) + 1
            elseif c == 3 and not ctx.is_ja_msg(a.message) and not ctx.tracked_ws(act.param)
                    and act.actor_id == player_id and ctx.ws_hit(a.message) then
                local k = 'ws: ' .. name
                missed[k] = (missed[k] or 0) + 1
            end
        end
        local ae = ''
        if a.has_add_effect then
            local b = res.buffs and res.buffs[a.add_effect_param]
            ae = string.format(' | additional effect msg %s%s param %s%s', tostring(a.add_effect_message),
                msg_text(a.add_effect_message), tostring(a.add_effect_param),
                b and (' (' .. tostring(rname(b)) .. ')') or '')
        end
        out(string.format(head, name) .. string.format(' -> %s | msg %s%s param %s%s | %s',
            mob_name(tg.id), tostring(a.message), msg_text(a.message), tostring(a.param), ae, result))
    end
end

-- 0x029 ---------------------------------------------------------------------------------

local pending_msg

function D.message(arr)
    local t = get_target and get_target()
    local keep = D.all or arr.actor_id == player_id or ailing[arr.target_id]
        or (t and arr.target_id == t.id)
    pending_msg = keep and arr or nil
    if keep then take(arr.target_id) end
end

function D.message_after(arr)
    if pending_msg ~= arr then return end
    pending_msg = nil
    local parts = diff(arr.target_id)
    -- a status name only on messages that are about one (wears off, no longer, effect disappears...)
    local buff = STATUS_MSGS[arr.message_id] and arr.param_1 and arr.param_1 > 0 and res.buffs and res.buffs[arr.param_1]
    out(string.format('[message] %s -> %s | msg %s%s param %s%s | %s', mob_name(arr.actor_id or 0),
        mob_name(arr.target_id), tostring(arr.message_id), msg_text(arr.message_id),
        tostring(arr.param_1), buff and (' (' .. rname(buff) .. ')') or '',
        #parts > 0 and table.concat(parts, ', ') or 'nothing changed'))
end

-- A one-off line from Ailment itself (a time learned, a time from another character).
function D.note(line)
    if D.on then out(line) end
end

function D.close()
    if file then file:close() file = nil end
end

return D
