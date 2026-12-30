# mise-omarchy-themes

A mise backend plugin for installing [Omarchy](https://omarchy.org) themes from git repositories.

## Usage

```toml
[plugins]
omarchy-themes = "https://github.com/TravonteD/mise-omarchy-themes"

[tools]
# GitHub shorthand, default branch
"omarchy-themes:owner/omarchy-nord-theme" = "latest"

# Explicit URL and tag
"omarchy-themes:nord" = { version = "v1.2.0", url = "https://gitlab.com/team/omarchy-nord-theme.git" }
```

Or install the plugin directly:

```sh
mise plugins install omarchy-themes https://github.com/TravonteD/mise-omarchy-themes
```

`version` is a git tag or branch; `latest` uses the default branch. Installed themes are applied with Omarchy. Run `mise install --force` to refresh the default branch or after changing `url`.
