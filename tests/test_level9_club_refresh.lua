local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("club roster refresh uses member ID within the same club", function(ctx)
    local club = { clubId = 8, members = { { memberId = 3, presence = 3 } } }
    local social = { clubsEnabled = true, clubs = { club, { clubId = 7, members = {
        { memberId = 4, presence = 1 },
    } } } }
    ctx.character({ social = social })
    local got = W.watch("CLUB_MEMBER_ADDED", "CLUB_MEMBER_PRESENCE_UPDATED")
    club.members = { { memberId = 4, presence = 1 }, { memberId = 3, presence = 1 } }
    ctx.character({ social = social })
    T.eq(C_Club.GetMemberInfo(8, 3).presence, 1)
    club.members[2].name = "Scout"
    ctx.character({ social = social })
    club.members[2].presence = nil
    ctx.character({ social = social })
    T.same(got, { "CLUB_MEMBER_ADDED|8|4", "CLUB_MEMBER_PRESENCE_UPDATED|8|3|1" })
end, "returned []")

W.both("an incoming club invite emits its own detached invitation once", function(ctx)
    local social = { clubsEnabled = true }
    local invitation = { invitationId = 71, club = { clubId = 8, name = "Survey", clubType = 1 },
        inviter = { memberId = 3, name = "Scout" }, leaders = {} }
    ctx.character({ social = social })
    local got = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CLUB_INVITATION_ADDED_FOR_SELF")
    frame:SetScript("OnEvent", function(_, _, ...)
        T.eq(select("#", ...), 1)
        local row = ...
        T.same(C_Club.GetInvitationsForSelf(), { invitation })
        got[#got + 1] = row
    end)
    social.clubInvites = { invitation }
    ctx.character({ social = social })
    T.same(got, { invitation })
    got[1].club.name = "Edited"
    T.eq(C_Club.GetInvitationsForSelf()[1].club.name, "Survey")
    ctx.character({ social = social })
    T.eq(#got, 1)
end, "returned []")

W.both("club removal notice needs a known removed club and explicit reason", function(ctx)
    local social = { clubsEnabled = true, clubs = { { clubId = 8, name = "Survey" }, { clubId = 9, name = "Visitors" } } }
    ctx.character({ social = social })
    local got = W.watch("CLUB_REMOVED_MESSAGE")
    social.clubRemovalReasons = { [8] = 1 }
    ctx.character({ social = social })
    social.clubs = {}
    ctx.character({ social = social })
    ctx.character({ social = social })
    T.same(got, { "CLUB_REMOVED_MESSAGE|Survey|1" })
    social.clubRemovalReasons[8] = 4
    T.raises(function() ctx.character({ social = social }) end, "clubRemovalReasons")
    T.same(ctx.character().social.clubRemovalReasons, { [8] = 1 })
end, "returned []")

W.both("club finder status refreshes only when the effective setting changes", function(ctx)
    local social = { clubsEnabled = true, finder = { enabled = true } }
    ctx.character({ social = social })
    local got = W.watch("CLUB_FINDER_ENABLED_OR_DISABLED")
    social.finder.enabled = nil
    ctx.character({ social = social })
    social.finder.enabled = false
    ctx.character({ social = social })
    T.eq(C_ClubFinder.IsEnabled(), false)
    ctx.character({ social = social })
    T.same(got, { "CLUB_FINDER_ENABLED_OR_DISABLED" })
end, "returned []")

W.finish()
