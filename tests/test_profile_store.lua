local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.stubClient({ client = "era" })
H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
CheckThatDB = nil
ns.addon:OnInitialize()
local S, db = ns.Settings, ns.addon.db

test("profile snapshot is fresh and reading does not write", function()
    local saved = db.sv
    local original = saved.profiles
    saved.profiles = nil
    T.finally(function() saved.profiles = original end)
    local a = assert(S.ReadProfiles())
    T.eq(a.owner, db); T.eq(a.active, "Default")
    T.eq(a.character, db.keys.char); T.eq(a.default, "Default")
    T.eq(saved.profiles, nil)
    a.names[1] = "injected"; a.deletable.injected = true
    local b = S.ReadProfiles()
    T.eq(#b.names, 0); T.eq(b.deletable.injected, nil)
    T.eq(saved.profiles, nil)
end)

test("unavailable stores reject operations without writes", function()
    local saved = db.sv
    H.stub(saved, "profileKeys", false)
    local snapshot, why = S.ReadProfiles()
    T.eq(snapshot, nil); T.ok(type(why) == "string")
    T.eq(S.ApplyProfile("create", "New", db:GetCurrentProfile()), false)
    T.eq(saved.profileKeys, false)
    saved.profileKeys = nil
    T.eq(S.ReadProfiles(), nil, "without assignments, no named profile is known to be unused")
    H.stub(ns.addon, "db", nil)
    T.eq(S.ReadProfiles(), nil)
    T.eq(S.ApplyProfile("reset", "Default", "Default"), false)
end)

test("host validates all operations before dispatching", function()
    local saved = db.sv
    local profiles = saved.profiles
    local keys = saved.profileKeys
    local active = db:GetCurrentProfile()
    local calls = {}
    for _, method in ipairs({ "SetProfile", "ResetProfile", "CopyProfile", "DeleteProfile" }) do
        H.stub(db, method, function(_, key) calls[#calls + 1] = { method, key } end)
    end
    saved.profiles = { Default = {}, Raid = {}, Unused = {}, ["Other - Realm"] = {}, ["old|name"] = {}, Malformed = false }
    saved.profileKeys = { [db.keys.char] = active, ["Other - Realm"] = "Raid", ["Third - Realm"] = "Unsaved" }
    T.finally(function() saved.profiles, saved.profileKeys = profiles, keys end)
    local snapshot = assert(S.ReadProfiles())
    T.ok(snapshot.deletable.Unused and snapshot.deletable["old|name"])
    T.eq(snapshot.deletable.Default, nil)
    T.eq(snapshot.deletable.Raid, nil)
    T.eq(snapshot.deletable["Other - Realm"], nil)
    for _, bad in ipairs({
        {"switch", "Missing", active}, {"switch", active, active}, {"switch", "Raid", "stale"},
        {"create", "raid", active}, {"create", "unsaved", active}, {"create", "other - realm", active},
        {"create", "third - realm", active}, {"create", " default ", active},
        {"create", "malformed", active}, {"copy", "Malformed", active},
        {"create", "bad|name", active}, {"create", "bad\nname", active}, {"create", "  ", active},
        {"create", string.rep("x", 51), active}, {"create", 1, active},
        {"reset", "Raid", active}, {"copy", active, active}, {"copy", "Missing", active},
        {"delete", active, active}, {"delete", "Raid", active}, {"delete", "Other - Realm", active},
        {"delete", "Missing", active}, {"unknown", "Unused", active}, {"delete", "Unused", "stale"},
    }) do
        local ok, why = S.ApplyProfile(unpack(bad))
        T.eq(ok, false, tostring(bad[1]) .. " " .. tostring(bad[2]))
        T.ok(type(why) == "string")
    end
    T.eq(#calls, 0)
    saved.profiles[db.keys.char] = false
    T.eq(S.ApplyProfile("switch", db.keys.char, active), false, "do not overwrite malformed character data")
    saved.profiles[db.keys.char] = nil
    saved.profileKeys["Fourth - Realm"] = "Unused"
    T.eq(S.ApplyProfile("delete", "Unused", active), false, "recheck lost eligibility")
    T.ok(S.ApplyProfile("switch", "old|name", active))
    T.ok(S.ApplyProfile("switch", db.keys.char, active))
    T.ok(S.ApplyProfile("create", "New", active))
    T.ok(S.ApplyProfile("reset", active, active))
    T.ok(S.ApplyProfile("copy", "old|name", active))
    T.ok(S.ApplyProfile("delete", "old|name", active))
    T.same(calls, {
        {"SetProfile", "old|name"}, {"SetProfile", db.keys.char}, {"SetProfile", "New"},
        {"ResetProfile"}, {"CopyProfile", "old|name"}, {"DeleteProfile", "old|name"},
    })
end)

test("real AceDB preserves debug and globals and writes through existing callbacks", function()
    local old = db:GetCurrentProfile()
    T.finally(function()
        db:SetProfile(old)
        db:DeleteProfile("Profile Store Source", true)
        db:DeleteProfile("Profile Store Destination", true)
    end)
    local global = db.global
    db.profile.debug = true
    db.profile.card.scale = 125
    T.ok(S.ApplyProfile("create", "Profile Store Source", old))
    T.eq(db.profile.card.scale, 100); T.eq(db.profile.debug, true)
    db.profile.card.scale = 140
    db.profile.card.future = false
    T.ok(S.ApplyProfile("create", "Profile Store Destination", "Profile Store Source"))
    T.ok(S.ApplyProfile("copy", "Profile Store Source", "Profile Store Destination"))
    T.eq(db.profile.card.scale, 140); T.eq(db.profile.card.future, false); T.eq(db.profile.debug, true)
    T.ok(S.ApplyProfile("reset", "Profile Store Destination", "Profile Store Destination"))
    T.eq(db.profile.card.scale, 100); T.eq(db.profile.debug, true)
    T.ok(S.ApplyProfile("delete", "Profile Store Source", "Profile Store Destination"))
    T.eq(db.sv.profiles["Profile Store Source"], nil)
    T.ok(S.ApplyProfile("switch", old, "Profile Store Destination"))
    T.eq(db.profile.card.scale, 125); T.eq(db.global, global)
end)
finish()
