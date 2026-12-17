-- ct behavior --table-keys runs this file from the bundled CTProbe folder.
local ct = ...
local ns, emit = {}, print
assert(loadfile("../../../CheckThat/Model/Json.lua"))("CheckThat", ns)
-- Offline only. Native table marking triggered forbidden-action dialogs (#971).
local function simulate()
    local version, build, _, interface = GetBuildInfo()
    local api = type(settablesecurity) == "function" and "settablesecurity" or "SetTableSecurityOption"
    local mark = _G[api]
    local option = Enum and Enum.TableSecurityOption and Enum.TableSecurityOption.DisallowSecretKeys
    local out = {revision=1, build=version .. "." .. build, interface=interface, api=api}
    local function finish(status)
        out.status, out.complete = status, status == "complete"
        return out
    end
    if type(mark) ~= "function" or not option or type(secretwrap) ~= "function"
        or type(issecretvalue) ~= "function" then return finish("unavailable") end
    local ok, key = pcall(secretwrap, 17)
    if not ok then return finish("wrap-rejected") end
    local checked, wrapped = pcall(issecretvalue, key)
    if not checked or not wrapped then return finish("no-secret") end
    local function read(t, k) local value = t[k] end
    local function write(t, k) t[k] = true end
    local function rawWrite(t, k) rawset(t, k, true) end
    for _, mode in ipairs({"plain", "control", "marked"}) do
        local flags = {}
        for _, state in ipairs({"absent", "present"}) do
            local function measure(label, fn)
                local t = {}
                if state == "present" then t[17] = false end
                if mode ~= "control" and not pcall(mark, t, option) then return false end
                flags[state .. label] = pcall(fn, t, mode == "plain" and 17 or key)
                return true
            end
            if not (measure("Read", read) and measure("Write", write)
                    and measure("RawRead", rawget) and measure("RawWrite", rawWrite)) then
                return finish("option-rejected")
            end
        end
        out[mode] = flags
    end
    return finish("complete")
end
ct.test("table key access", function()
    emit(ns.Json.Encode(simulate()))
end)
