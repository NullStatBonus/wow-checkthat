-- Fixture: the mixin of the intrinsic EventFrame type (written for the tests).
EventFrameMixin = {}
function EventFrameMixin:OnLoad_Intrinsic() self.fixtureReady = true end
-- Fixture: a callback registry whose methods need OnLoad first.
CallbackRegistryMixin = {}
function CallbackRegistryMixin:OnLoad() self.callbackTables = {} end
function CallbackRegistryMixin:RegisterCallback() return self.callbackTables ~= nil end
