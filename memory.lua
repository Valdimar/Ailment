--[[
    memory.lua - what Ailment remembers between sessions, in data/memory.lua:

    learned   Per caster (you, your other characters, anyone you play with): how long each of
              their debuffs really lasted, from the cast to the game's "wears off" message. The
              longest time seen is kept (a resisted cast lasts half as long), so merits, gear and
              job points are picked up. Under Saboteur a spell is learned separately, as
              "<name> (Saboteur)".
    immune    Per mob name: spells that mob completely resisted (immune). A spell that later
              lands on that mob is taken off its list.

    Several characters on one PC share this file. So a save first reads the file again and
    merges it (the longest time wins; what this copy forgot or took off stays forgotten), and
    every 30 seconds the file is read again to pick up what the others learned.
]]

local M = {learned = {}, immune = {}}

local path
local dirty, last_save, last_sync = false, 0, 0
local gone = {learned = {}, immune = {}}   -- [outer][inner or '*'] = true: forgotten here

local function q(s) return string.format('%q', s) end

local function serialize()
    local out = {'-- Ailment\'s memory: learned durations and immunities. Safe to delete.', 'return {'}
    for _, part in ipairs({'learned', 'immune'}) do
        out[#out + 1] = '    ' .. part .. ' = {'
        local outer = {}
        for k in pairs(M[part]) do outer[#outer + 1] = k end
        table.sort(outer)
        for _, k in ipairs(outer) do
            local inner = {}
            for ik in pairs(M[part][k]) do inner[#inner + 1] = ik end
            table.sort(inner)
            if #inner > 0 then
                out[#out + 1] = '        [' .. q(k) .. '] = {'
                for _, ik in ipairs(inner) do
                    local v = M[part][k][ik]
                    out[#out + 1] = '            [' .. q(ik) .. '] = '
                        .. (type(v) == 'number' and string.format('%d', v) or 'true') .. ','
                end
                out[#out + 1] = '        },'
            end
        end
        out[#out + 1] = '    },'
    end
    out[#out + 1] = '}'
    return table.concat(out, '\n') .. '\n'
end

local function read_file()
    if not path then return nil end
    local f = loadfile(path)
    if not f then return nil end
    if setfenv then setfenv(f, {}) end
    local ok, t = pcall(f)
    if ok and type(t) == 'table' then
        return type(t.learned) == 'table' and t.learned or {}, type(t.immune) == 'table' and t.immune or {}
    end
end

local function is_gone(part, outer, inner)
    if gone[part]['*'] then return true end      -- everything cleared
    local g = gone[part][outer]
    return g and (g['*'] or g[inner])
end

-- Takes in what's on disk: the longer learned time, the union of immunities, minus what this
-- copy forgot.
local function merge(learned, immune)
    for char, t in pairs(learned or {}) do
        if type(t) == 'table' then
            for key, v in pairs(t) do
                if type(v) == 'number' and not is_gone('learned', char, key) then
                    M.learned[char] = M.learned[char] or {}
                    local mine = M.learned[char][key]
                    if not mine or v > mine then M.learned[char][key] = v end
                end
            end
        end
    end
    for mob, t in pairs(immune or {}) do
        if type(t) == 'table' then
            for spell in pairs(t) do
                if not is_gone('immune', mob, spell) then
                    M.immune[mob] = M.immune[mob] or {}
                    M.immune[mob][spell] = true
                end
            end
        end
    end
end

function M.load(addon_path)
    path = addon_path .. 'data/memory.lua'
    local l, i = read_file()
    if l then M.learned, M.immune = l, i end
end

function M.save(force, t)
    if not path then return end
    t = t or 0
    if not dirty then
        -- pick up what the other characters saved
        if t - last_sync >= 30 then
            last_sync = t
            merge(read_file())
        end
        return
    end
    if not force and t - last_save < 5 then return end
    merge(read_file())
    local f = io.open(path, 'w')
    if not f then return end
    f:write(serialize())
    f:close()
    dirty, last_save, last_sync = false, t, t
    gone = {learned = {}, immune = {}}
end

-- Learned durations ---------------------------------------------------------------------

function M.duration(char, key)
    local t = char and M.learned[char]
    return t and t[key]
end

-- base: the resources' duration, or nil. Returns true when the stored time went up.
function M.learn(char, key, seconds, base)
    if not char then return false end
    seconds = math.floor(seconds + 0.5)
    if base then
        if seconds < base * 0.6 or seconds > base * 4 then return false end
    elseif seconds < 3 or seconds > 1800 then
        return false
    end
    M.learned[char] = M.learned[char] or {}
    local t = M.learned[char]
    if t[key] and t[key] >= seconds then return false end
    t[key] = seconds
    if gone.learned[char] then gone.learned[char][key] = nil end
    dirty = true
    return true
end

-- Taken from another of your characters (already checked there): kept if longer, not saved
-- again here (that character saves it).
function M.take(char, key, seconds)
    if not char or not key or not seconds then return end
    M.learned[char] = M.learned[char] or {}
    if not M.learned[char][key] or seconds > M.learned[char][key] then
        M.learned[char][key] = seconds
    end
end

-- key nil: everything for that character. Returns how many were forgotten.
function M.forget(char, key)
    local t = char and M.learned[char]
    if not t then return 0 end
    local n = 0
    gone.learned[char] = gone.learned[char] or {}
    for k in pairs(t) do
        if not key or k:lower() == key:lower() or k:lower() == key:lower() .. ' (saboteur)' then
            t[k] = nil
            gone.learned[char][k] = true
            n = n + 1
        end
    end
    if not key then gone.learned[char]['*'] = true end
    if next(t) == nil then M.learned[char] = nil end
    if n > 0 or not key then dirty = true end
    return n
end

-- Which character name in the file matches (any case), or nil.
function M.find_char(name)
    if not name then return nil end
    for char in pairs(M.learned) do
        if char:lower() == name:lower() then return char end
    end
end

-- Immunities ------------------------------------------------------------------------------

function M.immune_list(mob)
    return mob and M.immune[mob]
end

function M.set_immune(mob, spell, on)
    if not mob or not spell then return false end
    local t = M.immune[mob]
    if on then
        if t and t[spell] then return false end
        if not t then t = {} M.immune[mob] = t end
        t[spell] = true
        if gone.immune[mob] then gone.immune[mob][spell] = nil end
    else
        if not (t and t[spell]) then return false end
        t[spell] = nil
        if next(t) == nil then M.immune[mob] = nil end
        gone.immune[mob] = gone.immune[mob] or {}
        gone.immune[mob][spell] = true
    end
    dirty = true
    return true
end

function M.clear_immune(mob)
    if mob then
        if not M.immune[mob] then return 0 end
        M.immune[mob] = nil
        gone.immune[mob] = {['*'] = true}
        dirty = true
        return 1
    end
    local n = 0
    for m in pairs(M.immune) do
        n = n + 1
        gone.immune[m] = {['*'] = true}
    end
    M.immune = {}
    gone.immune['*'] = true
    dirty = true
    return n
end

return M
