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
            local expected, _, profile = sample(st, "M15")
            local function first(key) return expected[key].v[1] end
            local level = assert(tonumber(profile:match("%-(%d+)$")), "M15 profile needs a level")
            local function count(n)
                assert(type(n) == "number" and n >= 0 and n <= 10000 and n % 1 == 0, "invalid M15 count")
                return n
            end
            local social, friends = expected.BNGetNumFriends.v, {}
            local total, online = count(social[1]), count(social[2])
            local favorite, onlineFavorite = count(social[3]), count(social[4])
            for i = 1, total do
                local starred = i <= onlineFavorite or (i > online and i - online <= favorite - onlineFavorite)
                friends[i] = { bnetAccountID = i, online = i <= online, isFavorite = starred }
            end
            local account, character = unpack(expected.GetNumMacros.v)
            local macros = rows(count(account) + count(character))
            for i = account + 1, #macros do macros[i].character = true end
            -- Only the count is observed here. C5 independently checks actual binding commands and keys.
            local bindings = {}
            for i = 1, count(first("GetNumBindings")) do bindings[i] = { command = "FIXTURE" .. i } end
            local setup = {
                player = { level = level },
                rest = { resting = first("IsResting"), exhaustion = first("GetXPExhaustion") },
                location = { indoors = first("IsIndoors"), facing = first("GetPlayerFacing") },
                social = { bnet = friends }, macros = macros, bindings = { list = bindings },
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
