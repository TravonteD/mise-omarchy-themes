local cmd = require("cmd")
local file = require("file")
local o = require("omarchy")

function PLUGIN:BackendUninstall(ctx)
    local marker = o.read_marker(ctx.install_path)
    if not marker or type(marker.target) ~= "string" then
        return {}
    end

    local name = marker.target
    local target = file.join_path(o.themes_dir(), name)
    if not file.exists(target) then
        return {}
    end

    local stat = file.stat(target)
    if not stat or not stat.is_dir or stat.is_symlink then
        error("refusing to remove: theme target is not a directory: " .. target)
    end
    local origin = o.origin(target)
    if not origin or o.canonical(origin) ~= marker.canonical then
        error("refusing to remove theme '" .. name .. "': its origin no longer matches")
    end
    if o.head(target) ~= marker.commit then
        error("refusing to remove theme '" .. name .. "': it was updated outside mise")
    end
    if o.dirty(target) then
        error("refusing to remove theme '" .. name .. "': it has local changes")
    end

    cmd.exec('omarchy-theme-remove "$MISE_OMARCHY_NAME"', {
        env = { MISE_OMARCHY_NAME = name },
    })
    return {}
end
