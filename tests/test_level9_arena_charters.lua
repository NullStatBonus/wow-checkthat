local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era arena charter requests distinguish button index from team size", function()
    T.eq(W.final(function(ctx, st)
        local registrar = {type=Enum.PlayerInteractionType.Registrar}
        local petition = {petitionType="arena",itemPrices={[2]=500},filled=false}
        ctx.state({petition=petition})
        ctx.character({interaction=registrar, money=800})
        local chosen, missed = {}, {}
        st.onChosen = function(name) chosen[#chosen+1] = name end
        st.onEmpty = function(name) missed[#missed+1] = name end
        BuyArenaCharter(2,"Team")
        ctx.character({pvp={arenaSeasonUsesTeams=true}})
        BuyArenaCharter(3,"Team")
        BuyArenaCharter(2,"  ")
        BuyArenaCharter(2,"Team",nil)
        T.eq(ctx.character().arenaCharterRequests,nil)
        local n = select("#",BuyArenaCharter(2,"Team"))
        local function submit(size, red, emblem, border)
            TurnInArenaPetition(size,red,.2,.3,emblem,.4,.5,.6,border,.7,.8,.9)
        end
        submit(3,0,102,6)
        petition.isOriginator, petition.filled, petition.teamSize = true,true,3
        ctx.state({petition=petition})
        submit(2,0,102,6)
        submit(3,0/0,102,6)
        submit(3,0,103,6)
        submit(3,0,102,7)
        TurnInArenaPetition(3)
        petition.petitionType = "guild"
        ctx.state({petition=petition})
        submit(3,0,102,6)
        BuyArenaCharter(2,"Team")
        petition.petitionType = "arena"
        ctx.state({petition=petition})
        ctx.character({interaction={type=Enum.PlayerInteractionType.Registrar,valid=false}})
        submit(3,0,102,6)
        ctx.character({interaction=registrar})
        submit(3,0,102,6)
        ClosePetitionRegistrar()
        submit(3,0,102,6)
        T.same(ctx.character().arenaCharterRequests,{
            {"BuyArenaCharter",2,"Team"},
            {"TurnInArenaPetition",3,0,.2,.3,102,.4,.5,.6,6,.7,.8,.9},
        })
        T.same(chosen,{"BuyArenaCharter","TurnInArenaPetition"})
        T.eq(st.character.forReload().arenaCharterRequests,nil)
        T.eq(ctx.state().petition.filled,true)
        T.eq(ctx.character().pvp.arenaTeams,nil)
        local money = GetMoney()
        ctx.character({reset=true})
        return W.J(n,#missed,money,ctx.character().arenaCharterRequests == nil)
    end,W.ERA),"returned [0|14|800|true]")
end)

test("Forever keeps arena charter calls absent",function()
    T.eq(W.ok(9,function() return W.J(BuyArenaCharter==nil,TurnInArenaPetition==nil) end,W.FOREVER),
        "returned [true|true]")
end)
W.finish()
