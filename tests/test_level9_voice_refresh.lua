local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local both, watch = W.both, W.watch

both("voice device catalogs refresh independently on connection and removal", function(ctx)
    local events = watch("VOICE_CHAT_INPUT_DEVICES_UPDATED", "VOICE_CHAT_OUTPUT_DEVICES_UPDATED")
    local voice = { inputDevices = { { deviceID = "mic", displayName = "Mic", isActive = true } }, outputDevices = {} }
    ctx.state({ voice = voice })
    ctx.state({ voice = voice })
    voice.outputDevices[1] = { deviceID = "speaker", displayName = "Speaker", isActive = true }
    ctx.state({ voice = voice })
    voice.inputDevices = {}
    ctx.state({ voice = voice })
    T.eq(#C_VoiceChat.GetAvailableInputDevices(), 0)
    T.eq(C_VoiceChat.GetAvailableOutputDevices()[1].deviceID, "speaker")
    return table.concat(events, ",")
end, "returned [VOICE_CHAT_INPUT_DEVICES_UPDATED,VOICE_CHAT_OUTPUT_DEVICES_UPDATED,VOICE_CHAT_INPUT_DEVICES_UPDATED]")

both("voice channel rename and member activation report same-identity changes", function(ctx)
    local events = watch("VOICE_CHAT_CHANNEL_DISPLAY_NAME_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED")
    local member = { memberID = 7, isActive = false }
    local channel = { channelID = 71, name = "Party", members = { member } }
    local voice = { channels = { channel } }
    ctx.state({ voice = voice })
    channel.name, member.isActive = "Group", true
    ctx.state({ voice = voice })
    ctx.state({ voice = voice })
    T.eq(C_VoiceChat.GetChannel(71).name, "Group")
    T.eq(C_VoiceChat.GetMemberInfo(7, 71).isActive, true)
    member.isActive = false
    ctx.state({ voice = voice })
    return table.concat(events, ",")
end, "returned [VOICE_CHAT_CHANNEL_DISPLAY_NAME_CHANGED|71|Group,VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED|7|71|true,VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED|7|71|false]")

both("local text to speech catalog refreshes as voices appear", function(ctx)
    local events = watch("VOICE_CHAT_TTS_VOICES_UPDATE")
    local voice = { voices = {}, remoteVoices = {} }
    ctx.state({ voice = voice })
    voice.remoteVoices[1] = { voiceID = 4, name = "Remote" }
    ctx.state({ voice = voice })
    voice.voices[1] = { voiceID = 5, name = "Local" }
    ctx.state({ voice = voice })
    ctx.state({ voice = voice })
    T.eq(C_VoiceChat.GetTtsVoices()[1].name, "Local")
    return table.concat(events, ",")
end, "returned [VOICE_CHAT_TTS_VOICES_UPDATE]")

W.finish()
