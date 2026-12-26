# Fork as a custom branch with upstream remote

We keep this project as a full fork of `trikoo.control-center` in `~/code/omarchy-control-center`, with the original repository as the `upstream` remote and all custom work on the `custom` branch. The installed plugin at `~/.config/omarchy/plugins/trikoo.control-center` is a symlink to this checkout so the Omarchy shell watches and reloads the working tree while the plugin id stays `trikoo.control-center` (preserving bar layout and `control-center.json`).

## Consequences

- Upstream updates are merged with `git fetch upstream && git merge upstream/main` on `custom`.
- Do not edit the old installed copy; it was moved out of the plugins directory to avoid duplicate registration of `trikoo.control-center`.
- A future GitHub fork only needs a new `origin` remote pointing to the fork.
