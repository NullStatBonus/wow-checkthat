local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

local function rows(count)
    local list = {}
    for i = 1, count do list[i] = { id = i, name = "Fixture " .. i } end
    return list
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " M15 idle flags, counts and character statistics", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expected = sample(st, "M15")
            local function first(key) return expected[key].v[1] end
            local friends = {}
            for i = 1, 21 do friends[i] = { bnetAccountID = i, online = i <= 6 } end
            local setup = {
                player = { level = 10 }, rest = { resting = true, exhaustion = 11400 },
                location = { indoors = true, facing = first("GetPlayerFacing") },
                social = { bnet = friends }, macros = rows(name == "era" and 1 or 9),
                stats = {
                    crit = first("GetCritChance"), dodge = first("GetDodgeChance"), parry = first("GetParryChance"),
                    spellCrit = { [2] = first("GetSpellCritChance(2)") }, rangedCrit = first("GetRangedCritChance"),
                    armorList = expected["UnitArmor(player)"].v, attackPower = expected["UnitAttackPower(player)"].v,
                    attributes = { [1] = expected["UnitStat(player)(1)"].v, [3] = expected["UnitStat(player)(3)"].v },
                },
            }
            if name == "era" then
                setup.skills = rows(15)
                setup.spellbook = { tabs = rows(4) }
                setup.reputation = { factions = rows(5) }
                setup.quests = { { header = true, title = "Area" }, { id = 1, title = "One" }, { id = 2, title = "Two" }, { id = 3, title = "Three" } }
            else
                setup.titles = { [111] = { name = "Title" } }
            end
            sample(st, "C5", function(profile)
                if setup.bindings or #profile.rows ~= first("GetNumBindings") then return end
                local list = {}
                for i, binding in ipairs(profile.rows) do list[i] = { command = binding[1] } end
                setup.bindings = { list = list }
            end)
            ctx.character(setup)
            local actual = readers()("M15")
            -- M15 redacts the instance kind but keeps its byte length.
            local instance = actual.IsInInstance.v
            T.eq(instance[2], "none")
            instance[2] = { redacted = true, len = #instance[2] }
            T.same(actual, expected, name .. " M15")
        end, toc)
    end)
end
W.finish()
