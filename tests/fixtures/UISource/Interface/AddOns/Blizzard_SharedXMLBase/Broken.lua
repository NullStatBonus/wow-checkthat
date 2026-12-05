-- Fixture: defines a name, then fails: the definition is undone.
function CalculateDistance() return "fixture-broken" end
error("fixture failure")
