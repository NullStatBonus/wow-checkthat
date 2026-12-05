-- Fixture (#374): a mixin the XML frame uses.
L8XmlMixin = {}
function L8XmlMixin:OnLoad() self.loadedBy = "mixin"; L8XmlLoads = (L8XmlLoads or 0) + 1 end
function L8XmlMixin:Hello() return "hello from " .. self:GetName() end
