--[[
Copyright © 2019, Xathe
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright
    notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above copyright
    notice, this list of conditions and the following disclaimer in the
    documentation and/or other materials provided with the distribution.
    * Neither the name of Debuffed nor the
    names of its contributors may be used to endorse or promote products
    derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL Xathe BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

Ailment: Debuffed 1.0.0.4 renamed, redrawn with nui, with fixes and new options, by
Valdimar @ Phoenix (see README.md). The licence above is Debuffed's and still applies.
]]

_addon.name = 'Ailment'
_addon.author = 'Valdimar (Phoenix), from Debuffed by Xathe (Asura)'
_addon.version = '2.11'
_addon.commands = {'ail','ailment'}

-- Says in chat when a newer version is on GitHub (once per load; see update_check.lua)
require('update_check').start({
    name    = 'Ailment',
    version = _addon.version,
    url     = 'https://raw.githubusercontent.com/Valdimar/Ailment/main/Ailment.lua',
    page    = 'github.com/Valdimar/Ailment',
})

-- Windower's own libraries, loaded by name rather than relied on through another library
-- (0.1-0.3 dropped `packets`, which was what loaded `pack`).
require('tables')
require('sets')
require('lists')
require('functions')
config = require('config')
res = require('resources')
texts = require('texts')
require('logger')
require('pack')     -- string:unpack, for the 0x029 action messages

local fmt = string.format

defaults = {}
defaults.interval = .1
defaults.mode = 'blacklist'
defaults.timers = true
defaults.hide_below_zero = false
defaults.sort = 'time'          -- time | name | cast
defaults.target = 't'           -- t | bt | auto (t, else battle target)
defaults.abilities = true       -- job abilities and steps (Angon, Box Step...)
defaults.weaponskills = true    -- weapon skills (Armor Break, Shell Crusher...)
defaults.learn = true           -- learn debuffs' real durations from "wears off"
defaults.learn_others = true    -- ...for other people's debuffs too, under each caster's name
defaults.share = true           -- share times with your other characters on this PC
defaults.immune = true          -- show spells the target's kind is immune to
defaults.resists = true         -- show resisted debuff spells with a count (2.10)
defaults.flash = 5              -- flash a debuff in its last N seconds (0: off)
defaults.stunguess = true       -- a stunning weapon skill's hit shows "(stun?)" until the mob acts
defaults.overtime = true        -- after a timer runs out, count up (+0:12) until "wears off"
defaults.whitelist = S{}
defaults.blacklist = S{}
defaults.colors = {}
defaults.colors.player = {}
defaults.colors.player.red = 255
defaults.colors.player.green = 255
defaults.colors.player.blue = 255
defaults.colors.others = {}
defaults.colors.others.red = 255
defaults.colors.others.green = 255
defaults.colors.others.blue = 0
defaults.nui = {}
defaults.nui.ui = 'nui'         -- nui | text
defaults.nui.visible = true
defaults.nui.locked = false
defaults.nui.scale = 'ui'       -- ui | one | <number>
defaults.nui.size = 100         -- percent
defaults.nui.crisp = true       -- snap the scale to whole screen pixels
defaults.nui.width = 180
defaults.nui.spacing = 16
defaults.nui.bars = true
defaults.nui.empty = false      -- show the window with "No debuffs" when nothing is tracked
defaults.nui.always = false     -- keep the window up with no target too (a blank frame titled Ailment)
-- Docking (needs Nexus 1.1): the window it's docked to ('' = none), which side of it, how far along
-- that edge, which of its boxes; snap when dragged near another window; space between the frames.
defaults.nui.dock = {to = '', side = 'bottom', off = 0, rect = 1}
defaults.nui.dock_snap = true
defaults.nui.dock_gap = 0
defaults.nui.hide_in_cutscene = true   -- hide in cutscenes and NPC conversations
defaults.nui.hide_in_menus = true      -- hide while a game menu is open (2.7)
defaults.nui.hide_in_mog_house = true  -- hide in the Mog House: no mobs there (2.9)
defaults.nui.mouse = 'window'   -- window | ui: which pixels Windower's mouse event reports
defaults.nui.pos = {x = -1, y = -1}   -- UI pixels; -1 = where the text box is

-- First load: bring Debuffed's settings over (lists, colours, each character's box spot).
-- Debuffed's file isn't changed.
local imported = false
local function import_debuffed()
    local mine = windower.addon_path .. 'data/settings.xml'
    local f = io.open(mine, 'r')
    if f then f:close() return end
    local src = io.open(windower.addon_path .. '../Debuffed/data/settings.xml', 'r')
    if not src then return end
    local text = src:read('*a')
    src:close()
    pcall(windower.create_dir, windower.addon_path .. 'data')
    local out = io.open(mine, 'w')
    if out then
        out:write(text)
        out:close()
        imported = true
    end
end
import_debuffed()

settings = config.load(defaults)
box = texts.new('${current_string}', settings)

local ui = require('ui_nui')
local memory = require('memory')
local dbg = require('ail_debug')

-- Nexus (the manager for the nui addons): keep these lines and nexus_client.lua when changing
-- Ailment. It finds Nexus by itself and sends nothing while Nexus isn't loaded.
local nexus = require('nexus_client')
memory.load(windower.addon_path)

list_commands = T{
    w = 'whitelist', wlist = 'whitelist', white = 'whitelist', whitelist = 'whitelist',
    b = 'blacklist', blist = 'blacklist', black = 'blacklist', blacklist = 'blacklist',
}

sort_commands = T{
    a = 'add', add = 'add', ['+'] = 'add',
    r = 'remove', remove = 'remove', ['-'] = 'remove',
}

-- Damage messages: the spell's own status lands with the damage (Dia, Bio, helixes...).
-- 264 is the line for each extra target of an area spell (Diaga).
local DAMAGE_MSG = S{2, 252, 264}
-- Status messages: param is the status that landed. 277/278 are the extra targets of an area
-- spell (Sleepga, Horde Lullaby, Breakga...).
-- 267/269 "receives the effect of", 270/272/279 "is <status>" (269/272: magic burst lines for extra
-- targets). 266/280 "gains the effect of" are buffs, so they're left out.
local STATUS_MSG = S{236, 237, 267, 268, 269, 270, 271, 272, 277, 278, 279}

-- Absorb spells: "<target>'s STR is drained." has no status in it, so the message says which
-- stat-down the mob got. Debuffing (Nsane) times them at 90 s.
local ABSORB_MSG = {[329] = 136, [330] = 137, [331] = 138, [332] = 139, [333] = 140, [334] = 141,
    [335] = 142, [533] = 146}
local ABSORB_TIME = 90
-- The stat-downs from Absorb also come under their own ids (266-272, 242); a wear-off of either
-- clears the row.
local STATUS_ALIAS = {[266] = 136, [267] = 137, [268] = 138, [269] = 139, [270] = 140, [271] = 141,
    [272] = 142, [242] = 146}

-- 4. Statuses that end when the mob acts (melee, starts a TP move or a spell, finishes a TP move):
-- sleep, petrification, terror, lullaby. A slept mob that swings is awake.
local ACTS_ENDS = {2, 7, 10, 28, 193}     -- 10: stun (a stunned mob can't act either)
local ACT_CATS = {[1] = true, [7] = true, [8] = true, [11] = true}
local INTERRUPTED = 28787     -- cat 7 / 8 param when a TP move or spell is interrupted
local STUN_GRACE = 1         -- seconds a fresh stun row ignores the mob's actions

-- 5. Mob moves that erase their own debuffs (all of them), from Debuffing (Nsane). A move with
-- message 159 ("<target>'s <status> effect disappears!") removes just that status.
local ERASE_MOVES = {[2370] = true, [2571] = true, [2714] = true, [2718] = true, [2775] = true, [2831] = true}
local ERASE_MSG = 101
local DISAPPEARS_MSG = 159

-- 3. Avatar blood pacts that debuff (category 13, the message names the status), seconds from
-- Debuffing (Nsane); a pact not listed has no timer until a "wears off" teaches one.
local PACT_MSG = S{267, 320}
local PACT_TIME = {[580] = 90, [585] = 90, [611] = 90, [617] = 180, [633] = 15, [657] = 60, [963] = 90, [966] = 180}

-- 1. Blue Magic debuffs: Windower's resources often give these no status (the debuff comes with
-- the damage). Status and seconds from Debuffing's (Nsane) blue magic table, debuffs only.
local BLU = {
    [531] = {11, 30},  [532] = {10, 9},   [575] = {28, 5},   [576] = {2, 90},   [584] = {2, 60},
    [616] = {10, 9},   [618] = {11, 30},  [623] = {10, 9},   [628] = {10, 9},   [640] = {10, 9},
    [648] = {11, 30},  [669] = {10, 9},   [678] = {2, 90},   [682] = {31, 60},  [687] = {6, 90},
    [692] = {10, 20},  [699] = {146, 120}, [703] = {13, 180}, [704] = {4, 60},   [708] = {12, 120},
    [717] = {149, 120}, [719] = {128, 60}, [720] = {28, 12},  [721] = {10, 12},  [722] = {7, 60},
    [727] = {6, 300},  [728] = {149, 180}, [736] = {10, 20},  [738] = {28, 30},  [740] = {149, 120},
    [751] = {15, 60},
}
local DEATH_MSG = S{6, 20, 113, 406, 605, 646}
local WEAR_MSG = S{64, 204, 206, 350, 531}
-- "completely resists the spell": the mob is immune. A plain resist (85, 284) or an
-- Immunobreak (653, 654) isn't immunity.
local IMMUNE_MSG = S{655, 656}
-- 2.10: resisted debuff spells are counted per mob, shown greyed as "Jettatura (2)" until one lands
local RESIST_MSG = S{85, 284, 653, 654}
local SABOTEUR = 454

-- Corsair Quick Draw boosts the debuffs of its element that are already on the mob (BG Wiki):
-- Light Shot adds Defense Down and damage to Dia, Dark Shot the same to Bio (and boosts Blind),
-- each capped after one shot; elemental shots strengthen Burn, Frost, Choke, Rasp, Shock, Drown
-- (and Earth Shot, Slow), up to two shots. The spell and its timer don't change, so the row is
-- tagged: "Dia III +Light Shot", "Burn +Fire Shot x2". It counts even when the shot fails; only
-- "no effect" (323) doesn't (as in Nsane's Debuffing).
local SHOTS = {
    [125] = {name = 'Fire Shot', statuses = {128}, cap = 2},
    [126] = {name = 'Ice Shot', statuses = {129}, cap = 2},
    [127] = {name = 'Wind Shot', statuses = {130}, cap = 2},
    [128] = {name = 'Earth Shot', statuses = {131, 13}, cap = 2},
    [129] = {name = 'Thunder Shot', statuses = {132}, cap = 2},
    [130] = {name = 'Water Shot', statuses = {133}, cap = 2},
    [131] = {name = 'Light Shot', statuses = {134}, cap = 1},
    [132] = {name = 'Dark Shot', statuses = {135, 5}, cap = 1},
}

player_id = 0
player_name = nil
frame_time = 0
local TEST_ID = -1      -- the fake mob of //ail test
ailing = {}
local seq = 0
local last_sweep = 0
local mode_now = nil   -- 'nui' or 'text', what is drawing right now

local function now() return os.clock() end

local function rgb_hex(c) return fmt('%02X%02X%02XFF', c.red, c.green, c.blue) end
local function rgb_text(c) return fmt('%s,%s,%s', c.red, c.green, c.blue) end

function get_color(actor)
    return rgb_text(actor == player_id and settings.colors.player or settings.colors.others)
end

function fmt_time(r)
    r = math.ceil(r)
    if r >= 60 then return fmt('%d:%02d', math.floor(r / 60), r % 60) end
    return fmt('%d', r)
end

local function remains(entry, t)
    if not entry.duration then return nil end
    return entry.cast + entry.duration - t
end

------------------------------------------------------------------------------------------
-- Tracking
------------------------------------------------------------------------------------------

-- Job abilities that put a debuff on the mob. The ids, statuses and base durations come from
-- Windower's resources at load (by English name), so nothing here can drift from them.
-- Abilities whose message names the status (127, 141, 319, 320) use that; the rest use the
-- resources' status. Merits and gear that lengthen them aren't counted.
local JA_NAMES = {'Angon', 'Tomahawk', 'Gambit', 'Rayke', 'Shadowbind', 'Bully', 'Desperate Flourish',
    'Shield Bash', 'Weapon Bash', 'Violent Flourish'}     -- the last three stun

-- Steps: the message gives the daze level, and every level has its own status id
-- (Lethargic Daze 1-5 = 386-390 ...). All levels share one row, keyed by level 1's id.
local STEP_NAMES = {Quickstep = 386, ['Box Step'] = 391, ['Stutter Step'] = 396, ['Feather Step'] = 448}
local STEP_FIRST, STEP_ADD, STEP_MAX = 60, 30, 120

-- Weapon skills: the game doesn't say whether their debuff landed, so a hit is taken to land it.
-- statuses: the first is the row's key; a wear-off of any of them removes the row.
-- durations: seconds at 1000 / 2000 / 3000 TP (straight line in between), from BG Wiki,
-- unresisted. Armor Break's page couldn't be read: it uses Weapon Break's numbers.
local WS_TABLE = {
    ['Armor Break']     = {statuses = {149},               durations = {180, 240, 300}},
    ['Weapon Break']    = {statuses = {147},               durations = {180, 240, 300}},
    ['Shield Break']    = {statuses = {148},               durations = {180, 240, 300}},
    ['Full Break']      = {statuses = {149, 147, 148, 146}, durations = {180, 360, 720}},
    ['Shell Crusher']   = {statuses = {149},               durations = {180, 360, 540}},
    ['Infernal Scythe'] = {statuses = {147},               durations = {180, 360, 540}},
    ['Tachi: Ageha']    = {statuses = {149},               durations = {180, 180, 180}},
    ['Stardiver']       = {statuses = {298},               durations = {60, 60, 60}},     -- Critical Hit Evasion Down
    ['Pyrrhic Kleos']   = {statuses = {148},               durations = {60, 120, 180}},
    ['Shattersoul']     = {statuses = {167},               durations = {120, 120, 120}},  -- Magic Def. Down (MDB -10)
    ['Metatron Torment'] = {statuses = {149},              durations = {120, 120, 120}},  -- only with Abaddon Killer / Bravura
    ["Rudra's Storm"]   = {statuses = {12},                durations = {60, 60, 60}},     -- Weight
    ["Ukko's Fury"]     = {statuses = {13}},               -- Slow 15%: duration not on BG Wiki, no timer
    ['Shijin Spiral']   = {statuses = {31}},               -- Plague: 5-8 ticks, no timer
}

-- Ability messages. With status: param is the status. 519-521/591: steps, param is the level.
local JA_STATUS_MSG = S{127, 141, 319, 320}
local JA_PLAIN_MSG = S{100, 110, 317, 672}
local STEP_MSG = S{519, 520, 521, 591}
local WS_HIT_MSG = S{185, 187}

local JA_TRACK, STEP_TRACK, WS_TRACK = {}, {}, {}

dbg.setup({
    is_ja_msg = function(m) return JA_STATUS_MSG:contains(m) or JA_PLAIN_MSG:contains(m) or STEP_MSG:contains(m) end,
    tracked_ws = function(id) return WS_TRACK[id] ~= nil end,
    tracked_ja = function(id) return JA_TRACK[id] ~= nil or STEP_TRACK[id] ~= nil end,
    -- messages whose param is the status that landed (spells and abilities)
    status_msg = function(m) return STATUS_MSG:contains(m) or JA_STATUS_MSG:contains(m) end,
    ws_hit = function(m) return WS_HIT_MSG:contains(m) end,
})

-- Weapon skills that can stun. The game doesn't say when their stun lands (the hit's "additional
-- effect" slot carries the skillchain instead), only "<mob> is no longer stunned" when it ends: in
-- the Sortie log, 11-13 s after each Leg Sweep. So a hit puts up a "(stun?)" row: it goes when the
-- mob acts (a stunned mob can't), or when the stun ends, which also teaches its real time.
local STUN_WS_NAMES = {'Flat Blade', 'Brainshaker', 'Shoulder Tackle', 'Leg Sweep', 'Smash Axe', 'Tachi: Hobaku'}
local STUN_GUESS_TIME = 10          -- BG Wiki: Leg Sweep's stun lasts up to 10 s unresisted
local STUN_WS = {}

local function build_tracks()
    for _, name in ipairs(JA_NAMES) do
        local ja = res.job_abilities:with('en', name)
        -- an ability with no status in the resources is still tracked when its message names one
        if ja then JA_TRACK[ja.id] = {name = ja.en, status = ja.status, duration = ja.duration} end
    end
    for name, base in pairs(STEP_NAMES) do
        local ja = res.job_abilities:with('en', name)
        if ja then STEP_TRACK[ja.id] = {name = ja.en, base = base} end
    end
    for name, t in pairs(WS_TABLE) do
        local ws = res.weapon_skills:with('en', name)
        if ws then WS_TRACK[ws.id] = {name = ws.en, statuses = t.statuses, durations = t.durations} end
    end
    for _, name in ipairs(STUN_WS_NAMES) do
        local ws = res.weapon_skills:with('en', name)
        if ws then STUN_WS[ws.id] = ws.en end
    end
end
build_tracks()

-- A wear-off of a daze level counts for its row.
local function row_key(status)
    if STATUS_ALIAS[status] then return STATUS_ALIAS[status] end
    for _, base in pairs(STEP_NAMES) do
        if status >= base and status <= base + 4 then return base end
    end
    return status
end

-- Your TP just before a weapon skill: the highest in the last 3 seconds.
local tp_peak, tp_peak_time = 0, 0
local function sample_tp(t)
    local p = windower.ffxi.get_player()
    local tp = p and p.vitals and p.vitals.tp or 0
    if tp >= tp_peak or t - tp_peak_time > 3 then tp_peak, tp_peak_time = tp, t end
end

local function ws_duration(d, tp)
    if not d then return nil end
    tp = math.max(1000, math.min(3000, tp or 1000))
    if tp <= 2000 then return d[1] + (d[2] - d[1]) * (tp - 1000) / 1000 end
    return d[2] + (d[3] - d[2]) * (tp - 2000) / 1000
end

-- Learned durations, per caster: you, your other characters, and anyone you play with. Each
-- caster's gear stays much the same from fight to fight, so their times are learned under
-- their name.

-- Party members' buffs, from incoming 0x076 (sent whenever they change). [id] = {[buff] = true}
local party_buffs = {}

local function parse_party_buffs(data)
    party_buffs = {}
    for k = 0, 4 do
        local base = 0x05 + k * 0x30           -- 1-based: the 0x30-byte record at 0x04 + k * 0x30
        local id = data:unpack('I', base)
        if id and id ~= 0 then
            local lo_mask, hi_mask = data:unpack('I', base + 0x08), data:unpack('I', base + 0x0C)
            local set = {}
            for i = 0, 31 do
                local low = data:byte(base + 0x10 + i)
                local word, shift = i < 16 and lo_mask or hi_mask, (i % 16) * 2
                local high = math.floor(word / 2 ^ shift) % 4
                local buff = low + 256 * high
                if buff ~= 0x3FF and buff ~= 0xFF then set[buff] = true end
            end
            party_buffs[id] = set
        end
    end
end

local function has_saboteur(actor)
    if actor == player_id then
        local p = windower.ffxi.get_player()
        for _, b in ipairs(p and p.buffs or {}) do
            if b == SABOTEUR then return true end
        end
        return false
    end
    local set = party_buffs[actor]
    return set ~= nil and set[SABOTEUR] == true
end

local function learn_key(name, sab) return sab and (name .. ' (Saboteur)') or name end

-- The name to learn a caster's times under: you, or another player or trust (not a monster).
local function caster_name(actor)
    if actor == player_id then return player_name end
    local m = windower.ffxi.get_mob_by_id(actor)
    if m and m.name and m.spawn_type ~= 16 and m.spawn_type ~= 2 then return m.name end
end

-- The duration for a new debuff: what was learned for this caster, else the base.
local function duration_for(name, base, caster, sab)
    if not settings.learn or not caster then return base, false end
    local d = memory.duration(caster, learn_key(name, sab))
    if d then return d, true end
    return base, false
end

local function is_monster(id)
    local m = windower.ffxi.get_mob_by_id(id)
    return m ~= nil and m.spawn_type == 16
end

local function mob_name(id)
    local m = windower.ffxi.get_mob_by_id(id)
    return m and m.name
end

------------------------------------------------------------------------------------------
-- Sharing between your own characters (//ail share): Windower passes messages between the
-- game windows on this PC. When one of them lands a debuff, it tells the others how long it
-- will last (its learned time, its Saboteur, its TP for a weapon skill), and when it learns a
-- time or an immunity it passes that on too.
--   ail|1|apply|<mob id>|<row key>|<seconds or ->|<caster>
--   ail|1|learn|<caster>|<key>|<seconds>
--   ail|1|immune|<mob name>|<spell>|<1 or 0>
------------------------------------------------------------------------------------------

local SHARE_TAG = 'ail|1|'
local shared_pending = {}    -- ["<mob id>|<key>"] = {duration, caster, t}: told before we saw it

local function share_send(...)
    if not settings.share or not windower.send_ipc_message then return end
    local parts = {...}
    for i = 1, #parts do parts[i] = tostring(parts[i]) end
    windower.send_ipc_message(SHARE_TAG .. table.concat(parts, '|'))
end

local function take_shared(entry, info)
    entry.duration, entry.shared, entry.learned = info.duration, true, false
    dbg.note(string.format('[share] %s told us its debuff lasts %s', tostring(info.caster),
        info.duration and (info.duration .. ' s') or 'no timer'))
end

function handle_overwrites(target, new, t)
    if not ailing[target] then
        return true
    end

    for effect, e in pairs(ailing[target]) do
        if e.kind == 'spell' then
            local old = (res.spells[e.id] or {}).overwrites or {}

            -- A higher tier is already on: the new one doesn't replace it
            for _, v in ipairs(old) do
                if new == v then
                    return false
                end
            end

            -- A lower tier is being overwritten
            for _, v in ipairs(t) do
                if e.id == v then
                    ailing[target][effect] = nil
                end
            end
        end
    end
    return true
end

local function put(target, effect, entry)
    -- Only mobs get rows: a mob's Ukko's Fury or Sleepga on a player is never shown, so it isn't kept.
    -- (The fake mob of //ail test isn't a real one: it's always kept.)
    if target ~= TEST_ID and not is_monster(target) then return end
    if not ailing[target] then ailing[target] = {} end
    seq = seq + 1
    entry.seq, entry.cast = seq, entry.cast or now()
    if entry.duration and entry.duration <= 0 then entry.duration = nil end
    ailing[target][effect] = entry

    if entry.actor == player_id and entry.kind ~= 'step' and entry.kind ~= 'resist' then
        -- tell your other characters how long it will last
        share_send('apply', target, effect, entry.duration and math.floor(entry.duration + 0.5) or '-',
            player_name or '?')
    else
        -- another character of yours may already have told us
        local key = target .. '|' .. tostring(effect)
        local info = shared_pending[key]
        if info then
            shared_pending[key] = nil
            if now() - info.t < 5 and info.caster == entry.caster then take_shared(entry, info) end
        end
    end
end

-- no_base: the status came from the game's message, not the resources, so their duration
-- (which is for the spell's own status) isn't used.
-- base: nil = the resources' duration for the spell; false = none known; a number = that.
function apply_debuff(target, effect, spell, actor, base)
    local overwrites = res.spells[spell].overwrites or {}
    if not handle_overwrites(target, spell, overwrites) then
        return
    end
    local sp = res.spells[spell]
    local sab = has_saboteur(actor)
    local caster = caster_name(actor)
    if base == nil then base = sp.duration end
    if base == false then base = nil end
    -- 6. A new Threnody replaces the old one (each element is a different status)
    if sp.name and sp.name:find('Threnody') and ailing[target] then
        for k, e in pairs(ailing[target]) do
            local other = e.kind == 'spell' and res.spells[e.id]
            if other and other.name and other.name:find('Threnody') and k ~= effect then ailing[target][k] = nil end
        end
    end
    local d, learned = duration_for(sp.name, base, caster, sab)
    put(target, effect, {kind = 'spell', id = spell, duration = d, learned = learned, actor = actor,
        caster = caster, learn = sp.name, base = base, sab = sab})
    if ailing[target] then ailing[target]['resist:' .. sp.name] = nil end   -- it landed (2.10)
    local mob = mob_name(target)
    if memory.set_immune(mob, sp.name, false) then   -- it landed, so not immune
        share_send('immune', mob, sp.name, 0)
    end
end

function handle_shot(target, shot)
    local effects = ailing[target]
    if not effects then return end
    for _, st in ipairs(shot.statuses) do
        local e = effects[st]
        if e then
            e.shot_name = shot.name
            e.shots = math.min((e.shots or 0) + 1, shot.cap)
        end
    end
end

-- A resisted debuff spell: one greyed row per spell on that mob, with the count (2.10)
function note_resist(target, name, actor)
    local key = 'resist:' .. name
    local old = ailing[target] and ailing[target][key]
    local n = (old and old.count or 0) + 1
    put(target, key, {kind = 'resist', name = name, label = fmt('%s (%d)', name, n), count = n,
        actor = actor, caster = caster_name(actor)})
end

local function apply_step(target, step, level, actor)
    local key = step.base
    local old = ailing[target] and ailing[target][key]
    local t = now()
    local left = old and old.duration and (old.cast + old.duration - t) or 0
    -- 7. Your own steps as a main-job Dancer: 80 s, +50 per step, up to 140 (Debuffing's numbers)
    local first, add, cap = STEP_FIRST, STEP_ADD, STEP_MAX
    local p = actor == player_id and windower.ffxi.get_player()
    if p and p.main_job == 'DNC' then first, add, cap = 80, 50, 140 end
    -- A step first seen at level 2+ (Ailment loaded mid-fight, or the earlier steps were out of
    -- range) gets the time that many steps make, not a first step's (2.10, Dynamis log: a
    -- Box Step lv.5 showed 1:00).
    local d = left > 0 and math.min(left + add, cap) or math.min(first + add * ((level or 1) - 1), cap)
    put(target, key, {kind = 'step', name = step.name, label = fmt('%s lv.%d', step.name, level or 1),
        duration = d, actor = actor, cast = t})
end

local function inc_ability(act, a, target)
    local step = STEP_TRACK[act.param]
    if step and STEP_MSG:contains(a.message) then
        if settings.abilities then apply_step(target, step, a.param, act.actor_id) end
        return true
    end
    local ja = JA_TRACK[act.param]
    if not ja then return false end
    local status
    if JA_STATUS_MSG:contains(a.message) and a.param and a.param > 0 then
        status = a.param
    elseif JA_PLAIN_MSG:contains(a.message) then
        status = ja.status
    end
    if status and settings.abilities then
        local caster = caster_name(act.actor_id)
        local d, learned = duration_for(ja.name, ja.duration, caster, false)
        put(target, status, {kind = 'ja', name = ja.name, duration = d, learned = learned,
            actor = act.actor_id, caster = caster, learn = ja.name, base = ja.duration})
    end
    return status ~= nil
end

-- Statuses a hit adds on top of its damage. The game says so only when it lands: "Additional
-- effect: <status>" (160, 164) after a melee or ranged hit, a weapon skill or an ability; or a
-- weapon skill whose own line names the status (242, 243). That's how the stunning weapon skills
-- (Flat Blade, Brainshaker, Shoulder Tackle, Leg Sweep, Smash Axe, Tachi: Hobaku...) are tracked:
-- their stun is a chance, so a hit alone doesn't mean it stunned.
local ADD_EFFECT_MSG = S{160, 164}
local WS_STATUS_MSG = S{242, 243}
-- Seconds for a status landed this way, where known (BG Wiki: Leg Sweep's stun lasts up to 10 s
-- unresisted). Others have no timer until a "wears off" teaches one.
local ADD_EFFECT_TIME = {['Leg Sweep'] = {[10] = 10}}

local function buff_name(id)
    local b = res.buffs and res.buffs[id]
    local n = b and (b.en or b.name)
    return n and (n:gsub('^%l', string.upper)) or ('status ' .. id)
end

local function source_name(act, a)
    local c = act.category
    if c == 1 then return 'Melee' end
    if c == 2 then return 'Ranged' end
    local r
    if c == 3 then
        local is_ja = JA_STATUS_MSG:contains(a.message) or JA_PLAIN_MSG:contains(a.message)
        r = (is_ja and res.job_abilities or res.weapon_skills)[act.param]
    else
        r = res.job_abilities[act.param]
    end
    return r and (r.en or r.name) or nil
end

local function inc_add_effect(act, a, target)
    local status
    if a.has_add_effect and ADD_EFFECT_MSG:contains(a.add_effect_message) then
        status = a.add_effect_param
    elseif act.category == 3 and WS_STATUS_MSG:contains(a.message) then
        status = a.param
    end
    if not status or status <= 0 or not is_monster(target) then return false end
    local from = source_name(act, a)
    if not from or (act.category == 3 and not settings.weaponskills) then return false end
    -- melee and ranged procs are named after the status (with what did it): "Stun (melee)"
    local label = (act.category == 1 or act.category == 2) and (buff_name(status) .. ' (' .. from:lower() .. ')')
        or from
    -- the same action already put a timed row there (a weapon skill from WS_TABLE): keep it
    local e = ailing[target] and ailing[target][row_key(status)]
    if e and e.name == from and e.duration and now() - e.cast < 0.05 then
        e.label = nil          -- the game confirmed it: "Leg Sweep (stun?)" becomes "Leg Sweep"
        return true
    end
    local times = ADD_EFFECT_TIME[from]
    local base = times and times[status]
    local caster = caster_name(act.actor_id)
    local d, learned = duration_for(label, base, caster, false)
    put(target, row_key(status), {kind = 'ae', name = label, duration = d, learned = learned,
        actor = act.actor_id, caster = caster, learn = label, base = base})
    return true
end

local function inc_weaponskill(act, a, target)
    local stun_ws = STUN_WS[act.param]
    if stun_ws and WS_HIT_MSG:contains(a.message) and settings.weaponskills and settings.stunguess then
        local key = stun_ws .. ' stun'
        local caster = caster_name(act.actor_id)
        local d, learned = duration_for(key, STUN_GUESS_TIME, caster, false)
        put(target, 10, {kind = 'ws', name = stun_ws, label = stun_ws .. ' (stun?)', duration = d,
            learned = learned, actor = act.actor_id, caster = caster, learn = key, base = STUN_GUESS_TIME})
        return
    end
    local ws = WS_TRACK[act.param]
    if not ws or not WS_HIT_MSG:contains(a.message) or not settings.weaponskills then return end
    local tp = act.actor_id == player_id and tp_peak or 1000
    put(target, ws.statuses[1], {kind = 'ws', name = ws.name, duration = ws_duration(ws.durations, tp),
        actor = act.actor_id, caster = caster_name(act.actor_id), also = ws.statuses})
end

function inc_action(act)
    local cat = act.category

    if cat == 4 then
        local spell = res.spells[act.param]
        if not spell then return end
        for _, t in ipairs(act.targets) do
            local a = t.actions and t.actions[1]
            if a then
                local blu = BLU[spell.id]
                if DAMAGE_MSG:contains(a.message) then
                    if spell.status then
                        apply_debuff(t.id, spell.status, spell.id, act.actor_id, (blu and not spell.duration) and blu[2] or nil)
                    elseif blu and is_monster(t.id) then
                        apply_debuff(t.id, blu[1], spell.id, act.actor_id, blu[2])
                    end
                elseif ABSORB_MSG[a.message] and is_monster(t.id) then
                    apply_debuff(t.id, ABSORB_MSG[a.message], spell.id, act.actor_id, spell.duration or ABSORB_TIME)
                elseif STATUS_MSG:contains(a.message) and spell.status and spell.status == a.param then
                    apply_debuff(t.id, spell.status, spell.id, act.actor_id, (blu and not spell.duration) and blu[2] or nil)
                elseif STATUS_MSG:contains(a.message) and a.param and a.param > 0 and is_monster(t.id) then
                    -- The game names the status that landed, but the resources give this spell no
                    -- status (or another one): track what the game said. With no known time (Blue
                    -- Magic's table aside) it has no timer until a "wears off" teaches one.
                    local key = row_key(a.param)
                    apply_debuff(t.id, key, spell.id, act.actor_id, (blu and blu[1] == a.param) and blu[2] or false)
                elseif RESIST_MSG:contains(a.message) and (spell.status or blu) and is_monster(t.id) then
                    note_resist(t.id, spell.name, act.actor_id)
                elseif IMMUNE_MSG:contains(a.message) then
                    local mob = mob_name(t.id)
                    if memory.set_immune(mob, spell.name, true) then share_send('immune', mob, spell.name, 1) end
                end
            end
        end
        return
    end

    -- 4. A mob that acts isn't asleep, petrified or terrorized any more
    -- An interrupted TP move or spell (param 28787) isn't the mob acting: a stun interrupts
    -- whatever the mob was readying, so that packet comes right after the stun lands (2.6).
    -- A stun row also gets a second's grace for an action already on its way.
    if ACT_CATS[cat] and ailing[act.actor_id] and act.param ~= INTERRUPTED then
        local rows, t = ailing[act.actor_id], now()
        for _, st in ipairs(ACTS_ENDS) do
            local e = rows[st]
            if e and not (st == 10 and e.cast and t - e.cast < STUN_GRACE) then rows[st] = nil end
        end
    end

    -- 5. Mob moves that erase debuffs
    if cat == 11 then
        for _, t in ipairs(act.targets) do
            local a = t.actions and t.actions[1]
            if a and ailing[t.id] then
                if a.message == ERASE_MSG and ERASE_MOVES[act.param] then
                    ailing[t.id] = nil
                elseif a.message == DISAPPEARS_MSG and a.param then
                    ailing[t.id][row_key(a.param)] = nil
                end
            end
        end
        return
    end

    -- 3. Avatar blood pacts (category 13): the message names the status
    if cat == 13 then
        local pet = windower.ffxi.get_mob_by_target('pet')
        local mine = pet and pet.id == act.actor_id
        local r = res.job_abilities[act.param] or (res.monster_abilities and res.monster_abilities[act.param])
        local name = (r and (r.en or r.name)) or ('Blood Pact ' .. act.param)
        for _, t in ipairs(act.targets) do
            local a = t.actions and t.actions[1]
            if a and PACT_MSG:contains(a.message) and a.param and a.param > 0 and is_monster(t.id)
                    and settings.abilities then
                local actor = mine and player_id or act.actor_id
                local caster = mine and player_name or caster_name(act.actor_id)
                local d, learned = duration_for(name, PACT_TIME[act.param], caster, false)
                put(t.id, row_key(a.param), {kind = 'ja', name = name, duration = d, learned = learned,
                    actor = actor, caster = caster, learn = name, base = PACT_TIME[act.param]})
            end
        end
        return
    end

    -- 3: weapon skills, and abilities that strike like one (Angon, Tomahawk); the message says
    -- which. 6: job abilities (and Corsair shots). 14: steps and flourishes. 15: Rune Fencer.
    if cat == 3 or cat == 6 or cat == 14 or cat == 15 then
        local shot = cat == 6 and SHOTS[act.param]
        for _, t in ipairs(act.targets) do
            local a = t.actions and t.actions[1]
            if shot then
                -- the boost applies even when the shot fails; only "no effect" (323) doesn't count
                if a and a.message ~= 323 then handle_shot(t.id, shot) end
            elseif a then
                if not inc_ability(act, a, t.id) and cat == 3 then
                    inc_weaponskill(act, a, t.id)
                end
                inc_add_effect(act, a, t.id)
            end
        end
    elseif cat == 1 or cat == 2 then
        -- melee and ranged hits: only their additional effects (a weapon that stuns, paralyzes...)
        for _, t in ipairs(act.targets) do
            for _, a in ipairs(t.actions or {}) do inc_add_effect(act, a, t.id) end
        end
    end
end

-- The game says it wore off: that's how long it really lasted, for whoever cast it. A time that
-- came from another of your characters isn't learned here (that character learns it itself).
local function wore_off(e)
    if not e.learn or not e.caster or not settings.learn or e.shared then return end
    if e.actor ~= player_id and not settings.learn_others then return end
    local key = learn_key(e.learn, e.sab)
    if memory.learn(e.caster, key, now() - e.cast, e.base) then
        dbg.note(string.format('[learned] %s for %s: %d s', key, e.caster, memory.duration(e.caster, key)))
        if e.actor == player_id then share_send('learn', e.caster, key, memory.duration(e.caster, key)) end
    end
end

local function remove_status(target, status)
    local effects = ailing[target]
    if not effects then return end
    local key = row_key(status)
    if effects[key] then wore_off(effects[key]) end
    effects[key] = nil
    for k, e in pairs(effects) do
        if e.also then
            for _, s in ipairs(e.also) do
                if s == status then effects[k] = nil break end
            end
        end
    end
end

function inc_action_message(arr)
    if DEATH_MSG:contains(arr.message_id) then
        ailing[arr.target_id] = nil
    elseif WEAR_MSG:contains(arr.message_id) then
        remove_status(arr.target_id, arr.param_1)
    end
end

-- Drops mobs that died out of range of the death message (their id comes back with the next
-- spawn), mobs long gone, and, with hide_below_zero, expired timers.
-- Clean-up every 2 seconds:
--  * a dead mob (0% HP, or dead status) loses its rows;
--  * a mob that's gone (despawned, or out of range) for 10 s loses them, and one that went away
--    and comes back at full HP is a new spawn that took the old one's id (the game reuses ids:
--    Walk of Echoes' waves showed old Elegies on new mobs), so it starts clean;
--  * a timer that ran out without a "wears off" counts up for a while (overtime), then goes:
--    after 60 s, or half its duration if that's longer;
--  * with hide_below_zero, an expired timer goes at once.
local absent_since = {}   -- [mob id] = when it was first seen missing

local function sweep(t)
    for k, info in pairs(shared_pending) do
        if t - info.t > 5 then shared_pending[k] = nil end
    end
    for id in pairs(absent_since) do
        if not ailing[id] then absent_since[id] = nil end
    end
    for id, effects in pairs(ailing) do
        if id ~= TEST_ID then
            local mob = windower.ffxi.get_mob_by_id(id)
            local here = mob and mob.valid_target
            if mob and (mob.hpp == 0 or mob.status == 2 or mob.status == 3) then
                ailing[id], absent_since[id] = nil, nil
            elseif not here then
                absent_since[id] = absent_since[id] or t
                if t - absent_since[id] >= 10 then ailing[id], absent_since[id] = nil, nil end
            elseif absent_since[id] and mob.hpp == 100 then
                ailing[id], absent_since[id] = nil, nil       -- back at full HP: a new spawn
            else
                absent_since[id] = nil
                for effect, e in pairs(effects) do
                    local r = remains(e, t)
                    if r and r <= 0 and (settings.hide_below_zero or -r > math.max(60, (e.duration or 0) / 2)) then
                        effects[effect] = nil
                    end
                end
                if next(effects) == nil then ailing[id] = nil end
            end
        end
    end
end

------------------------------------------------------------------------------------------
-- What to show
------------------------------------------------------------------------------------------

local function showable(m)
    return m and m.valid_target and (m.claim_id ~= 0 or m.spawn_type == 16)
end

function get_target()
    local t = windower.ffxi.get_mob_by_target('t')
    if settings.target == 'bt' then
        t = windower.ffxi.get_mob_by_target('bt')
    elseif settings.target == 'auto' and not showable(t) then
        t = windower.ffxi.get_mob_by_target('bt')
    end
    return showable(t) and t or nil
end

local function passes(name)
    if settings.mode == 'whitelist' then return settings.whitelist:contains(name) end
    return not settings.blacklist:contains(name)
end

local SORTS = {
    time = function(a, b)
        local ra, rb = a.remains, b.remains
        if ra and rb and ra ~= rb then return ra < rb end
        if (ra == nil) ~= (rb == nil) then return ra ~= nil end
        return a.seq < b.seq
    end,
    name = function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.seq < b.seq
    end,
    cast = function(a, b) return a.seq < b.seq end,
}

-- {title, id, rows = {{name, remains, duration, mine, color, seq}}} or nil
------------------------------------------------------------------------------------------
-- Test mode (//ail test): a fake mob with sample debuffs, so the window can be placed and sized
-- without fighting. The rows go through the same filters, sorting and drawing as real ones,
-- and each one is cast again a few seconds after it runs out, so the window never empties.
------------------------------------------------------------------------------------------

local TEST_LENGTH = 600      -- turns itself off after 10 minutes
local test_until = nil

-- {kind, name or spell id, duration, mine, seconds already gone}
local TEST_ROWS = {
    {'spell', 24, 120, true, 15},                 -- Dia II
    {'spell', 79, 180, false, 40},                -- Slow II, someone else's
    {'step', 'Box Step', 120, true, 30, 3},       -- Box Step lv.3
    {'ws', 'Armor Break', 180, true, 150},
    {'spell', 58, 120, false, 112},               -- Paralyze, about to wear off
    {'spell', 59, nil, true, 0},                  -- Silence: no known duration
    {'resist', 'Gravity II', nil, true, 0, 2},    -- resisted twice
}

local function fill_test(t)
    ailing[TEST_ID] = {}
    for i, r in ipairs(TEST_ROWS) do
        local e = {kind = r[1], duration = r[3], actor = r[4] and player_id or 0,
            cast = t - r[5], seq = i}
        if r[1] == 'spell' then
            e.id = r[2]
        else
            e.name = r[2]
            if r[1] == 'resist' then
                e.count, e.label = r[6], fmt('%s (%d)', r[2], r[6])
            elseif r[6] then e.label = fmt('%s lv.%d', r[2], r[6]) end
        end
        ailing[TEST_ID]['test' .. i] = e
    end
end

local function test_model(t)
    if not ailing[TEST_ID] then fill_test(t) end
    for _, e in pairs(ailing[TEST_ID]) do
        e.actor = (e.actor ~= 0) and player_id or 0
        if e.duration and t - e.cast > e.duration + 5 then e.cast = t end
    end
    return {name = 'Test Dummy', id = TEST_ID, valid_target = true}
end

function set_test(on)
    if on then
        test_until = now() + TEST_LENGTH
        ui.testing = true
        ailing[TEST_ID] = nil
        log('Test window on: a fake mob with sample debuffs. //ail test again to stop '
            .. '(it stops by itself after 10 minutes).')
        if not settings.nui.visible then log('The window is turned off: //ail show to see it.') end
    else
        test_until = nil
        ui.testing = false
        ailing[TEST_ID] = nil
        log('Test window off.')
    end
end

function build_model()
    local t = now()
    local target
    if test_until then
        if t > test_until then
            set_test(false)
        else
            target = test_model(t)
        end
    end
    target = target or get_target()
    if not target then return nil end

    local rows = {}
    local active = {}
    local resisted = {}
    local flash = tonumber(settings.flash) or 0
    local blink = math.floor(t * 4) % 2 == 0      -- on/off four times a second
    for effect, e in pairs(ailing[target.id] or {}) do
      if e.kind == 'resist' then
        if settings.resists and passes(e.name) then
            resisted[#resisted + 1] = {name = e.label, tag = 'resisted', seq = e.seq, sortname = e.name}
        end
      else
        local name = e.name
        if e.kind == 'spell' then
            local spell = res.spells[e.id]
            name = spell and spell.name or ('Spell ' .. e.id)
        end
        local r = remains(e, t)
        if passes(name) and not (r and r <= 0 and settings.hide_below_zero) then
            local mine = e.actor == player_id
            -- (a debuff no longer than twice the flash time, a stun, say, doesn't flash: it'd flash throughout)
            local flashing = flash > 0 and r and r > 0 and r <= flash and e.duration and e.duration > flash * 2
            rows[#rows + 1] = {
                name = (e.label or name) .. (e.shots and (' +' .. e.shot_name .. (e.shots > 1 and ' x2' or '')) or ''),
                remains = r and math.max(0, r), duration = e.duration, mine = mine,
                over = (settings.overtime and r and r <= 0) and -r or nil,
                color = rgb_hex(mine and settings.colors.player or settings.colors.others),
                seq = e.seq, learned = e.learned,
                flash = flashing and (blink and 'on' or 'off') or nil,
            }
        end
        active[name] = true
      end
    end
    table.sort(rows, SORTS[settings.sort] or SORTS.time)
    -- resisted spells after the debuffs, A to Z
    table.sort(resisted, function(a, b) return a.sortname < b.sortname end)
    for _, r in ipairs(resisted) do rows[#rows + 1] = r end

    -- Spells this kind of mob is immune to, after the debuffs (not ones that are on it now)
    if settings.immune then
        local list = target.id == TEST_ID and {Gravity = true} or memory.immune_list(target.name)
        local names = {}
        for spell in pairs(list or {}) do
            if not active[spell] and passes(spell) then names[#names + 1] = spell end
        end
        table.sort(names)
        for _, spell in ipairs(names) do
            rows[#rows + 1] = {name = spell, immune = true, tag = 'immune', seq = math.huge}
        end
    end
    return {title = target.name, id = target.id, rows = rows}
end

local function update_text(model)
    if model and model.blank then
        box.current_string = 'Ailment'
        return
    end
    if not model or #model.rows == 0 then
        box.current_string = (model and settings.nui.always) and ('Ailment [' .. model.title .. ']') or ''
        return
    end
    local lines = {}
    for _, r in ipairs(model.rows) do
        local c = r.mine and get_color(player_id) or rgb_text(settings.colors.others)
        if r.flash == 'on' then c = '255,140,140' elseif r.flash == 'off' then c = '127,127,127' end
        if r.tag then
            lines[#lines + 1] = fmt('\\cs(127,127,127)%s: %s\\cr', r.name, r.tag)
        elseif settings.timers and r.over then
            lines[#lines + 1] = fmt('\\cs(127,127,127)%s: +%s\\cr', r.name, fmt_time(r.over))
        elseif settings.timers and r.remains and r.remains > 0 then
            lines[#lines + 1] = fmt('\\cs(%s)%s: %s\\cr', c, r.name, fmt_time(r.remains))
        else
            lines[#lines + 1] = fmt('\\cs(%s)%s\\cr', c, r.name)
        end
    end
    box.current_string = 'Ailment [' .. model.title .. ']\n\n' .. table.concat(lines, '\n')
end

local text_away = false   -- the text box hidden for a cutscene or menu

local function set_mode(m)
    if m == mode_now then return end
    mode_now = m
    if m == 'text' then
        ui.clear()
        text_away = false
        box:show()
    else
        box.current_string = ''
        box:hide()
    end
end

local function want_nui()
    return settings.nui.ui == 'nui' and ui.usable()
end

function update_box()
    local model = build_model()
    -- //ail always: with no target, a blank window, so you can see (and drag) where it is
    if not model and settings.nui.always then
        model = {title = 'Ailment', rows = {}, blank = true}
    end
    set_mode(want_nui() and 'nui' or 'text')
    if mode_now == 'nui' then
        ui.draw(model)
    else
        -- the text box hides in cutscenes and menus too (2.7)
        local away = ui.game_hidden()
        if away ~= text_away then
            text_away = away
            if away then box:hide() else box:show() end
        end
        if not away then update_text(model) end
    end
end

------------------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------------------

local function refresh_player()
    local p = windower.ffxi.get_player() or {}
    player_id, player_name = p.id or 0, p.name
end

windower.register_event('load', function()
    nexus.setup{
        nui = function() return mode_now == 'nui' and ui.module() or nil end,
        rects = function()
            local r, f = ui.rect()
            if mode_now ~= 'nui' or not r then return {} end
            return {nexus.box(r.x, r.y, r.w, r.h, f)}
        end,
        state = function() return {shown = settings.nui.visible, locked = settings.nui.locked} end,
        -- Ailment's own commands ('hide' is Debuffed's "remove expired timers", so hiding is 'show off')
        verbs = {show = 'show', hide = 'show off', toggle = 'toggle', lock = 'lock', unlock = 'unlock'},
    }
    nexus.watch(true)     -- where the other windows are, for docking (Nexus 1.1)
    refresh_player()
    if imported then log('Copied your settings from Debuffed (its files aren\'t changed).') end
    ui.init(settings, {
        on_fail = function(msg)
            log('nui can\'t draw (' .. tostring(msg) .. '): using the text box.')
        end,
        save = function() settings:save() end,
        windows = function() return nexus.windows() end,
        on_dock = function(d)
            if d then log(fmt('Docked to %s (%s).', d.to, d.side == 'bottom' and 'under it' or d.side == 'top'
                and 'above it' or d.side == 'left' and 'left of it' or 'right of it'))
            else log('Undocked.') end
        end,
    })
end)

windower.register_event('login', function()
    refresh_player()
end)

windower.register_event('logout', 'zone change', function()
    ailing = {}
    memory.save(true)
end)

windower.register_event('unload', function()
    nexus.unload()
    dbg.close()
    memory.save(true)
    ui.unload()
end)

windower.register_event('ipc message', function(msg)
    if not settings.share or type(msg) ~= 'string' or msg:sub(1, #SHARE_TAG) ~= SHARE_TAG then return end
    local f = {}
    for part in (msg:sub(#SHARE_TAG + 1) .. '|'):gmatch('([^|]*)|') do f[#f + 1] = part end
    if f[1] == 'apply' then
        local target, key = tonumber(f[2]), tonumber(f[3]) or f[3]
        if not target then return end
        local info = {duration = tonumber(f[4]), caster = f[5], t = now()}
        local e = ailing[target] and ailing[target][key]
        if e and e.caster == info.caster and now() - e.cast < 5 then
            take_shared(e, info)
        else
            shared_pending[target .. '|' .. tostring(key)] = info
        end
    elseif f[1] == 'learn' then
        memory.take(f[2], f[3], tonumber(f[4]))
    elseif f[1] == 'immune' then
        memory.set_immune(f[2], f[3], f[4] == '1')
    end
end)

-- Zoning (2.9): the game's zone-out request; the server's answer is 0x00B below
windower.register_event('outgoing chunk', function(id)
    if id == 0x00D then ui.zone_out() end
end)

windower.register_event('incoming chunk', function(id, data)
    if id == 0x00B then
        ui.zone_out()
    elseif id == 0x076 then
        parse_party_buffs(data)
    elseif id == 0x028 then
        local act = windower.packets.parse_action(data)
        if dbg.on then dbg.before(act) end
        inc_action(act)
        if dbg.on then dbg.after(act) end
    elseif id == 0x029 then
        local arr = {}
        arr.actor_id = data:unpack('I', 0x05)
        arr.target_id = data:unpack('I', 0x09)
        arr.param_1 = data:unpack('I', 0x0D)
        arr.message_id = data:unpack('H', 0x19) % 32768
        if dbg.on then dbg.message(arr) end
        inc_action_message(arr)
        if dbg.on then dbg.message_after(arr) end
    end
end)

windower.register_event('prerender', function()
    local curr = now()
    nexus.tick()
    ui.tick(curr)
    sample_tp(curr)
    if curr > frame_time + settings.interval then
        frame_time = curr
        if player_id == 0 or not player_name then refresh_player() end
        memory.save(false, curr)
        if curr > last_sweep + 2 then
            last_sweep = curr
            sweep(curr)
        end
        update_box()
    end
end)

windower.register_event('mouse', function(type, x, y, delta, blocked)
    if mode_now ~= 'nui' then return end
    return ui.mouse(type, x, y, blocked)
end)

------------------------------------------------------------------------------------------
-- Commands
------------------------------------------------------------------------------------------

-- A spell, or one of the tracked abilities / weapon skills, by name (* and ?, any case).
local function find_spell(name)
    local lname = name:lower()
    local spell = res.spells:with('name', windower.wc_match-{name})
    if spell then return spell end
    for _, s in pairs(res.spells) do
        if s.name and windower.wc_match(s.name:lower(), lname) then return s end
    end
    for _, track in ipairs({JA_TRACK, STEP_TRACK, WS_TRACK}) do
        for _, t in pairs(track) do
            if windower.wc_match(t.name:lower(), lname) then return {name = t.name} end
        end
    end
end

local function on_off(arg, current)
    if arg == 'on' or arg == 'true' then return true end
    if arg == 'off' or arg == 'false' then return false end
    return not current
end

-- In the chat log (print goes to the Windower console). 0x1F <n> switches the chat colour: the
-- command in white (1), the description in the line's own colour (207).
local function help()
    local C, D = string.char(0x1F, 1), string.char(0x1F, 207)
    windower.add_to_chat(207, fmt('%s v%s  -  //ail or //ailment:', _addon.name, _addon.version))
    local lines = {
        {'mode', 'Switch between blacklist and whitelist mode'},
        {'timers', 'Toggle the timers'},
        {'hide', 'Toggle removing effects when their timer reaches 0'},
        {'sort time|name|cast', 'Order of the list (soonest to wear first, A-Z, or as cast)'},
        {'target t|bt|auto', 'Watch your target, your battle target, or target then battle target'},
        {'abilities | ws [on|off]', 'Track job abilities and steps / weapon skills'},
        {'blacklist|whitelist add|remove <name>', 'Add or remove a spell, ability or weapon skill (* and ? work)'},
        {'list', 'Show both lists'},
        {'test', 'Show the window with a fake mob and sample debuffs (again to stop)'},
        {'stunguess [on|off]', 'A stunning weapon skill\'s hit shows "(stun?)" until the mob acts or the stun ends'},
        {'overtime [on|off]', 'After a timer runs out, count up (+0:12) until it wears off'},
        {'flash <seconds>', 'Flash a debuff in its last seconds (default 5, 0 = off)'},
        {'learned [<character>]', 'Learned durations: yours, or another caster\'s'},
        {'learned clear [<spell>|<character>]', 'Forget yours (all, or one spell), or a caster\'s'},
        {'learn [on|off] | learn others [on|off]', 'Learn real durations from "wears off" / for other people too'},
        {'share [on|off]', 'Share times with your other characters on this PC'},
        {'resists [on|off]', 'Show resisted debuff spells on the target, with a count: Jettatura (2) (on)'},
        {'immune [on|off|clear [all]]', 'Show immunities / forget the target\'s (or every mob\'s)'},
        {'interval <value>', 'Refresh interval in seconds (default 0.1)'},
        {'show [off] | toggle', 'Turn the window on (or off), or flip it'},
        {'lock | unlock', 'Stop or allow dragging the window'},
        {'dock [<window> [top|bottom|left|right] | off | snap [on|off] | gap <n>]', 'Dock to another nui window (needs Nexus 1.1), or drag it there'},
        {'cutscene [on|off]', 'Hide in cutscenes and NPC conversations (on)'},
        {'moghouse [on|off]', 'Hide in the Mog House (on)'},
        {'menus [on|off]', 'Hide while a game menu is open, out of combat (on)'},
        {'always [on|off]', 'Keep the window up all the time, blank when there\'s nothing to show'},
        {'bars | empty [on|off]', 'Time gauges / show "No debuffs"'},
        {'size <50-300> | width <px> | scale ui|one|<n> | crisp [on|off]', 'Window size'},
        {'pos <x> <y>', 'Window position in UI pixels'},
        {'reload | unload', 'Reload or unload the addon'},
        {'debug [all|file|off]', 'Log what the game sends and what Ailment tracks (chat + data/debug/; file: every action, file only)'},
        {'ui [text|nui]', 'How it draws and nui\'s status / switch to text box or game window'},
    }
    for _, l in ipairs(lines) do
        windower.add_to_chat(207, fmt('  %s%s%s - %s', C, l[1], D, l[2]))
    end
end

windower.register_event('addon command', function(command1, command2, ...)
    if nexus.command(command1, command2, ...) then return end
    local args = L{...}
    command1 = command1 and command1:lower() or nil
    command2 = command2 and command2:lower() or nil
    local n = settings.nui
    local name = args:concat(' ')

    if command1 == 'm' or command1 == 'mode' then
        settings.mode = settings.mode == 'blacklist' and 'whitelist' or 'blacklist'
        log(fmt('Changed to %s mode.', settings.mode))
    elseif command1 == 't' or command1 == 'timers' then
        settings.timers = not settings.timers
        log(fmt('Timer display %s.', settings.timers and 'enabled' or 'disabled'))
    elseif command1 == 'i' or command1 == 'interval' then
        local v = tonumber(command2)
        if not v or v < 0 then
            error('interval needs a number of seconds, e.g. //dbf interval 0.1')
            return
        end
        settings.interval = v
        log(fmt('Refresh interval set to %s seconds.', settings.interval))
    elseif command1 == 'h' or command1 == 'hide' then
        settings.hide_below_zero = not settings.hide_below_zero
        log(fmt('Timers that reach 0 will be %s.', settings.hide_below_zero and 'hidden' or 'shown'))
    elseif command1 == 'sort' then
        if not SORTS[command2 or ''] then
            log('Sort is ' .. settings.sort .. ' (time, name or cast).')
            return
        end
        settings.sort = command2
        log('Sorted by ' .. command2 .. '.')
    elseif command1 == 'target' then
        if not S{'t', 'bt', 'auto'}:contains(command2 or '') then
            log('Watching ' .. settings.target .. ' (t, bt or auto).')
            return
        end
        settings.target = command2
        log('Watching ' .. command2 .. '.')
    elseif command1 == 'abilities' or command1 == 'ja' or command1 == 'ws' or command1 == 'weaponskills' then
        local key = (command1 == 'ws' or command1 == 'weaponskills') and 'weaponskills' or 'abilities'
        settings[key] = on_off(command2, settings[key])
        log((key == 'abilities' and 'Job abilities' or 'Weapon skills') .. ' ' .. (settings[key] and 'tracked.' or 'not tracked.'))
    elseif command1 == 'reload' or command1 == 'r' then
        windower.send_command('lua reload ' .. _addon.name)
        return
    elseif command1 == 'unload' or command1 == 'u' then
        windower.send_command('lua unload ' .. _addon.name)
        return
    elseif command1 == 'flash' then
        local v = tonumber(command2)
        if not v or v < 0 or v > 60 then
            log('Flash: last ' .. settings.flash .. ' s (0 = off). //ail flash <0-60>')
            return
        end
        settings.flash = v
        log(v == 0 and 'Flashing off.' or ('Debuffs flash in their last ' .. v .. ' s.'))
    elseif command1 == 'stunguess' then
        settings.stunguess = on_off(command2, settings.stunguess)
        log('Stunning weapon skills ' .. (settings.stunguess and 'show "(stun?)" until the mob acts or the stun ends.'
            or 'show nothing (the game doesn\'t say when their stun lands).'))
    elseif command1 == 'overtime' then
        settings.overtime = on_off(command2, settings.overtime)
        log('After a timer runs out: ' .. (settings.overtime and 'count up (+0:12).' or 'show --.'))
    elseif command1 == 'learn' then
        if command2 == 'others' then
            settings.learn_others = on_off(args[1], settings.learn_others)
            log('Learning other people\'s durations ' .. (settings.learn_others and 'on.' or 'off.'))
        else
            settings.learn = on_off(command2, settings.learn)
            log('Learning durations ' .. (settings.learn and 'on.' or 'off (base durations).'))
        end
    elseif command1 == 'share' then
        settings.share = on_off(command2, settings.share)
        log('Sharing with your other characters ' .. (settings.share and 'on.' or 'off.'))
    elseif command1 == 'learned' then
        -- //ail learned [<character>] | learned clear [<spell> | <character>]
        local raw = L{...}
        if command2 == 'clear' then
            local what = raw:concat(' ')
            local char = memory.find_char(what)
            local n
            if what == '' then
                n = memory.forget(player_name, nil)
                char = player_name
            elseif char and char ~= player_name then
                n = memory.forget(char, nil)
            else
                char = player_name
                n = memory.forget(player_name, what)
            end
            memory.save(true)
            log(fmt('Forgot %d learned duration%s for %s.', n, n == 1 and '' or 's', tostring(char)))
            return
        end
        local char = command2 and (memory.find_char(command2) or command2) or player_name
        local t = memory.learned[char or ''] or {}
        local keys = {}
        for k in pairs(t) do keys[#keys + 1] = k end
        table.sort(keys)
        if #keys == 0 then
            log('Nothing learned for ' .. tostring(char) .. ' yet: a debuff is learned when the game says it wore off.')
        else
            log('Learned for ' .. tostring(char) .. ':')
        end
        for _, k in ipairs(keys) do log(fmt('  %s: %s', k, fmt_time(t[k]))) end
        if not command2 then
            local others = {}
            for c in pairs(memory.learned) do
                if c ~= player_name then others[#others + 1] = c end
            end
            table.sort(others)
            if #others > 0 then log('Also learned for: ' .. table.concat(others, ', ') .. ' (//ail learned <name>)') end
        end
        return
    elseif command1 == 'resists' or command1 == 'resist' then
        settings.resists = on_off(command2, settings.resists)
        log('Resisted spells ' .. (settings.resists and 'shown, with how many times: Jettatura (2).' or 'hidden.'))
        settings:save()
    elseif command1 == 'immune' then
        if command2 == 'clear' then
            local all = args[1] and args[1]:lower() == 'all'
            local target = get_target()
            if not all and not target then
                log('Target the mob first, or //ail immune clear all.')
                return
            end
            local n = memory.clear_immune(not all and target.name or nil)
            memory.save(true)
            log(all and fmt('Forgot the immunities of %d mob%s.', n, n == 1 and '' or 's')
                or ('Forgot ' .. target.name .. '\'s immunities.'))
            return
        elseif command2 == 'on' or command2 == 'off' then
            settings.immune = command2 == 'on'
            log('Immunities ' .. (settings.immune and 'shown.' or 'hidden.'))
        else
            local target = get_target()
            local list = target and memory.immune_list(target.name)
            local names = {}
            for k in pairs(list or {}) do names[#names + 1] = k end
            table.sort(names)
            local count = 0
            for _ in pairs(memory.immune) do count = count + 1 end
            log(fmt('Immunities known for %d mob%s.', count, count == 1 and '' or 's'))
            if target then
                log(target.name .. ': ' .. (#names == 0 and '(none known)' or table.concat(names, ', ')))
            end
            return
        end
    elseif command1 == 'debug' then
        if command2 == 'off' or (dbg.on and command2 ~= 'all' and command2 ~= 'on' and command2 ~= 'file') then
            dbg.set(nil)
        else
            dbg.set((command2 == 'all' or command2 == 'file') and command2 or 'on')
        end
        return
    elseif command1 == 'test' then
        set_test(command2 == 'on' or (command2 ~= 'off' and not test_until))
        return
    elseif command1 == 'list' then
        log('Mode: ' .. settings.mode)
        for _, which in ipairs({'whitelist', 'blacklist'}) do
            local names = {}
            for k in pairs(settings[which]) do names[#names + 1] = tostring(k) end
            table.sort(names)
            log(which .. ': ' .. (#names == 0 and '(empty)' or table.concat(names, ', ')))
        end
        return
    elseif list_commands:containskey(command1) then
        if not sort_commands:containskey(command2) then
            log('Usage: //dbf ' .. command1 .. ' add|remove <name>')
            return
        end
        local spell = find_spell(name)
        command1 = list_commands[command1]
        command2 = sort_commands[command2]
        if spell == nil then
            error(fmt('No spell, ability or weapon skill matches: %s', name))
            return
        elseif command2 == 'add' then
            settings[command1]:add(spell.name)
            log(fmt('Added to %s: %s', command1, spell.name))
        else
            settings[command1]:remove(spell.name)
            log(fmt('Removed from %s: %s', command1, spell.name))
        end
    elseif command1 == 'show' or command1 == 'toggle' then
        if command1 == 'toggle' then
            n.visible = not n.visible
        else
            n.visible = command2 ~= 'off'
        end
        log('Window ' .. (n.visible and 'on.' or 'off.'))
    elseif command1 == 'lock' or command1 == 'unlock' then
        n.locked = command1 == 'lock' and on_off(command2, n.locked) or false
        log('Window ' .. (n.locked and 'locked.' or 'unlocked.'))
    elseif command1 == 'dock' then
        -- //ail dock | dock <window> [top|bottom|left|right] | dock off | dock snap [on|off] | dock gap <n>
        local raw = L{...}
        local list = nexus.windows()
        if command2 == 'off' then
            n.dock = {to = '', side = 'bottom', off = 0, rect = 1}
            log('Undocked (the window stays where it is).')
        elseif command2 == 'snap' then
            n.dock_snap = on_off(raw[1], n.dock_snap)
            log('Snapping when dragged near another window ' .. (n.dock_snap and 'on.' or 'off.'))
        elseif command2 == 'gap' then
            local v = tonumber(raw[1])
            if not v or v < -20 or v > 50 then error('dock gap <-20 to 50>') return end
            n.dock_gap = v
            log('Space between docked frames: ' .. v .. '.')
        elseif command2 then
            local want = command2
            local found
            for name in pairs(list) do
                if name:lower() == want then found = name break end
            end
            if not found then
                for name in pairs(list) do
                    if name:lower():sub(1, #want) == want then found = name break end
                end
            end
            if not found then
                if not nexus.active() then
                    error('Docking needs Nexus 1.1 loaded (it says where the other windows are).')
                else
                    error('No window called ' .. command2 .. ' is showing. //ail dock lists them.')
                end
                return
            end
            local side = (raw[1] or 'bottom'):lower()
            if side == 'below' or side == 'under' then side = 'bottom' elseif side == 'above' then side = 'top' end
            if not S{'top', 'bottom', 'left', 'right'}:contains(side) then error('Side: top, bottom, left or right.') return end
            n.dock = {to = found, side = side, off = 0, rect = 1}
            log(fmt('Docked to %s (%s).', found, side))
        else
            local d, present = ui.dock_status()
            if d then
                log(fmt('Docked to %s, %s side%s.', d.to, d.side, present and '' or ' (not showing right now: staying put)'))
            else
                log('Not docked. Drag the window against another one to dock it, or //ail dock <window> [side].')
            end
            local names = {}
            for name in pairs(list) do names[#names + 1] = name end
            table.sort(names)
            if not nexus.active() then
                log('Docking needs Nexus 1.1 loaded: it says where the other windows are.')
            else
                log('Windows to dock to: ' .. (#names == 0 and '(none showing)' or table.concat(names, ', ')))
            end
            log('Snap when dragged near: ' .. (n.dock_snap and 'on' or 'off') .. ', gap ' .. tostring(n.dock_gap) .. '.')
            return
        end
    elseif command1 == 'cutscene' or command1 == 'cutscenes' then
        settings.nui.hide_in_cutscene = on_off(command2, settings.nui.hide_in_cutscene)
        log(settings.nui.hide_in_cutscene and 'Hides in cutscenes and NPC conversations.'
            or 'Stays up in cutscenes and NPC conversations.')
        settings:save()
    elseif command1 == 'moghouse' or command1 == 'mh' then
        settings.nui.hide_in_mog_house = on_off(command2, settings.nui.hide_in_mog_house)
        log(settings.nui.hide_in_mog_house and 'Hides in the Mog House.' or 'Stays up in the Mog House.')
        settings:save()
    elseif command1 == 'menu' or command1 == 'menus' then
        settings.nui.hide_in_menus = on_off(command2, settings.nui.hide_in_menus)
        log(settings.nui.hide_in_menus and 'Hides while a game menu is open.'
            or 'Stays up while game menus are open.')
        settings:save()
    elseif command1 == 'always' then
        n.always = on_off(command2, n.always)
        log(n.always and 'The window stays up all the time (blank with no target or no debuffs).'
            or 'The window shows only when your target has a debuff.')
    elseif command1 == 'bars' or command1 == 'empty' or command1 == 'crisp' then
        local key = command1
        n[key] = on_off(command2, n[key])
        log(command1 .. ' ' .. (n[key] and 'on.' or 'off.'))
    elseif command1 == 'size' then
        local v = tonumber(command2)
        if not v or v < 50 or v > 300 then error('size: 50 to 300 (percent)') return end
        n.size = v
        log('Size ' .. v .. '%.')
    elseif command1 == 'width' then
        local v = tonumber(command2)
        if not v or v < 100 or v > 600 then error('width: 100 to 600') return end
        n.width = v
        log('Width ' .. v .. '.')
    elseif command1 == 'scale' then
        if command2 == 'ui' or command2 == 'one' or tonumber(command2) then
            n.scale = command2
        end
        log('Scale: ' .. tostring(n.scale) .. ' (' .. ui.scale_line() .. ')')
    elseif command1 == 'pos' then
        local x, y = tonumber(command2), tonumber(args[1])
        if not x or not y then error('pos <x> <y>') return end
        n.pos.x, n.pos.y = x, y
    elseif command1 == 'mouse' then
        if command2 == 'ui' or command2 == 'window' then n.mouse = command2 end
        log('Mouse coordinates read as ' .. n.mouse .. ' pixels.')
    elseif command1 == 'ui' then
        if command2 == 'text' or command2 == 'nui' then
            n.ui = command2
            log('Drawing with ' .. (command2 == 'nui' and 'the game window (nui).' or 'the text box.'))
        else
            log('Drawing: ' .. (mode_now or '?') .. '. ' .. ui.status_line())
            log(ui.hidden_line())
            return
        end
    elseif command1 == nil or command1 == 'help' then
        help()
        return
    else
        -- one line, not the whole list: other addons (Nexus) may send words we don't know
        log('Unknown command: ' .. command1 .. ' (//ail help for the list).')
        return
    end
    settings:save()
end)
