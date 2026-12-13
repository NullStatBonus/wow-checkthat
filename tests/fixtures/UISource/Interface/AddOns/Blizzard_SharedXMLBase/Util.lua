-- Fixture: a stub name, a hand-ported name, a table with a member the census has and one it lacks, and a name the census lacks.
function Square(x) return "fixture-square" end
function CopyValuesAsKeys() return "fixture-copy" end
AuraUtil = {}
AuraUtil.fixtureState = { count = 1 } -- state of an object Blizzard set up
function AuraUtil.ForEachAura() return "fixture-aura" end
AuraUtil.FindAura = GetHaste -- an alias of a stub
function AuraUtil.NotInTheCensus() return "fixture-extra" end
function FixtureOnlyName() return "fixture-only" end
function FixtureCallsGlobals() return GetBuildInfo() and "reads-the-fake-client", FixtureOnlyName() end
function AuraUtil.FixtureShared() return AuraUtil.FixtureFamily() end
