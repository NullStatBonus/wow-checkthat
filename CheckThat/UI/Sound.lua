-- Result sounds (#229): CheckThat's own short tones, so a tester who watches the game hears what a step got.
-- One sound per moment: cues asked for together collapse to the most important. Every sound played is logged.
local addonName, ns = ...
local A = ns.Adapter

local Sound = {}
ns.Sound = Sound

Sound.FILES = {
    tick = "tick.ogg",              -- the player recorded a result
    ["chime-up"] = "chime-up.ogg",  -- CheckThat recorded a pass
    ["chime-down"] = "chime-down.ogg", -- CheckThat recorded a fail
    attention = "attention.ogg",    -- unverified: the step needs the player
    finish = "finish.ogg",          -- the run's last result
}
Sound.NAMES = { "tick", "chime-up", "chime-down", "attention", "finish" }
Sound.CHANNEL = "SFX" -- the start value: the game's sound effects volume and mute apply
local CHANNELS = {
    { id = "Master", title = ns.L["Master"] }, { id = "SFX", title = ns.L["Sound effects"] },
    { id = "Music", title = ns.L["Music"] }, { id = "Ambience", title = ns.L["Ambience"] }, { id = "Dialog", title = ns.L["Dialog"] },
}

function Sound.Path(name)
    return ("Interface\\AddOns\\%s\\Media\\Sounds\\%s"):format(addonName or "CheckThat", Sound.FILES[name])
end

function Sound.Enabled()
    local p = ns.Settings and ns.Settings.profile and ns.Settings.profile()
    return not (p and p.card and p.card.sound == false)
end

-- The volume channel of the profile. An unknown saved value plays as sound effects.
function Sound.Channel()
    local p = ns.Settings and ns.Settings.profile and ns.Settings.profile()
    local saved = p and p.card and p.card.soundChannel
    for _, channel in ipairs(CHANNELS) do if channel.id == saved then return saved end end
    return Sound.CHANNEL
end

local function play(name, stepId)
    local ok = A.PlaySoundFile(Sound.Path(name), Sound.Channel())
    if ok and ns.App then ns.App.Log(("sound %s for %s"):format(name, tostring(stepId or "?"))) end
    return ok
end

-- Plays the sound of a result now. With the setting off nothing plays. Results arrive one at a time; the batch at run
-- start asks once, and the run's last result asks for finish in place of its own sound.
function Sound.Cue(name, stepId)
    if not Sound.FILES[name] or not Sound.Enabled() then return end
    play(name, stepId)
end

-- /ct sound <name>: plays one sound now, whatever the setting says.
function Sound.Preview(name)
    if not Sound.FILES[name] then return false end
    return play(name, "preview") and true or false
end

-- The selection belongs to the preview, not to the result-sound preference.
function Sound.NewPicker(parent, reflow)
    local lib = ns.LTTProvider and ns.LTTProvider(14, "NewSoundPicker")
    if not lib then return nil end
    local L = ns.L
    local selected = "tick"
    return lib.NewSoundPicker(parent, {
        channels = CHANNELS, reflow = reflow,
        sounds = {
            { id = "tick", title = L["Player result"] },
            { id = "chime-up", title = L["Automatic Pass"] },
            { id = "chime-down", title = L["Automatic Fail"] },
            { id = "attention", title = L["Needs review"] },
            { id = "finish", title = L["Run complete"] },
            { id = "silent", title = L["Silent"], silent = true },
        },
        strings = {
            sound = L["Sound cue"], channel = L["Volume channel"], play = L["Play"], silent = L["Silent"],
            missing = L["Sound unavailable"], failed = L["Playback failed"], empty = L["No sounds available"],
        },
        scope = ns.Settings.ProfileName,
        get = function(key) if key == "sound" then return selected end return Sound.Channel() end,
        set = function(key, value)
            if key == "sound" and (Sound.FILES[value] or value == "silent") then selected = value end
            if key == "channel" then ns.Settings.profile().card.soundChannel = value end
        end,
        play = function(name)
            if Sound.Preview(name) then return true end
            return false, L["Playback failed"]
        end,
    })
end

-- The sound for a recorded result: by is "player" or "auto"; complete is true when no open step remains.
function Sound.For(verdict, by, complete)
    if verdict == "unverified" then return "attention" end
    if complete then return "finish" end
    if by == "auto" then
        if verdict == "pass" then return "chime-up" end
        if verdict == "fail" then return "chime-down" end
        return nil
    end
    if verdict == "pass" or verdict == "partial" or verdict == "fail" or verdict == "skip" then return "tick" end
    return nil
end

-- Steps that passed when the run started play one chime for the batch.
if ns.App then
    ns.App.OnStartPasses = function(n, firstId, complete)
        if n > 0 then Sound.Cue(Sound.For("pass", "auto", complete), firstId) end
    end
end
