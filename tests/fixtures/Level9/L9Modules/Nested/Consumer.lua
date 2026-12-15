local _, ns = ...
ns.relative = import(".Local")
ns.early = import(".Later")
ns.loaded = C_AddOns.LoadAddOn("L9ModuleChild")
ns.restored = import(".Local")
return false
