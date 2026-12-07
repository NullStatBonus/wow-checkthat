-- Fixture: what the engine gives a file as it loads: CreateSecureDelegate, an inert answer for a census stub, a number for a missing Enum member,
-- issecretvalue false, a Meta enum that counts the members read, and no gamepad state.
local wrapped = CreateSecureDelegate(function() return "wrapped" end)
local early = GetHaste()
local member = Enum.FixtureMissingEnum.Member
local _ = Enum.FixtureMissingEnum.Second
local secret = issecretvalue(1)
local count = Enum.FixtureMissingEnumMeta.NumValues
local pad = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
local gameRule = Enum.GameRuleMeta
local damage = Enum.DamageclassMeta
local range = { gameRule.MinValue, gameRule.MaxValue, gameRule.NumValues, damage.MinValue, damage.MaxValue, damage.NumValues }
function CalculateAngleBetween() return wrapped(), type(early), type(member), GetHaste(), secret, count, pad, range end
