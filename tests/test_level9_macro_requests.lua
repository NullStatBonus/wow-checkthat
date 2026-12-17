local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("macro APIs record opaque requests on client " .. client, function()
        T.eq(W.withState(9, function(_, st)
            local function request() return st.character.state().macroRequest end
            local initiallyIdle = request() == nil
            RunMacro(17, "RightButton")
            local byID = request() or {}
            RunMacro("Demo", "LeftButton")
            local byName = request() or {}
            local text = "/run error('macro text must stay opaque')"
            C_Macro.RunMacroText(text, "MiddleButton")
            local byText = request() or {}
            StopMacro()
            local stopped = request() or {}
            return W.J(initiallyIdle, byID.kind, byID.macro, byID.button,
                byName.kind, byName.macro, byName.button, byText.kind, byText.text == text, byText.button,
                stopped.kind, stopped.text == nil)
        end, client), "returned [true|run|17|RightButton|run|Demo|LeftButton|text|true|MiddleButton|stop|true]")
    end)
end

finish()
