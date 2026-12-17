local _, test, T, finish, H = dofile("tests/harness.lua")()

local function start(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

for _, client in ipairs({ "era", "forever" }) do
    test(client.." model icon requests follow the selected model and stay local", function()
        local st = start(client)
        local icon = H.state9.modelIconTexture
        for _, kind in ipairs({ "Model", "PlayerModel", "DressUpModel" }) do
            local a, b = CreateFrame(kind), CreateFrame(kind)
            a:SetModel(77)
            b:SetModel(77)
            T.eq(select("#", a:ReplaceIconTexture(123)), 0)
            T.eq(icon(a), 123)
            T.eq(icon(b), nil)
            local path = "Interface\\Icons\\INV_Misc_QuestionMark"
            a:ReplaceIconTexture(path)
            T.raises(function() a:ReplaceIconTexture(nil) end, "FileAsset")
            T.raises(function() a:ReplaceIconTexture({}) end, "FileAsset")
            T.eq(icon(a), path)
            T.eq(a:GetModelFileID(), 77)
            a:SetModel(88)
            T.eq(icon(a), nil)
            a:ReplaceIconTexture(456)
            a:ClearModel()
            T.eq(icon(a), nil)
        end
        T.eq(H.memberClass(st.frames, "ReplaceIconTexture"), "modeled")
    end)
end

finish()
