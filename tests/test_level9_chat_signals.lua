local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("language menus distinguish a reorder from new speaker permissions", function(ctx)
    local a, b = { name = "Orcish", id = 1 }, { name = "Taur-ahe", id = 3 }
    local function set(rows) ctx.character({ player = { languages = rows } }) end
    local forever = select(4, GetBuildInfo()) == 16001
    set({ a })
    local lists = W.watch("LANGUAGE_LIST_CHANGED")
    local permissions = forever and W.watch("CAN_PLAYER_SPEAK_LANGUAGE_CHANGED")
    set({ a, b })
    set({ a, b })
    set({ b, a })
    set({ b })
    T.eq(#lists, 3)
    if forever then
        T.same(permissions, { "CAN_PLAYER_SPEAK_LANGUAGE_CHANGED|3|true", "CAN_PLAYER_SPEAK_LANGUAGE_CHANGED|1|false" })
        T.eq(C_ChatInfo.CanPlayerSpeakLanguage(1), false)
    end
end, "returned []", nil, true)

W.both("class colors and initial clubs signal actual state changes", function(ctx)
    local events = W.watch("UPDATE_CHAT_COLOR_NAME_BY_CLASS", "INITIAL_CLUBS_LOADED")
    SetChatColorNameByClass("PARTY", true)
    SetChatColorNameByClass("PARTY", true)
    SetChatColorNameByClass("PARTY", false)
    ctx.character({ social = { clubsEnabled = true, clubsPending = true } })
    ctx.character({ social = { clubsEnabled = true, clubs = {} } })
    ctx.character({ social = { clubsEnabled = true, clubs = {} } })
    T.same(events, { "UPDATE_CHAT_COLOR_NAME_BY_CLASS|PARTY|true", "UPDATE_CHAT_COLOR_NAME_BY_CLASS|PARTY|false",
        "INITIAL_CLUBS_LOADED" })
end, "returned []", nil, true)

W.both("camera updates require a retained visible nameplate identity", function(ctx)
    local function show(id, behind, restricted)
        ctx.character({ nameplates = { { name = "Scout", guid = id, behindCamera = behind, forbidden = restricted } } })
    end
    local events = W.watch("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED")
    show("Creature-1", false)
    show("Creature-1", true)
    T.eq(C_NamePlateManager.IsNamePlateUnitBehindCamera("nameplate1"), true)
    show("Creature-1", true)
    show("Creature-1", false)
    show("Creature-2", true)
    show("Creature-2", false, true)
    show("Creature-2", true, true)
    T.same(events, { "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED|nameplate1|true",
        "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED|nameplate1|false" })
end, "returned []", nil, true)

W.both("voice controls publish effective changes once and include release", function(ctx)
    local v = { enabled = true, silenced = false, pttPressed = false, speakForMe = false, speakForMeAllowed = false,
        channels = { { channelID = 4, pushToTalkSetting = "A" } } }
    local function change() ctx.state({ voice = v }) end
    change()
    local flags = W.watch("VOICE_CHAT_SILENCED_CHANGED", "VOICE_CHAT_PTT_BUTTON_PRESSED_STATE_CHANGED")
    local status = W.watch("VOICE_CHAT_SPEAK_FOR_ME_ACTIVE_STATUS_UPDATED", "VOICE_CHAT_SPEAK_FOR_ME_FEATURE_STATUS_UPDATED")
    local channel = W.watch("VOICE_CHAT_CHANNEL_PTT_CHANGED")
    v.silenced, v.pttPressed, v.speakForMe, v.speakForMeAllowed = true, true, true, true
    v.channels[1].pushToTalkSetting = "B"
    change()
    change()
    T.eq(C_VoiceChat.IsSpeakForMeActive(), true)
    v.pttPressed = false
    change()
    T.same(flags, { "VOICE_CHAT_SILENCED_CHANGED|true", "VOICE_CHAT_PTT_BUTTON_PRESSED_STATE_CHANGED|true",
        "VOICE_CHAT_PTT_BUTTON_PRESSED_STATE_CHANGED|false" })
    T.same(status, { "VOICE_CHAT_SPEAK_FOR_ME_FEATURE_STATUS_UPDATED", "VOICE_CHAT_SPEAK_FOR_ME_ACTIVE_STATUS_UPDATED" })
    T.same(channel, { "VOICE_CHAT_CHANNEL_PTT_CHANGED|4|B" })
end, "returned []", nil, true)

W.both("speech playback changes require an outstanding queued utterance", function(ctx)
    local events = W.watch("VOICE_CHAT_TTS_PLAYBACK_STARTED", "VOICE_CHAT_TTS_PLAYBACK_FAILED",
        "VOICE_CHAT_TTS_PLAYBACK_FINISHED")
    ctx.state({ voice = { voices = { { voiceID = 5 } } } })
    local function playback(id, playing, failure)
        ctx.state({ voicePlayback = { utteranceID = id, playing = playing, failure = failure } })
    end
    C_VoiceChat.SpeakText(5, "Ready", 0, 80)
    C_VoiceChat.SpeakText(5, "Waiting", 0, 80)
    ctx.advance(0)
    playback(7, true)
    T.raises(function() playback(1, true, 13) end, "voicePlayback")
    T.raises(function() playback(1, nil, 6) end, "voicePlayback")
    playback(1, true)
    playback(1, true)
    playback(1, nil, 13)
    playback(1, true)
    C_VoiceChat.SpeakText(5, "Complete", 0, 80)
    ctx.advance(0)
    playback(3, true)
    playback(3, false)
    C_VoiceChat.StopSpeakingText()
    ctx.advance(0)
    playback(2, true)
    T.same(events, { "VOICE_CHAT_TTS_PLAYBACK_STARTED|1", "VOICE_CHAT_TTS_PLAYBACK_FAILED|1|13",
        "VOICE_CHAT_TTS_PLAYBACK_STARTED|3", "VOICE_CHAT_TTS_PLAYBACK_FINISHED|3",
        "VOICE_CHAT_TTS_PLAYBACK_FINISHED|2" })
end, "returned []", nil, true)

W.finish()
