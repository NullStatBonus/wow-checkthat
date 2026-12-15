-- Fixture: a SharedXML file that is not a widget installs.
function ClampMod() return "fixture-sharedxml" end
GetGlobalEnvironment().CheckThatScopeExample = true
function CheckThatStockScope()
    return GetCurrentEnvironment(), GetGlobalEnvironment()
end
