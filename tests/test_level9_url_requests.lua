local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("URL requests keep literal and indexed destinations separate", function(ctx)
    local url = "https://example.invalid/path"
    local noResult = select("#", LaunchURL(url)) == 0
    local direct = ctx.character().urlRequest or {}
    LoadURLIndex(22, 123)
    local indexed = ctx.character().urlRequest or {}
    LoadURLIndex("22")
    LaunchURL(false)
    local preserved = ctx.character().urlRequest or {}
    LoadURLIndex(41)
    local single = ctx.character().urlRequest or {}
    ctx.character({ reset = true })
    return W.J(noResult, direct.url == url, indexed.index, indexed.param, indexed.url == nil,
        preserved.param, single.index, single.param == nil, ctx.character().urlRequest == nil)
end, "returned [true|true|22|123|true|123|41|true|true]")

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("URL and macro requests expire on reset and reload " .. client, function()
        T.eq(W.withState(9, function(ctx)
            local function request()
                RunMacro("Example", "LeftButton")
                LoadURLIndex(22)
                local s = ctx.character()
                return s.urlRequest ~= nil and s.macroRequest ~= nil
            end
            local function cleared()
                local s = ctx.character()
                return s.urlRequest == nil and s.macroRequest == nil
            end
            local first = request()
            ctx.character({ reset = true })
            local reset = cleared()
            local second = request()
            ctx.reload()
            return W.J(first, reset, second, cleared())
        end, client), "returned [true|true|true|true]")
    end)
end

W.finish()
