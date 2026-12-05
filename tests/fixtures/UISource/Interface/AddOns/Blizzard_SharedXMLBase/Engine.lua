-- Fixture: what the engine gives a file as it loads: CreateSecureDelegate, an inert answer for a census stub, a number for a missing Enum member.
local wrapped = CreateSecureDelegate(function() return "wrapped" end)
local early = GetHaste()
local member = Enum.FixtureMissingEnum.Member
function CalculateAngleBetween() return wrapped(), type(early), type(member), GetHaste() end
