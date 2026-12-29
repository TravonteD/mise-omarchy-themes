local cmd = require("cmd")
local o = require("omarchy")

function PLUGIN:BackendListVersions(ctx)
    local options = ctx.options or {}
    local source = o.source(ctx.tool, options.url)
    local out = cmd.exec('git ls-remote --heads --tags "$MISE_OMARCHY_URL"', {
        env = {
            GIT_TERMINAL_PROMPT = "0",
            GIT_SSH_COMMAND = "ssh -oBatchMode=yes",
            MISE_OMARCHY_URL = source,
        },
        timeout = 120,
    })

    local versions = { "latest" }
    local seen = { latest = true }
    for line in out:gmatch("[^\n]+") do
        local ref = line:match("^%x+%s+(.+)$")
        if ref and not ref:find("%^{}$") then
            local name = ref:gsub("^refs/tags/", ""):gsub("^refs/heads/", "")
            if name ~= "" and not seen[name] then
                seen[name] = true
                table.insert(versions, name)
            end
        end
    end
    return { versions = versions }
end
