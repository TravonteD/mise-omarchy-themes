#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

export HOME="$T/home"
export MISE_DATA_DIR="$T/mise/data"
export MISE_CONFIG_DIR="$T/mise/config"
export MISE_CACHE_DIR="$T/mise/cache"
export MISE_STATE_DIR="$T/mise/state"
export MISE_YES=1
export MISE_QUIET=1
export PATH="$T/bin:$PATH"
export GIT_CONFIG_GLOBAL="$T/gitconfig"

mkdir -p "$HOME" "$MISE_CONFIG_DIR" "$T/bin" "$T/repos" "$T/src"
git config --file "$GIT_CONFIG_GLOBAL" user.email test@example.com
git config --file "$GIT_CONFIG_GLOBAL" user.name Test

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

assert_exists() { [[ -e $1 ]] || fail "expected $1 to exist"; }
assert_missing() { [[ ! -e $1 ]] || fail "expected $1 to be missing"; }

mise_ok() {
    local out
    if ! out=$(mise "$@" 2>&1); then
        echo "$out" >&2
        fail "mise $*"
    fi
}

mise_fails() {
    local out
    if out=$(mise "$@" 2>&1); then
        echo "$out" >&2
        fail "expected mise $* to fail"
    fi
}

cat > "$T/bin/omarchy-git-url-check" <<'EOF'
#!/usr/bin/env bash
[[ $1 != -* && $1 != *"::"* ]] || exit 1
if [[ $1 =~ ^([A-Za-z0-9][A-Za-z0-9+.-]*):// ]]; then
    case "${BASH_REMATCH[1]}" in
        ssh|git|git+ssh|ssh+git|http|https|ftp|ftps|file) ;;
        *) exit 1 ;;
    esac
fi
EOF

cat > "$T/bin/omarchy-theme-set" <<'EOF'
#!/usr/bin/env bash
name="$1"
dir="$HOME/.config/omarchy/themes/$name"
[[ -f $dir/colors.toml ]] || { echo "missing colors.toml" >&2; exit 1; }
[[ ! -f $dir/INVALID ]] || { echo "invalid theme" >&2; exit 1; }
mkdir -p "$HOME/.local/state/omarchy/current"
printf '%s' "$name" > "$HOME/.local/state/omarchy/current/theme.name"
echo "set $name" >> "$HOME/theme.log"
EOF

cat > "$T/bin/omarchy-theme-remove" <<'EOF'
#!/usr/bin/env bash
name="$1"
echo "remove $name" >> "$HOME/theme.log"
rm -rf "$HOME/.config/omarchy/themes/$name"
if [[ $(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null) == "$name" ]]; then
    printf 'tokyo-night' > "$HOME/.local/state/omarchy/current/theme.name"
fi
EOF

chmod +x "$T/bin/"*

make_theme() {
    local dir=$1 remote=$2
    mkdir -p "$dir"
    git -C "$dir" init -q
    echo 'mode = "dark"' > "$dir/colors.toml"
    git -C "$dir" add .
    git -C "$dir" commit -qm v1
    git -C "$dir" tag v1.0.0
    git clone -q --bare "$dir" "$remote"
    echo '# v2' >> "$dir/colors.toml"
    git -C "$dir" add .
    git -C "$dir" commit -qm v2
    git -C "$dir" tag v2.0.0
    git -C "$dir" push -q "$remote" HEAD:master --tags
}

make_theme "$T/src/omarchy-demo-theme" "$T/repos/omarchy-demo-theme.git"
make_theme "$T/src/omarchy-bad-theme" "$T/repos/omarchy-bad-theme.git"
echo invalid > "$T/src/omarchy-bad-theme/INVALID"
git -C "$T/src/omarchy-bad-theme" add INVALID
git -C "$T/src/omarchy-bad-theme" commit -qm invalid
git -C "$T/src/omarchy-bad-theme" tag -f v2.0.0
git -C "$T/src/omarchy-bad-theme" push -q --force "$T/repos/omarchy-bad-theme.git" HEAD:master v2.0.0
make_theme "$T/other/omarchy-demo-theme" "$T/other-repos/omarchy-demo-theme.git"

URL="file://$T/repos/omarchy-demo-theme.git"
BAD_URL="file://$T/repos/omarchy-bad-theme.git"
OTHER_URL="file://$T/other-repos/omarchy-demo-theme.git"
THEME_DIR="$HOME/.config/omarchy/themes/demo"
BAD_DIR="$HOME/.config/omarchy/themes/bad"
CURRENT="$HOME/.local/state/omarchy/current/theme.name"
INSTALL_DIR="$MISE_DATA_DIR/installs/omarchy-theme-owner-omarchy-demo-theme/latest"

write_config() {
    cat > "$MISE_CONFIG_DIR/config.toml"
}

mise_ok plugins link omarchy-theme "$ROOT"

write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-demo-theme" = { version = "latest", url = "$URL" }
EOF
mise_ok install
assert_exists "$THEME_DIR/colors.toml"
assert_exists "$INSTALL_DIR/marker.json"
[[ $(cat "$CURRENT") == demo ]] || fail "theme was not applied"

# Adoption of a native install: remove Mise's marker, dirty the checkout, and reinstall.
rm -rf "$MISE_DATA_DIR/installs/omarchy-theme-owner-omarchy-demo-theme"
echo local > "$THEME_DIR/local.txt"
sets_before=$(grep -c '^set ' "$HOME/theme.log" || true)
mise_ok install
assert_exists "$INSTALL_DIR/marker.json"
assert_exists "$THEME_DIR/local.txt"
[[ $(grep -c '^set ' "$HOME/theme.log" || true) == "$sets_before" ]] || fail "adoption should not reapply the theme"
rm -f "$THEME_DIR/local.txt"

# Switching tags replaces the checkout and applies the new theme.
write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-demo-theme" = { version = "v1.0.0", url = "$URL" }
EOF
mise_ok install
[[ $(git -C "$THEME_DIR" rev-parse HEAD) == $(git -C "$T/repos/omarchy-demo-theme.git" rev-parse v1.0.0) ]] || fail "v1 was not installed"
write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-demo-theme" = { version = "v2.0.0", url = "$URL" }
EOF
mise_ok install
[[ $(git -C "$THEME_DIR" rev-parse HEAD) == $(git -C "$T/repos/omarchy-demo-theme.git" rev-parse v2.0.0) ]] || fail "v2 was not installed"

# Local changes block replacement.
echo change >> "$THEME_DIR/colors.toml"
write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-demo-theme" = { version = "v1.0.0", url = "$URL" }
EOF
mise_fails install
[[ $(git -C "$THEME_DIR" rev-parse HEAD) == $(git -C "$T/repos/omarchy-demo-theme.git" rev-parse v2.0.0) ]] || fail "dirty replacement changed the checkout"
git -C "$THEME_DIR" checkout -- colors.toml

# Another repository with the same derived theme name is a collision.
write_config <<EOF
[tools]
"omarchy-theme:custom" = { version = "latest", url = "$OTHER_URL" }
EOF
mise_fails install --force
[[ $(git -C "$THEME_DIR" remote get-url origin) == "$URL" ]] || fail "collision overwrote the installed theme"

# A failed apply restores the previous checkout and reapplies it.
write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-bad-theme" = { version = "v1.0.0", url = "$BAD_URL" }
EOF
mise_ok install
[[ $(cat "$CURRENT") == bad ]] || fail "bad v1 was not applied"
write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-bad-theme" = { version = "v2.0.0", url = "$BAD_URL" }
EOF
mise_fails install
[[ $(git -C "$BAD_DIR" rev-parse HEAD) == $(git -C "$T/repos/omarchy-bad-theme.git" rev-parse v1.0.0) ]] || fail "failed apply did not restore v1"
[[ $(cat "$CURRENT") == bad ]] || fail "previous theme was not reapplied"

# Uninstall removes the theme through Omarchy.
write_config <<EOF
[tools]
"omarchy-theme:owner/omarchy-demo-theme" = { version = "latest", url = "$URL" }
EOF
mise_ok install --force
mise_ok uninstall "omarchy-theme:owner/omarchy-demo-theme@latest" --yes
assert_missing "$THEME_DIR"
grep -q "remove demo" "$HOME/theme.log" || fail "native remove was not called"

echo "ok"
