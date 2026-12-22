-- List the sources named by each selected TOC without running addon code.
-- Use the same client directives, nested XML, sibling and case handling as ct test.
local _, _, _, _, H = dofile("tests/harness.lua")()
H.visualXML = assert(loadfile("tests/fake_xml.lua"))("visual")
local root = arg[1]
local files = {}
for i = 2, #arg, 2 do
    local client, seen = arg[i], {}
    local opts = { client = client, root = root, xml = true, l9 = true,
        xmlCaseless = true, warnings = {}, inputs = files }
    local function visit(toc)
        if not toc or seen[toc] then return end
        seen[toc], files[toc] = true, true
        for _, dep in ipairs(H.tocDeps(toc, client)) do
            local name, lower = dep.name, dep.name:lower()
            if lower ~= "checkthat" and not lower:match("^blizzard_") then
                assert(name ~= "." and name ~= ".." and not name:find("[/\\:]"), "invalid dependency name")
                visit(H.pickToc(root .. "/" .. name, name, client))
            end
        end
        assert(H.tocFiles(toc, opts))
    end
    local toc = arg[i + 1]
    -- The runner sends a sibling name for a load-on-demand request.
    if not toc:find("/", 1, true) then toc = H.pickToc(root .. "/" .. toc, toc, client) end
    visit(toc)
end
for path in pairs(files) do io.write(path, "\0") end
