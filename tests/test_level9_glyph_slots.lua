local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era compares explicit glyph slots in order, independently of glyph use", function()
    W.ok(9, function(ctx)
        local events = W.watch("GLYPH_ADDED", "GLYPH_UPDATED", "GLYPH_REMOVED", "USE_GLYPH")
        local traits = { glyphSlots = { [2] = 100, [6] = 200 } }
        ctx.character({ traits = traits })
        traits.glyphSlots[2], traits.glyphSlots[4], traits.glyphSlots[6] = 101, 102, nil
        ctx.character({ traits = traits })
        ctx.character({ traits = traits })
        traits.glyphUseSpellID = 123
        ctx.character({ traits = traits })
        ctx.character({ traits = traits })
        for _, bad in ipairs({ { glyphSlots = true }, { glyphSlots = { [0] = 101 } },
            { glyphSlots = { [2] = "102" } }, { glyphUseSpellID = -1 } }) do
            T.raises(function() ctx.character({ traits = bad }) end, "traits.glyph")
        end
        ctx.character({ traits = { glyphSlots = {} } })
        ctx.character({ traits = false })
        ctx.character({ traits = { glyphSlots = { [1] = 103 } } })
        ctx.character({ traits = {} })
        T.same(events, { "GLYPH_UPDATED|2", "GLYPH_ADDED|4", "GLYPH_REMOVED|6", "USE_GLYPH|123",
            "GLYPH_REMOVED|2", "GLYPH_REMOVED|4" })
        T.eq(GetGlyphSocketInfo, nil)
    end, W.ERA)
end)

W.finish()
