-- Fixture: needs a helper a later file defines, so it runs again after the others.
FixtureHelperResult = FixtureLaterHelper()
function CalculateDistanceSq() return "fixture-retry" end
