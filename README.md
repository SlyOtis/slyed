<p align="center"><img src="macos/editor/icon.png" width="160" alt="The Slyed owl with its brain open and the languages above it"></p>

<h1 align="center">Slyed</h1>

<p align="center"><b>Slyed</b> is said like <i>sled</i>: /slɛd/</p>

<p align="center">A native code editor for working with Claude Code on macOS: plans reviewed hunk by hunk, a board of tasks run by agents in worktrees, a memory of what you ruled, an index of the code, and every session's files beside the editor.</p>

---

Slyed is everything that is not monitoring: the editor and Slyed.app, plan review, the board of tasks, memory, the code index and graph store, questions, the guards that steer a session, the warp and changes overlays, and the `slyed` MCP server. What each part does, the plugins, the cli and the keys are on the [product page](apps/slyed/README.md).

The monitor, the status line, the menu bar tray, the desktop widget, the accounts and their limits, the resources and the machine guard, is [slycbar](https://github.com/SlyOtis/slycbar), its own repo. The two share no code and nothing at runtime. Slyed keeps everything under `~/.slyed`: the SQLite store `~/.slyed/slyed.db` (`SLYED_DB` moves it), its own PostgreSQL 18 cluster `~/.slyed/pg` on port 5440 with the user and database `slyed` (`SLYED_PG` moves it), the checkout file `~/.slyed/home` and its plugin folder `~/.slyed/plugin`, a marketplace named `slyed`. Its cache is `~/.cache/slyed` (`SLYED_CACHE`). slycbar keeps `~/.slycbar` alone, and neither cli hands a command to the other: a slycbar command given to `slyed` prints the usage and exits 2.

## Requirements

- Apple silicon and macOS 14 or newer for the brew install
- The `postgresql@18` formula, which the cask pulls in
- To build from a checkout also: a Swift 6 toolchain, from Xcode or the command line tools; [just](https://github.com/casey/just) and `pnpm`; and a code signing certificate named `slyed` in the login keychain, where a self signed one made in Keychain Access is enough and keeps the permissions macOS grants across rebuilds
- `git`, and `claude` for the Claude Code plugins

## Install

With brew:

```
brew install --cask slyotis/slytech/slyed
```

A fresh Homebrew may need `brew trust slyotis/slytech` first. The cask places `Slyed.app`, links the cli, and its postflight runs `slyed install`, which sets up the launch agent `no.slytech.slyed`, the plugin and the move below. `slyed uninstall` removes the launch agent and the cli link; the store and `~/.slyed` stay.

From a checkout:

```
git clone git@github.com:SlyOtis/slyed.git
cd slyed
cp .env.example .env
just install
slyed plugin install --claude
```

`just install` runs `swift run -c release slyed install`. It builds and places `~/Applications/Slyed.app`, the cli at `~/.local/bin/slyed` and the launch agent `no.slytech.slyed`, bundles the editor's web assets with pnpm, migrates the store, and records the checkout in `~/.slyed/home`. The cli reads its skills and `editor/servers.json` from the checkout, so keep the clone where it is.

`slyed plugin install --claude` writes the Slyed plugins `slyed@slyed`, `slyed-init@slyed`, `slyed-graphs@slyed`, `slyed-memory@slyed`, `slyed-tasks@slyed` and `slyed-free@slyed` from the `slyed` marketplace in `~/.slyed/plugin`. `slyed@slyed` carries every skill folder of `skills/`.

To update, `git pull` and `just install` again, then `slyed plugin install` when `slyed plugin status` says a host is behind. `.env` is read at install time; every value is optional and `.env.example` lists them.

## Coming from slycbar

When Slyed and slycbar were one install, Slyed's data lived under `~/.slycbar`. `slyed install` makes the move once, when `~/.slyed/pg` does not exist yet, and only reads the old store:

1. It copies Slyed's data out of the old `~/.slycbar/pg` into `~/.slyed/pg` with pg_dump into psql, and leaves slycbar's tables (accounts, usage, statusline, tallies) and slycbar's tray feeds behind.
2. It rewrites the `enabledPlugins` keys `<id>@slycbar` to `<id>@slyed` with the same value, in `~/.claude/settings.json` and in every project in `~/.claude.json`.
3. It uninstalls the old user scope entries and registers the `slyed` marketplace.

## Development

```
just build        # release build
just test         # swift test, with SLYED_HOME set to this checkout
just ed tasks     # run the slyed cli without installing
just deploy       # bumps the version in macos/editor/package.json and releases it
```

The version lives in `macos/editor/package.json`. `slyed pack <dir>` builds a release `Slyed.app` in `<dir>`: the cli at `Contents/Helpers/slyed`, and the skills, `version.json` and the built editor in `Contents/Resources`, signed ad hoc.

## Release

`just deploy` bumps `macos/editor/package.json`, tags and publishes a GitHub release with sbump, then runs `bash macos/packaging/release.sh` on this Mac. The script builds the app with `slyed pack` into `.build/dist`, zips it, uploads `slyed-<version>-arm64.zip` to the release with `gh release upload`, and writes `Casks/slyed.rb` with the version and sha256 into the public tap [SlyOtis/homebrew-slytech](https://github.com/SlyOtis/homebrew-slytech) over your own git access. The cask's source is `packaging/homebrew/Casks/slyed.rb`.

## The tunnel and the Android app

`slyed tunnel` lets a device log in to this Mac: on the local network always, and at an ngrok address when ngrok is logged in.

```sh
slyed tunnel login <authtoken>   # logs ngrok in with the authtoken from the ngrok dashboard
slyed tunnel on [--local]        # serves this Mac on the local network, and through ngrok unless --local; prints each address and a code
slyed tunnel pair                # a new code; each code logs one device in, once, within ten minutes
slyed tunnel status              # the address and the devices that are logged in
slyed tunnel forget <device>     # logs a device out
slyed tunnel off
```

The local address is plain http on the port of the setting `tunnel.port`; the ngrok address is https. A device that logs in gets a token, kept on the Mac only as its hash in `~/.slyed/tunnel.json`, and sends it as a bearer header on every request. A logged in device reads the machine's load, its projects, a project's board and its open questions, answers a question, runs `slyed` commands in a project and starts or stops `claude -p` there with edits accepted. It also continues or forks an earlier prompt, sees its cost, tokens and changed files, undoes a turn in a git project, reads and tells the running Claude Code sessions, and reads the account with its meters.

The Android app is in `android/`: Kotlin and Jetpack Compose. It is built with Android Studio's JDK:

```sh
cd android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew :app:assembleDebug
```

## Layout

| Path | What |
| --- | --- |
| `macos/Sources/Core` | the `slyed` commands: tasks, memory, index and graph, review, guard, warp, install and the rest |
| `macos/Sources/slyed` | the cli |
| `macos/Sources/slyedapp` | Slyed.app: the editor, the pages, the warp and changes overlays |
| `macos/Sources/Store`, `macos/Sources/Kit`, `macos/Sources/Chrome` | the store, the base and the window chrome |
| `macos/Tests/CoreTests`, `macos/Tests/KitTests`, `macos/Tests/ChangelogFixtures` | the tests and their fixtures |
| `macos/editor/` | the editor's web assets, its language server catalogue and the logo |
| `macos/warp.html` | the warp overlay |
| `macos/skills/` | the skills the `slyed` plugin carries |
| `macos/packaging/homebrew/` | the source of the brew cask |
| `macos/apps/slyed/` | the product page |
| `macos/DESIGN.md` | the design system |
| `android/` | the Android app |

The store, the base and the window chrome are this repo's own targets `Store`, `Kit` and `Chrome` under `macos/Sources/`, declared in `macos/Package.swift`. slycbar carries its own copy; the two share no code.

## License and credit

MIT, see [LICENSE](LICENSE). Made by Martin Ottersland ([SlyOtis](https://github.com/SlyOtis)). Copy it, use it and change it, and keep the credit. Issues and pull requests that make a part reusable on its own are welcome.
