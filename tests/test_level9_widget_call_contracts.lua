local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- The widget census identifies the receivers. The generated APIs document
-- no arguments or results, but do not describe the native state changes.
local receivers = { "Frame", "EditBox", "Model", "PlayerModel", "DressUpModel", "ModelScene" }
local function checkMethod(method, supported)
    W.both("addons can call " .. method .. " on the documented widget types", function()
        forceinsecure()
        assert(not issecure())
        for _, kind in ipairs(receivers) do
            local widget = CreateFrame(kind, nil, UIParent)
            local call = widget[method]
            if supported[kind] then
                T.eq(type(call), "function", kind .. ":" .. method)
                T.eq(select("#", call(widget)), 0, kind .. ":" .. method .. " result count")
            else
                T.eq(call, nil, kind .. ":" .. method)
            end
        end
    end, "returned []")
end

checkMethod("AdvanceTime", { Model = true, PlayerModel = true, DressUpModel = true })
checkMethod("ZeroCachedCenterXY", { PlayerModel = true, DressUpModel = true })
checkMethod("ResetInputMode", { EditBox = true })
checkMethod("TakeActor", { ModelScene = true })

W.finish()
