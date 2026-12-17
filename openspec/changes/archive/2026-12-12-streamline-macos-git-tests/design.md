## Context
The two measured gate tests repeatedly initialize temporary indexes and run hooks. Each invocation through the Apple launcher incurs tool lookup.

## Goals / Non-Goals
Keep every invocation and use real Git. Leave custom Git installations and other platforms alone. Keep production gates unchanged.

## Decisions
Resolve the default launcher with xcrun during gate module setup and substitute the absolute executable for direct Git calls. A temporary symlink changed Git's template lookup and broke the plugin race test. Invoking the real executable preserves helper and template discovery. Restore subprocess.run explicitly at module teardown because Python 3.9 can skip module cleanups without a teardown function.

## Risks / Trade-offs
Tests run sequentially inside a worker. The module temporarily redirects direct Git calls in that worker. Other modules and subprocess environments keep their original lookup. Resolution failure falls back to normal command discovery. The speedup depends on the developer tools installed.
