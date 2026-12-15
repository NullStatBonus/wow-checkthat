-- Vector graphics use ordinary region layout and the SVG asset state.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J, ok = W.J, W.ok

test("Forever creates a named SVG region with independent asset state", function()
    T.eq(ok(9, function()
        local parent = CreateFrame("Frame", "TestVectorParent")
        local svg = parent:CreateVectorGraphics("$parentArt", "OVERLAY", nil, 2)
        local other = parent:CreateVectorGraphics()
        local layer, sublevel = svg:GetDrawLayer()
        local region = J(svg == TestVectorParentArt, svg:GetObjectType(), svg:GetParent() == parent,
            svg:IsObjectType("Region"), layer, sublevel, parent:GetNumRegions())
        local asset = "Interface/Icons/Test.svg"
        local empty = J(svg:HasSVG(), svg:GetSVGFileID())
        local changed = svg:SetSVG(asset)
        local loaded = J(changed, svg:HasSVG(), svg:GetSVGFileID() == GetFileIDFromPath(asset), other:HasSVG())
        local invalid = J(svg:SetSVG("Interface/Icons/Test.blp"), svg:HasSVG())
        svg:ClearSVG()
        return J(region, empty, loaded, invalid, svg:HasSVG(), svg:GetSVGFileID())
    end, W.FOREVER), "returned [true|VectorGraphics|true|true|OVERLAY|2|2|false|0|true|true|true|false|false|true|false|0]")
end)

test("Era omits the vector graphics factory", function()
    T.eq(ok(9, function() return J(type(CreateFrame("Frame").CreateVectorGraphics)) end, W.ERA), "returned [nil]")
end)

W.finish()
