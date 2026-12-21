<p align="center"><img src="editor/icon.png" width="160" alt="The Slyed owl with its brain open and the languages above it"></p>

<h1 align="center">Slyed</h1>

<p align="center"><b>Slyed</b> is said like <i>sled</i>: /slɛd/</p>

<p align="center">A native code editor for working with Claude Code on macOS: plans reviewed hunk by hunk, a board of tasks run by agents in worktrees, a memory of what you ruled, an index of the code, and every session's files beside the editor.</p>

---

Slyed is everything that is not monitoring: the editor and Slyed.app, plan review, the board of tasks, memory, the code index and graph store, questions, the guards that steer a session, the warp and changes overlays, and the `slyed` MCP server. What each part does, the plugins, the cli and the keys are on the [product page](apps/slyed/README.md).

The monitor, the status line, the menu bar tray, the desktop widget, the accounts and their limits, the resources and the machine guard, is [slycbar](https://github.com/SlyOtis/slycbar), its own repo. The two share one store under `~/.slycbar` and one plugin marketplace, and a slycbar command given to `slyed` is handed to `slycbar`, so install both to use both.

## Requirements

- macOS 14 or newer
- A Swift 6 toolchain, from Xcode or the command line tools
- [just](https://github.com/casey/just) and `pnpm`
- A code signing certificate named `slyed` in the login keychain; a self signed one made in Keychain Access is enough, and it keeps the permissions macOS grants across rebuilds
- SSH access to GitHub on the first build, which fetches [slycore](https://github.com/SlyOtis/slycore) and the tree-sitter grammars
- `git`, and `claude` for the Claude Code plugins

## Install

```
git clone git@github.com:SlyOtis/slyed.git
cd slyed
cp .env.example .env
just install
slyed plugin install --claude
```

`just install` runs `swift run -c release slyed install`. It builds and places `~/Applications/Slyed.app`, the cli at `~/.local/bin/slyed` and the launch agent `no.slytech.slyed`, bundles the editor's web assets with pnpm, migrates the store, and records the checkout in `~/.slycbar/slyed-home`. The cli reads its skills and `editor/servers.json` from the checkout, so keep the clone where it is.

`slyed plugin install --claude` writes only the Slyed plugins, `slyed`, `slyed-init`, `slyed-graphs`, `slyed-memory` and `slyed-tasks` from the `slycbar` marketplace, into the shared `~/.slycbar/plugin`, and keeps slycbar's entry there. `slyed@slycbar` carries every skill folder of `skills/`.

To update, `git pull` and `just install` again, then `slyed plugin install` when `slyed plugin status` says a host is behind. `.env` is read at install time; every value is optional and `.env.example` lists them.

## Coming from `slybar`

The one cli `slybar` is now two. `~/.local/bin/slybar` stays as a link to `slycbar`, which hands every command that is not its own to `slyed`, and each call says the new name on stderr. The old `slycbar@slycbar` plugin with everything in it becomes `slyed@slycbar` when `slyed plugin install` runs.

## Development

```
just build        # release build
just test         # swift test, with SLYBAR_HOME set to this checkout
just ed tasks     # run the slyed cli without installing
just deploy       # bumps the version in editor/package.json and releases it
```

The version lives in `editor/package.json`.

## Layout

| Path | What |
| --- | --- |
| `Sources/Core` | the `slyed` commands: tasks, memory, index and graph, review, guard, warp, install and the rest |
| `Sources/slyed` | the cli |
| `Sources/slyedapp` | Slyed.app: the editor, the pages, the warp and changes overlays |
| `Tests/CoreTests`, `Tests/ChangelogFixtures` | the tests and their fixtures |
| `editor/` | the editor's web assets, its language server catalogue and the logo |
| `warp.html` | the warp overlay |
| `skills/` | the skills the `slyed` plugin carries |
| `apps/slyed/` | the product page |
| `DESIGN.md` | the design system |

The store, the base and the window chrome are the `Store`, `Kit` and `Chrome` products of [slycore](https://github.com/SlyOtis/slycore), a tagged dependency in `Package.swift` shared with slycbar.

## License and credit

MIT, see [LICENSE](LICENSE). Made by Martin Ottersland ([SlyOtis](https://github.com/SlyOtis)). Copy it, use it and change it, and keep the credit. Issues and pull requests that make a part reusable on its own are welcome.
