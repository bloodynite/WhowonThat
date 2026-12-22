-- Roll animations: unpredictable reveal order, live reel motion without bar spoilers, class FX bounds,
-- proper suspense timing (never dimming spinning rows or off-spec rolls), and raid cascade speed.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local function frames(w, me, n, dt)
    dt = dt or 0.05
    for _ = 1, n do
        w:advance(dt)
        for _, name in ipairs({ "WhoWonThatRollWindow", "WhoWonThatLootToast", "WhoWonThatRollButtons" }) do
            local f = me.env[name]
            local tick = f and f:IsShown() and f:GetScript("OnUpdate")
            if tick then tick(f, dt) end
        end
    end
end

local function stepCheck(w, me, n, check)
    for i = 1, n do
        frames(w, me, 1, 0.05)
        check(i * 0.05)
    end
end

local function party(w, count)
    local specs = {
        { name = "Monra", class = "MAGE" },
        { name = "Brakk", class = "WARRIOR" },
        { name = "Seluna", class = "PRIEST" },
        { name = "Rax", class = "ROGUE" },
        { name = "Thorgrim", class = "PALADIN" },
    }
    local list = {}
    for i = 1, (count or 4) do
        list[i] = w:addClient(specs[i])
    end
    w:formGroup(list, "instance")
    w:enterInstance(list, DUNGEON)
    return list
end

local function rowsByName(me)
    local out = {}
    for _, f in ipairs(me.frames) do
        if f.numBg and f:IsShown() and f.name then
            out[f.name:GetText()] = f
        end
    end
    return out
end

return {
    { "the winner is not always the last roll to land", function(w, t)
        local list = party(w, 4)
        local me = list[1]
        w:encounter(1, "Glubtok")
        local winnerNotLast = 0
        for round = 1, 10 do
            local d = w:drop(1, item(100 + round, "Sword " .. round, "0070dd"))
            d:roll("Monra", "need", 20):roll("Brakk", "need", 99):roll("Seluna", "need", 50)
                :roll("Rax", "need", 70):finish("Brakk")
            local settled = {}
            local seen = {}
            stepCheck(w, me, 90, function()
                local cur = me.ns.RW.current
                if cur then
                    for _, p in ipairs(cur.list) do
                        if p.shown and not seen[p.short] then
                            seen[p.short] = true
                            settled[#settled + 1] = p.short
                        end
                    end
                end
            end)
            t.eq(#settled, 4, "all four settled on round " .. round)
            if settled[4] ~= "Brakk" then
                winnerNotLast = winnerNotLast + 1
            end
            t.has(World.screen(me), "Brakk wins!")
            w:advance(15)
        end
        t.ok(winnerNotLast > 0, "winner landed before the end in " .. winnerNotLast .. " of 10 drops")
        t.eq(#me.errors, 0)
    end },

    { "a decided roll shows every number at once, none left spinning", function(w, t)
        local list = party(w, 4)
        local me = list[1]
        w:encounter(1, "Glubtok")
        w:drop(1, item(40, "Shiny Epic", "a335ee"))
            :roll("Monra", "need", 12):roll("Brakk", "need", 98)
            :roll("Seluna", "need", 55):roll("Rax", "need", 73)
            :finish("Brakk")
        frames(w, me, 4)
        local r = rowsByName(me)
        for name, roll in pairs({ Monra = 12, Brakk = 98, Seluna = 55, Rax = 73 }) do
            local row = r[name]
            t.ok(row ~= nil, name .. " row visible")
            t.eq(tonumber(row.num:GetText()), roll, name .. " shows its number at once")
            t.ok(row.fill:IsShown(), name .. " shows its bar: the number has landed")
        end
        me.ns.RW.RenderRoll()
        for name, roll in pairs({ Monra = 12, Brakk = 98, Seluna = 55, Rax = 73 }) do
            local row = r[name]
            t.eq(tonumber(row.num:GetText()), roll, name .. " stays numeric after RenderRoll")
            t.ok(row.fill:IsShown(), name .. " stays landed after RenderRoll")
        end
        frames(w, me, 100)
        t.has(World.screen(me), "Brakk wins!")
        t.eq(#me.errors, 0)
    end },

    { "a decided roll has no suspense and puts main-spec Need above off-spec Need", function(w, t)
        local list = party(w, 3)
        local me = list[1]
        w:encounter(1, "Glubtok")
        w:drop(1, item(41, "Caster Ring", "a335ee"))
            :roll("Monra", "need", 70):roll("Brakk", "needos", 95):roll("Seluna", "pass"):finish("Monra")
        local sawSuspense = false
        stepCheck(w, me, 40, function()
            local cur = me.ns.RW.current
            if cur and cur.suspenseOn then sawSuspense = true end
        end)
        t.ok(not sawSuspense, "no suspense on a decided roll")
        t.has(World.screen(me), "You won it!")
        w:advance(15)

        w:drop(1, item(42, "Caster Belt", "a335ee"))
            :roll("Monra", "need", 85):roll("Seluna", "need", 40):roll("Brakk", "needos", 99)
            :finish("Monra")
        frames(w, me, 4)
        local order = {}
        for name, row in pairs(rowsByName(me)) do
            order[#order + 1] = { name = name, y = row.y }
        end
        table.sort(order, function(a, b) return a.y < b.y end)
        t.eq(order[1].name, "Monra", "main-spec Need on top")
        t.eq(order[2].name, "Seluna", "then the other main-spec Need")
        t.eq(order[3].name, "Brakk", "off-spec Need below both")
        t.eq(#me.errors, 0)
    end },

    { "a decided roll shows no suspense: every row landed, the border glows into the finale and fades", function(w, t)
        local list = party(w, 3)
        local me = list[1]
        w:encounter(1, "Glubtok")
        w:drop(1, item(40, "Shiny Epic", "a335ee"))
            :roll("Monra", "need", 60):roll("Brakk", "need", 90):roll("Seluna", "need", 30)
            :finish("Brakk")
        frames(w, me, 1)
        local win = me.env.WhoWonThatRollWindow
        local cur = me.ns.RW.current
        t.ok(cur ~= nil, "drop is active")
        frames(w, me, 16)
        t.ok(not cur.suspenseOn, "no suspense on a decided roll")
        for _, p in ipairs(cur.list) do
            t.ok(p.shown, p.short .. " landed at once")
            t.eq(p.row:GetAlpha(), 1, p.short .. " stays at full brightness")
        end
        frames(w, me, 60)
        t.ok(cur.celebrated == true, "drop celebrated")
        t.ok(win.edge[1]:IsShown(), "border stays glowing into celebration")
        frames(w, me, 70)
        t.ok(not win.edge[1]:IsShown(), "border fades away after finale")
        t.eq(#me.errors, 0)
    end },

    { "all class effects and particles stay bounded inside the roll window", function(w, t)
        local classes = { "MAGE", "WARRIOR", "ROGUE", "HUNTER", "PRIEST", "PALADIN", "DRUID", "SHAMAN", "WARLOCK" }
        local list = {}
        for i, cls in ipairs(classes) do
            list[i] = w:addClient({ name = "C" .. cls:sub(1, 1) .. cls:sub(2):lower(), class = cls })
        end
        w:formGroup(list, "instance")
        w:enterInstance(list, DUNGEON)
        local me = list[1]
        w:encounter(1, "Glubtok")
        local leg = item(19019, "Thunderfury", "ff8000")
        local d = w:drop(1, leg)
        for i, c in ipairs(list) do
            d:roll(c.name, "need", i == 2 and 100 or (101 - i * 10))
        end
        d:finish(list[2].name)
        local win = me.env.WhoWonThatRollWindow
        local inner = win.rollPane.timerBg:GetWidth()
        local winW = win:GetWidth()
        local overflow = false
        stepCheck(w, me, 160, function()
            local cur = me.ns.RW.current
            if cur then
                for _, p in ipairs(cur.list) do
                    local row = p.row
                    if row and row:IsShown() then
                        if row.fill:IsShown() and row.fill:GetWidth() > inner + 0.01 then
                            overflow = true
                        end
                        if row.fx:IsShown() and row.fx:GetWidth() > inner + 0.01 then
                            overflow = true
                        end
                    end
                end
            end
            for _, pt in ipairs(win.motes.live) do
                if pt.x < 3 or pt.x > winW - 3 then
                    overflow = true
                end
            end
        end)
        t.ok(not overflow, "bars, class FX, and particles never overflow window bounds")
        local cur = me.ns.RW.current
        for _, p in ipairs(cur.list) do
            t.eq(p.row.dx or 0, 0, p.short .. " horizontal shake settled back to 0")
        end
        t.has(World.screen(me), "wins!")
        t.eq(#me.errors, 0)
    end },

    { "a 20-contender raid cascade finishes briskly", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local members = {}
        for i = 1, 24 do
            members[i] = { name = "Raider" .. i, class = "WARRIOR" }
        end
        me.group = { members = members, raid = true, list = { me } }
        w:encounter(1, "Ragnaros")
        local d = w:drop(1, item(16900, "Raid Helm", "a335ee"))
        for i = 1, 19 do
            d:roll("Raider" .. i, "need", 95 - i * 4)
        end
        d:roll("Monra", "need", 98)
        for i = 20, 24 do
            d:roll("Raider" .. i, "pass")
        end
        d:finish("Monra")
        frames(w, me, 110) -- 5.5s
        t.has(World.screen(me), "You won it!", "20-roller cascade settles and celebrates within 5.5s")
        t.eq(#me.errors, 0)
    end },

    { "no bar is drawn while a number spins, so it never hints at the result", function(w, t)
        local list = party(w, 2)
        local me = list[1]
        w:encounter(1, "Glubtok")
        w:drop(1, item(40, "Shiny Epic", "a335ee"))
            :roll("Monra", "need", 1):roll("Brakk", "need", 100):finish("Brakk")
        frames(w, me, 1)
        local cur = me.ns.RW.current
        local leaked = false
        stepCheck(w, me, 12, function()
            for _, p in pairs({ cur.players.Monra, cur.players.Brakk }) do
                if not p.shown and p.row.fill:IsShown() then
                    leaked = true
                end
            end
        end)
        t.ok(not leaked, "a spinning row shows no bar")
        frames(w, me, 60)
        t.has(World.screen(me), "Brakk wins!")
        t.eq(#me.errors, 0)
    end },

    { "roll buttons and loot toast animations run cleanly through fade-out", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        w:advance(0.1)
        me.slash("/wwt test")
        frames(w, me, 400) -- 20 seconds: buttons auto-roll + fade, demo roll + toast fade
        t.ok(not me.env.WhoWonThatRollButtons:IsShown(), "roll buttons finished and hid cleanly")
        t.ok(not me.env.WhoWonThatLootToast:IsShown(), "loot toast finished and hid cleanly")
        t.eq(#me.errors, 0)
    end },
}
