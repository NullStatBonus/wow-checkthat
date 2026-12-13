-- Only share a verified parent method with an untouched census stub.
-- A patch, a different provider, or another client build invalidates the match.
local st, installed, rows = ...
st.inheritedFrom = st.inheritedFrom or {}
if rows.build ~= st.surface.build or rows.client ~= st.surface.client then return end
local function apply(list,hook)
    for _,row in ipairs(list) do
        local base,source,keys,children = unpack(row)
        local parent = rawget(_G,base)
        if type(parent) == "table" then
            for key in keys:gmatch("%S+") do
                local origin,fn = base.."."..key,rawget(parent,key)
                local provider = st.installedFrom[origin]
                if type(fn) == "function" and st.generated[origin] ~= fn
                    and (provider == source or hook and provider == "blizzard-ui")
                    and (st.clientHooks and st.clientHooks[origin] or false) == hook then
                    for name in children:gmatch("%S+") do
                        local child,path = rawget(_G,name),name.."."..key
                        if hook and st.installedFrom[path] == "blizzard-ui" then
                            -- The coverage probe independently checks the loaded body for emptiness.
                            st.clientHooks[path] = true
                        elseif provider == source and st.generated[path] and not st.installedFrom[path]
                            and type(child) == "table" and rawget(child,key) == st.generated[path] then
                            rawset(child,key,fn)
                            st.generated[path],st.installedFrom[path] = nil,source
                            if hook then st.clientHooks[path] = true
                            else st.inheritedFrom[path] = origin end
                            installed[#installed+1] = path
                        end
                    end
                end
            end
        end
    end
end
apply(rows,false)
if rows.hooks then apply(rows.hooks,true) end
