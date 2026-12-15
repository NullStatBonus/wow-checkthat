local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({W.ERA, W.FOREVER}) do
    test("macro edits update the selected fixture before notification on " .. toc, function()
        T.eq(W.final(function(ctx, st)
            local seed = {
                { name="Local", character=true, icon=42, body="/say old" },
                { name="Shared", icon=77, body="/say account" },
            }
            ctx.character({macros=seed})
            local observed, frame = {}, CreateFrame("Frame")
            frame:RegisterEvent("UPDATE_MACROS")
            frame:SetScript("OnEvent", function(_, _, ...)
                observed[#observed+1] = W.J(select("#",...), GetMacroBody(1), GetMacroInfo(121))
            end)
            local body = "/run error('must never execute')"
            T.eq(EditMacro(1,nil,nil,body),1)
            T.eq(GetMacroBody("Shared"),body)
            T.eq(EditMacro("Local","Renamed","Icon"),121)
            T.eq(GetMacroIndexByName("Local"),0)
            T.eq(GetMacroIndexByName("Renamed"),121)
            T.eq(EditMacro(121,nil,nil,""),121)
            T.eq(EditMacro(121,nil,nil,""),121)
            T.same(observed,{
                W.J(0,body,"Local",42,"/say old"),
                W.J(0,body,"Renamed","Icon","/say old"),
                W.J(0,body,"Renamed","Icon",""),
            })
            frame:UnregisterAllEvents()
            T.eq(st.character.forReload().macros[2].body,body)
            return W.J(seed[1].name,seed[2].body,GetMacroInfo(1))
        end,toc),"returned [Local|/say account|Shared|77|/run error('must never execute')]")
    end)

    test("named macro edits agree with index lookup and combat leaves both slots untouched on " .. toc, function()
        T.eq(W.final(function(ctx, st)
            ctx.character({macros={{name="Same",character=true,body="local"},{name="Same",body="account"}}})
            local events = W.watch("UPDATE_MACROS")
            ctx.combat(true)
            EditMacro(121,nil,nil,"blocked")
            ctx.combat(false)
            T.eq(st.blockedActions[1].action,"EditMacro")
            T.eq(EditMacro("Same",nil,nil,"changed"),GetMacroIndexByName("Same"))
            return W.J(#events,GetMacroBody("Same"),GetMacroBody(1),GetMacroBody(121))
        end,toc),"returned [1|changed|changed|local]")
    end)

    test("invalid macro edits are atomic and unconfigured runs keep the harness on " .. toc, function()
        T.eq(W.final(function(ctx)
            CreateMacro("Fallback",1,"old")
            EditMacro(1,nil,nil,"saved")
            local fallback = GetMacroBody(1)
            ctx.character({macros={{name="One",icon=6,body="original"}}})
            local events = W.watch("UPDATE_MACROS")
            for _, index in ipairs({0,2,121,1.5,"absent"}) do EditMacro(index,"Other",1,"bad") end
            EditMacro(1,"Other",{},"bad")
            EditMacro(1,"Other",1,false)
            EditMacro(1,{},1,"bad")
            return W.J(fallback,#events,GetMacroInfo(1))
        end,toc),"returned [saved|0|One|6|original]")
    end)
end
W.finish()
