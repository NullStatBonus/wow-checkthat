-- Universal post-stubClient() fork zygote for ct test (POSIX + LuaJIT ffi).
-- Boots one clean level-9+ client once per client (era/forever), precompiles the addon TOC, stops GC for clean CoW memory sharing,
-- discovers tests per file in isolated forks, and runs tests across all files in parallel with strict ordered commit and automatic
-- sequential fallback whenever a test mutates shared file-scope state.
--
--   luajit tools/ct_zygote.lua MANIFEST.json
--   MANIFEST: { "client": "era"|"forever", "init": {...}, "jobs": [ { ..., "printOut": path, "timingOut": path } ],
--               "maxWorkers": n, "timeout": seconds, "workDir": path }
local here = arg[0]:match("^(.*)[/\\]tools[/\\][^/\\]*$") or "."
local ffi = require("ffi")
local C = ffi.C
ffi.cdef[[
typedef int pid_t;
pid_t fork(void);
pid_t waitpid(pid_t pid, int *status, int options);
int setpgid(pid_t pid, pid_t pgid);
int kill(pid_t pid, int sig);
void _exit(int code);
unsigned alarm(unsigned seconds);
int dup(int fd);
int dup2(int from, int to);
int close(int fd);
int fileno(void *file);
void *fopen(const char *path, const char *mode);
int fclose(void *file);
int fflush(void *file);
int usleep(unsigned usec);
struct timeval { long tv_sec; int tv_usec; };
int gettimeofday(struct timeval *tv, void *tz);
]]
local WNOHANG = 1
local SIGKILL = 9
local SIGALRM = 14
local tv = ffi.new("struct timeval")
local function now()
    C.gettimeofday(tv, nil)
    return tonumber(tv.tv_sec) + tonumber(tv.tv_usec) * 1e-6
end

local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
local Json = jns.Json
local okBuf, buffer = pcall(require, "string.buffer")
if not okBuf then buffer = nil end

local mf = assert(io.open(arg[1], "rb"))
local manifest = assert(Json.Decode(mf:read("*a")))
mf:close()

-- Preload modules before booting or forking so workers never add them to package.loaded mid-test.
for _, mod in ipairs({ "jit.util", "string.buffer" }) do pcall(require, mod) end
local binCache = package.loaded["checkthat.binCache"] or dofile(here .. "/tools/bin_cache.lua")
package.loaded["checkthat.binCache"] = binCache
if manifest.init and manifest.init.cacheStamps then
    binCache.setStamps(manifest.init.cacheStamps)
end
if manifest.init and manifest.init.surfaces then
    dofile(here .. "/tests/surface_data.lua").install(manifest.init.surfaces, here, { manifest.client })
    package.loaded["checkthat.surfacesInstalled:" .. tostring(manifest.client)] = true
end
if manifest.init then
    package.loaded["checkthat.staticSnapshot"] = manifest.init.staticSnapshot
    package.loaded["checkthat.bundledSnapshot"] = manifest.init.bundledSnapshot
end

local Runner = dofile(here .. "/tools/entry_runner.lua")
local AddonTest = assert(loadfile(here .. "/tools/addon_test.lua"))("lib", here, Runner)

-- Framed serialization with positive completion sentinel (#1270).
local SENTINEL_PREFIX = "\n--CT_DONE:"
local function encodeFramed(tbl)
    local body = buffer and buffer.encode(tbl) or Json.Encode(tbl)
    return body .. SENTINEL_PREFIX .. tostring(#body) .. "\n"
end
local function decodeFramed(path)
    local f = io.open(path, "rb")
    if not f then return nil, "it gave no result" end
    local raw = f:read("*a")
    f:close()
    os.remove(path)
    if not raw or raw == "" then return nil, "it gave no result" end
    local body, lenStr = raw:match("^(.*)\n%-%-CT_DONE:(%d+)\n$")
    if not body or tonumber(lenStr) ~= #body then return nil, "it wrote an incomplete result" end
    local ok, val = pcall(buffer and buffer.decode or Json.Decode, body)
    if not ok or type(val) ~= "table" then return nil, "it wrote an incomplete result" end
    return val, nil
end
local function writeFramed(path, tbl)
    local data = encodeFramed(tbl)
    local f = io.open(path, "wb")
    local ok = f and f:write(data)
    if not (f and f:close() and ok) then C._exit(1) end
end
local function readAndRemove(path)
    local f = io.open(path, "rb")
    if not f then return "" end
    local text = f:read("*a") or ""
    f:close()
    os.remove(path)
    return text
end
local function writeText(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end
local function redirectStd(path)
    C.fflush(nil)
    local f = C.fopen(path, "wb")
    if f ~= nil then
        C.dup2(C.fileno(f), 1)
        C.fclose(f)
    end
    f = C.fopen(path .. ".err", "wb")
    if f ~= nil then
        C.dup2(C.fileno(f), 2)
        C.fclose(f)
    end
end
local function takePrinted(path) return { readAndRemove(path), readAndRemove(path .. ".err") } end
-- As the report of one process: what the tests of the file wrote to stdout, then what they wrote to stderr.
local function writePrinted(path, prints, count)
    local parts = {}
    for kind = 1, 2 do
        for pos = 1, count do if prints[pos] then parts[#parts + 1] = prints[pos][kind] end end
    end
    writeText(path, table.concat(parts))
end
local function decodeWaitStatus(st, timedOut)
    if timedOut then return "timeout" end
    local signal = st % 128
    local code = math.floor(st / 256) % 256
    if signal == SIGALRM then return "timeout" end
    if signal ~= 0 then return "it ended with signal " .. signal end
    if code ~= 0 then return "it ended with exit code " .. code end
    return nil
end

-- Check or decode the lazy 5MB harvested item table once in the zygote so all subsequent forked workers share it via CoW.
local function itemData(build)
    for _, data in pairs(package.loaded["checkthat.harvestCache"] or {}) do
        if type(data) == "table" and rawget(data, "maps") and rawget(data, "spells") and rawget(data, "items") == nil then
            if not build then return false end
            local _ = data.items
        end
    end
    return true
end

-- Count reload/quit/crash calls per file and across the suite so we pre-warm a 2nd clean client slot only on reload-heavy suites (>8 reloads)
-- and schedule reload-heavy files first to prevent tail stragglers.
local fileReloads = {}
local function countReloads(jobList)
    local total = 0
    for idx, job in ipairs(jobList or {}) do
        local n = 0
        local f = job.file and io.open(job.file, "rb")
        if f then
            local txt = f:read("*a")
            f:close()
            if txt then
                for _ in txt:gmatch("%.reload%s*%(") do n = n + 1 end
                for _ in txt:gmatch("%.quit%s*%(") do n = n + 1 end
                for _ in txt:gmatch("%.crash%s*%(") do n = n + 1 end
            end
        end
        fileReloads[idx] = n
        total = total + n
    end
    return total
end

local workDir = manifest.workDir
local timeout = tonumber(manifest.timeout) or 300
local maxWorkers = math.max(1, tonumber(manifest.maxWorkers) or 1)
local jobs = manifest.jobs or {}
local totalReloads = countReloads(jobs)
-- Boot the clean client slot(s) for this client track (era or forever), precompile TOC, and freeze CoW pages.
local tBoot0 = now()
local slotCount = 1
if manifest.init then
    if not manifest.init.slots then
        local envSlots = tonumber(os.getenv("CT_ZYGOTE_SLOTS"))
        manifest.init.slots = envSlots or (totalReloads > math.max(maxWorkers, 8) and 2 or 1)
    end
    slotCount = manifest.init.slots
    Runner.warmClient(manifest.init)
end
local bootSeconds = now() - tBoot0
-- On large or multi-slot suites, compact heap before forking many workers; on small single-slot suites, skip the ~200ms pre-fork GC.
if slotCount > 1 or #jobs > 4 then
    collectgarbage("collect")
end
collectgarbage("stop")
local hadItems = itemData(false)
local seqId = 0
local function nextTag()
    seqId = seqId + 1
    return workDir .. "/w_" .. manifest.client .. "_" .. seqId
end

-- Active child pool: pid -> record
local active = {}
local activeCount = 0
local statusBuf = ffi.new("int[1]")

local function killAllActive()
    for pid in pairs(active) do
        C.kill(pid, SIGKILL)
    end
    for pid in pairs(active) do
        C.waitpid(pid, statusBuf, 0)
        active[pid] = nil
    end
    activeCount = 0
end

local function spawnChild(rec, fn)
    C.fflush(nil)
    local pid = C.fork()
    if pid < 0 then
        return false
    end
    if pid == 0 then
        C.alarm(rec.limit or timeout)
        if rec.restartGC then
            collectgarbage("restart")
            collectgarbage("setpause", 300)
        end
        if rec.printPath then redirectStd(rec.printPath) end
        local ok, res = pcall(fn)
        C.fflush(nil)
        if ok and type(res) == "table" then
            writeFramed(rec.resPath, res)
            C._exit(0)
        else
            writeFramed(rec.resPath, { workerError = tostring(res) })
            C._exit(0)
        end
    end
    rec.pid = pid
    rec.started = now()
    active[pid] = rec
    activeCount = activeCount + 1
    return true
end

local function pollFinished(onDone)
    local reaped = 0
    while activeCount > 0 do
        local pid = C.waitpid(-1, statusBuf, WNOHANG)
        if pid > 0 then
            local rec = active[pid]
            if rec then
                active[pid] = nil
                activeCount = activeCount - 1
                reaped = reaped + 1
                local why = decodeWaitStatus(statusBuf[0], rec.killedForTimeout)
                rec.elapsed = now() - rec.started
                onDone(rec, why)
            end
        else
            break
        end
    end
    -- Enforce parent watchdog so a hung child (e.g. blocked ignoring SIGALRM) cannot hang the zygote.
    local tNow = now()
    for pid, rec in pairs(active) do
        local lim = rec.limit or timeout
        if not rec.killedForTimeout and (tNow - rec.started) > (lim + 1) then
            rec.killedForTimeout = true
            C.kill(pid, SIGKILL)
        end
    end
    return reaped
end

-- Phase 1: Inspect each test file in a short-lived isolated fork (~1ms each) so zygote globals stay spotless.
local files = {}
local inspectQueue = {}
for fIdx, job in ipairs(jobs) do
    files[fIdx] = {
        idx = fIdx,
        job = job,
        done = false,
        meta = nil,
        specResults = {}, -- pos -> { res, printText, why, elapsed }
        committed = {},   -- pos -> payload or { broken = true, detail = ... }
        prints = {},      -- pos -> { stdout, stderr }
        nextCommit = 1,
        fallbackStarted = false,
        crashed = {},     -- pos -> its failure: a test that took its process with it never runs again, also when the file starts over (#1264)
        elapsed = 0,
    }
    inspectQueue[#inspectQueue + 1] = fIdx
end

local inspectNext = 1
while inspectNext <= #inspectQueue or activeCount > 0 do
    while activeCount < maxWorkers and inspectNext <= #inspectQueue do
        local fIdx = inspectQueue[inspectNext]
        inspectNext = inspectNext + 1
        local tag = nextTag()
        local fState = files[fIdx]
        local rec = { kind = "inspect", fIdx = fIdx, resPath = tag .. ".res", printPath = tag .. ".out" }
        assert(spawnChild(rec, function()
            return AddonTest.inspect(fState.job)
        end), "fork failed during file inspect")
    end
    local got = pollFinished(function(rec, why)
        local fState = files[rec.fIdx]
        local printed = takePrinted(rec.printPath)
        fState.elapsed = fState.elapsed + (rec.elapsed or 0)
        if why then
            local msg = why == "timeout" and ("ran longer than %d seconds, so it was stopped"):format(timeout) or ("the runner failed: " .. why)
            AddonTest.mergeAndWrite(fState.job, {}, {}, msg)
            if fState.job.printOut then writePrinted(fState.job.printOut, { printed }, 1) end
            fState.done = true
            return
        end
        local data, err = decodeFramed(rec.resPath)
        if not data or data.workerError then
            AddonTest.mergeAndWrite(fState.job, {}, {}, "the runner failed: " .. tostring(data and data.workerError or err))
            if fState.job.printOut then writePrinted(fState.job.printOut, { printed }, 1) end
            fState.done = true
            return
        end
        if data.done then
            -- Already wrote job.out (syntax/load error, needsUiSource, or 0 selected tests).
            if fState.job.printOut then writePrinted(fState.job.printOut, { printed }, 1) end
            fState.done = true
        else
            fState.meta = data
        end
    end)
    if got == 0 and activeCount > 0 then C.usleep(2000) end
end

-- Phase 2: Build global test work queue (heaviest reload/test files first, #1265) and run all tests across all files in parallel.
local fileOrder = {}
for fIdx, fState in ipairs(files) do
    if not fState.done and fState.meta then fileOrder[#fileOrder + 1] = fIdx end
end
table.sort(fileOrder, function(a, b)
    local wa = #files[a].meta.selectedList + (fileReloads[a] or 0) * 4
    local wb = #files[b].meta.selectedList + (fileReloads[b] or 0) * 4
    if wa ~= wb then return wa > wb end
    return a < b
end)

local queue = {}
for _, fIdx in ipairs(fileOrder) do
    local fState = files[fIdx]
    local rels = fState.meta.reloads or {}
    if fState.meta.fresh then -- something the state check cannot see: the tests run in order, and start first
        fState.fallbackStarted = true
        queue[#queue + 1] = { kind = "sequential", fIdx = fIdx, startPos = 1, reloads = math.huge, order = #queue + 1 }
    end
    for pos, testIdx in ipairs(fState.meta.fresh and {} or fState.meta.selectedList) do
        queue[#queue + 1] = { kind = "single", fIdx = fIdx, pos = pos, testIdx = testIdx, reloads = rels[pos] or 0, order = #queue + 1 }
    end
end
-- Launch reload-heavy tests first across all files so multi-reload tests never become tail stragglers.
table.sort(queue, function(a, b)
    if a.reloads ~= b.reloads then return a.reloads > b.reloads end
    return a.order < b.order
end)

local function tooLong(name)
    return ("ran longer than %d seconds, so it was stopped"):format(timeout) .. (name and (" in the test \"%s\""):format(name) or "")
end
local function brokenEntry(why)
    return { broken = true, detail = why == "timeout" and tooLong() or "the copy of the process that ran this test did not finish: " .. tostring(why) }
end
local function finishFile(fState, fileError)
    if fState.done then return end
    fState.done = true
    AddonTest.mergeAndWrite(fState.job, fState.meta, fState.committed, fileError)
    if fState.job.printOut then
        writePrinted(fState.job.printOut, fState.prints, #fState.meta.selectedList)
    end
    if fState.job.elapsedOut then
        writeText(fState.job.elapsedOut, string.format("%.6f", fState.elapsed))
    end
end

local function tryCommit(fState)
    if fState.done or fState.fallbackStarted then return end
    local total = #fState.meta.selectedList
    while fState.nextCommit <= total do
        local pos = fState.nextCommit
        local sr = fState.specResults[pos]
        if not sr then return end -- wait for this position to finish
        if sr.why == "timeout" then
            if total == 1 then
                fState.prints[pos] = sr.printText
                finishFile(fState, tooLong(fState.meta.names[pos]))
                return
            end
            fState.committed[pos] = brokenEntry(sr.why)
            fState.prints[pos] = sr.printText
            fState.nextCommit = pos + 1
        elseif sr.why or not sr.data or sr.data.workerError or sr.data.loadError then
            local reason = sr.why or (sr.data and (sr.data.workerError or sr.data.loadError)) or sr.err or "unknown error"
            fState.committed[pos] = brokenEntry(reason)
            fState.prints[pos] = sr.printText
            fState.nextCommit = pos + 1
        elseif not sr.data.mutated then
            fState.committed[pos] = sr.data.payload
            fState.prints[pos] = sr.printText
            fState.nextCommit = pos + 1
        else
            -- Test `pos` mutated shared file-scope state: discard speculative results for pos..total and run pos..total sequentially.
            fState.fallbackStarted = true
            for j = pos, total do
                local other = fState.specResults[j]
                if other and other.why then fState.crashed[j], fState.prints[j] = brokenEntry(other.why), other.printText end
                fState.specResults[j] = nil
            end
            -- Prioritize sequential fallback at the front of the queue so it finishes promptly.
            table.insert(queue, 1, {
                kind = "sequential",
                fIdx = fState.idx,
                startPos = pos,
                firstFailDetail = sr.data.failed and sr.data.failDetail or nil,
            })
            return
        end
    end
    if fState.nextCommit > total then
        finishFile(fState)
    end
end

local function makeLoadStdoutHooks(suppressLoadOutput)
    if not suppressLoadOutput then return nil, nil end
    local saved1, saved2
    local function before()
        C.fflush(nil)
        saved1, saved2 = C.dup(1), C.dup(2)
        local devnull = C.fopen("/dev/null", "wb")
        if devnull ~= nil then
            local fd = C.fileno(devnull)
            C.dup2(fd, 1)
            C.dup2(fd, 2)
            C.fclose(devnull)
        end
    end
    local function after()
        C.fflush(nil)
        if saved1 and saved1 >= 0 then C.dup2(saved1, 1); C.close(saved1) end
        if saved2 and saved2 >= 0 then C.dup2(saved2, 2); C.close(saved2) end
    end
    return before, after
end

local function popNextTask()
    while #queue > 0 do
        local task = table.remove(queue, 1)
        local fState = files[task.fIdx]
        if not fState.done then
            if task.kind == "sequential" or not fState.fallbackStarted then
                return task
            end
        end
    end
    return nil
end

local okLoop, loopErr = pcall(function()
    while true do
        while activeCount < maxWorkers do
            local task = popNextTask()
            if not task then break end
            local fState = files[task.fIdx]
            local tag = nextTag()
            if task.kind == "single" then
                local rec = { kind = "single", fIdx = task.fIdx, pos = task.pos, resPath = tag .. ".res", printPath = tag .. ".out" }
                assert(spawnChild(rec, function()
                    local before, after = makeLoadStdoutHooks(task.pos > 1)
                    local res = AddonTest.runSingle(fState.job, task.testIdx, before, after)
                    if not hadItems and itemData(false) then res.loadedItems = true end
                    return res
                end), "fork failed for test worker")
            else
                local remain = math.max(1, #fState.meta.selectedList - task.startPos + 1)
                local rec = { kind = "sequential", fIdx = task.fIdx, startPos = task.startPos, resPath = tag .. ".res", printPath = tag .. ".out", atPath = tag .. ".at", limit = timeout * remain, restartGC = true }
                assert(spawnChild(rec, function()
                    local before, after = makeLoadStdoutHooks(task.startPos > 1)
                    return AddonTest.runSequentialFrom(fState.job, task.startPos, #fState.meta.selectedList, fState.crashed, task.firstFailDetail, before, after, function(pos, name)
                        writeText(rec.atPath, pos .. " " .. name:gsub("[\r\n]", " "))
                        C.alarm(timeout) -- the limit is for each test
                    end, function(pos, entry) writeFramed(rec.resPath .. pos, entry) end)
                end), "fork failed for sequential fallback")
            end
        end
        if activeCount == 0 then
            if #queue == 0 then break end
        else
            local got = pollFinished(function(rec, why)
                local fState = files[rec.fIdx]
                local printed = takePrinted(rec.printPath)
                fState.elapsed = fState.elapsed + (rec.elapsed or 0)
                if fState.done then
                    os.remove(rec.resPath)
                    return
                end
                if rec.kind == "single" then
                    if fState.fallbackStarted then
                        os.remove(rec.resPath)
                        if why then fState.crashed[rec.pos], fState.prints[rec.pos] = brokenEntry(why), printed end
                        return
                    end
                    local data, err
                    if not why then data, err = decodeFramed(rec.resPath) else os.remove(rec.resPath) end
                    if data and data.loadedItems and not hadItems and #queue > 0 then
                        -- Decode items once in the parent without running GC (running GC while children are active breaks CoW on all shared pages!).
                        itemData(true)
                        hadItems = true
                    end
                    fState.specResults[rec.pos] = { data = data, err = err, why = why, printText = printed }
                    tryCommit(fState)
                else
                    -- Tests in order in one process, from startPos on. Each result is in its own file.
                    local data, err
                    if not why then data, err = decodeFramed(rec.resPath) else os.remove(rec.resPath) end
                    local at, name = readAndRemove(rec.atPath):match("^(%d+) (.*)$")
                    local total = #fState.meta.selectedList
                    fState.prints[rec.startPos] = printed
                    local last = data and data.last
                    if not last and (not at or data or total == 1 and why == "timeout") then -- outside a test, or the only one
                        finishFile(fState, why == "timeout" and tooLong(name)
                            or "the runner failed: " .. tostring(why or data and (data.workerError or data.loadError) or err or "unknown error"))
                        return
                    elseif not last then -- this test took the process with it, and never runs again
                        last = tonumber(at)
                        fState.crashed[last] = brokenEntry(why or err)
                    end
                    for pos = rec.startPos, last do fState.committed[pos] = fState.crashed[pos] or decodeFramed(rec.resPath .. pos) end
                    if last >= total then finishFile(fState); return end
                    table.insert(queue, 1, { kind = "sequential", fIdx = fState.idx, startPos = last + 1 })
                end
            end)
            if got == 0 and activeCount > 0 then C.usleep(2000) end
        end
    end
end)

killAllActive()
if not okLoop then
    io.stderr:write("ct_zygote failed: ", tostring(loopErr), "\n")
    os.exit(1)
end

-- Record shared boot timing (without any test or character names).
if manifest.bootOut then
    writeText(manifest.bootOut, string.format("%.6f", bootSeconds))
end
os.exit(0)
