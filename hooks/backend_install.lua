local file = require("file")
local o = require("omarchy")

local function backup_path(dir, name)
    return file.join_path(dir, ".mise-backup-" .. name .. "-" .. os.time())
end

-- Omarchy keeps one checkout per theme, so older Mise versions must not look installed.
local function prune_other_versions(install_path)
    local parent = install_path:match("^(.*)/[^/]+$")
    if not parent or not file.exists(parent) then
        return
    end
    for _, path in ipairs(file.list(parent)) do
        if path ~= install_path then
            file.remove(path, { recursive = true })
        end
    end
end

local function restore(target, backup, name, previous)
    if file.exists(target) then
        file.remove(target, { recursive = true })
    end
    if backup then
        file.move(backup, target)
    end
    if previous ~= "" and previous ~= name then
        pcall(o.set_theme, previous)
    elseif backup then
        pcall(o.set_theme, name)
    end
end

function PLUGIN:BackendInstall(ctx)
    local options = ctx.options or {}
    local ref = ctx.version == "latest" and "" or ctx.version
    o.check_ref(ref)

    local source = o.source(ctx.tool, options.url)
    local canonical = o.canonical(source)
    local name = o.theme_name(source)
    local themes_dir = o.themes_dir()
    local target = file.join_path(themes_dir, name)

    if file.exists(target) then
        local stat = file.stat(target)
        if not stat or not stat.is_dir or stat.is_symlink then
            error("theme target exists and is not a directory: " .. target)
        end
        local origin = o.origin(target)
        if origin and o.canonical(origin) == canonical and o.ref_matches(target, ref) then
            o.write_marker(ctx.install_path, {
                source = source,
                canonical = canonical,
                commit = o.head(target),
                ref = ref,
                target = name,
            })
            prune_other_versions(ctx.install_path)
            print("Adopted existing theme " .. name)
            return {}
        end
    end

    local stage = file.join_path(ctx.download_path, "repo")
    o.clone(source, ref, stage)
    if not file.exists(file.join_path(stage, "colors.toml")) then
        error("repository is not an Omarchy theme: colors.toml is missing")
    end
    local commit = o.head(stage)

    local backup
    if file.exists(target) then
        local stat = file.stat(target)
        if not stat or not stat.is_dir or stat.is_symlink then
            error("theme target exists and is not a directory: " .. target)
        end
        local origin = o.origin(target)
        if not origin or o.canonical(origin) ~= canonical then
            error("theme '" .. name .. "' is already installed from another source: " .. target)
        end
        if o.dirty(target) then
            error("theme has local changes, refusing to replace it: " .. target)
        end
        backup = backup_path(themes_dir, name)
        file.move(target, backup)
    end

    file.mkdir(themes_dir)
    local moved, move_err = pcall(file.move, stage, target)
    if not moved then
        if backup then
            file.move(backup, target)
        end
        error(move_err)
    end

    local previous = o.current_theme()
    local applied, apply_err = pcall(o.set_theme, name)
    if not applied then
        restore(target, backup, name, previous)
        error(apply_err)
    end

    if backup then
        file.remove(backup, { recursive = true })
    end
    o.write_marker(ctx.install_path, {
        source = source,
        canonical = canonical,
        commit = commit,
        ref = ref,
        target = name,
    })
    prune_other_versions(ctx.install_path)
    return {}
end
