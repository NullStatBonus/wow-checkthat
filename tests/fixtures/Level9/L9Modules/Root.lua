local _, ns = ...
ns.nested = import(".Nested.Local")
ns.flag = import(".Nested.Consumer")
ns.bad = import(".Nested/Local") or import("..Nested.Local") or import(".Local")
