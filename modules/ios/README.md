# ios

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Build iPhone and Apple Watch apps in VS Code, with Xcode installed but closed.

**Installs** 9 packages, then Xcode if you say yes (10+ GB) · **Links** 1 file ·
**By hand** an Apple ID for Xcode, and your Mac password · **Taste** VS Code
instead of Xcode as the editor

## What you get

| For | Tool |
| --- | --- |
| Building, running, testing, simulators and devices | the [SweetPad](https://sweetpad.hyzyla.dev) extension for VS Code |
| Autocomplete and debugging | the `sweetpad` command, with Xcode's debugger |
| The Swift language in VS Code | the [Swift](https://marketplace.visualstudio.com/items?itemName=swiftlang.swift-vscode) extension |
| Swift in Claude Code: errors and go to definition | the `swift-lsp` plugin |
| Making the `.xcodeproj` from a short YAML file | [XcodeGen](https://github.com/yonaskolb/XcodeGen) |
| Formatting | `swift-format`, which comes with Xcode |
| Linting | [SwiftLint](https://github.com/realm/SwiftLint) |
| Readable build logs | `xcbeautify`, which SweetPad uses by itself |
| Installing and switching Xcode | [xcodes](https://github.com/XcodesOrg/xcodes), with `aria2` for faster downloads |
| Autocomplete without SweetPad, for another editor | [xcode-build-server](https://github.com/SolaWing/xcode-build-server) |

The Brewfile also names VS Code itself, and `jq`, which the hooks use. Xcode is
needed for its SDKs, simulators and build tools, which exist nowhere else.

## Set up

### First time on a machine

```sh
dot add ios      # packages, extensions, the plugin, ~/.swift-format
dot apply        # say yes to Xcode at the end: Apple ID, password, 10+ GB
dot doctor
```

After Xcode, the same run fetches the iOS and watchOS simulators, several GB
each. The question about Xcode is "no" by default and comes back on the next
`dot apply`.

With an Xcode from the App Store, `dot apply` asks about its licence, installs
its components and fetches the simulators. If that Xcode is not selected yet,
selecting it is the step at the end.

To run on a real device, also sign in once in Xcode; see
[below](#on-a-real-iphone-or-apple-watch).

## Using it

### A new project

Make a folder with these five files. They belong to the project, not to your
Mac.

**1. `project.yml`**: an iPhone app with a Watch app inside it.

```yaml
name: Hello
options:
  bundleIdPrefix: com.example
  defaultSourceDirectoryType: syncedFolder
  deploymentTarget:
    iOS: "26.0"
    watchOS: "26.0"
packages:
  SwiftLintPlugins:
    url: https://github.com/SimplyDanny/SwiftLintPlugins
    from: 0.65.0
targets:
  Hello:
    type: application
    platform: iOS
    sources: [Hello]
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: com.example.hello
      GENERATE_INFOPLIST_FILE: YES
      INFOPLIST_KEY_UILaunchScreen_Generation: YES
    dependencies:
      - target: HelloWatch
    buildToolPlugins:
      - plugin: SwiftLintBuildToolPlugin
        package: SwiftLintPlugins
    scheme:
      testTargets: [HelloTests]
  HelloWatch:
    type: application
    platform: watchOS
    sources: [HelloWatch]
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: com.example.hello.watchkitapp
      GENERATE_INFOPLIST_FILE: YES
      INFOPLIST_KEY_WKCompanionAppBundleIdentifier: com.example.hello
      EXCLUDED_ARCHS[sdk=watchsimulator*]: x86_64
    buildToolPlugins:
      - plugin: SwiftLintBuildToolPlugin
        package: SwiftLintPlugins
    scheme: {}
  HelloTests:
    type: bundle.unit-test
    platform: iOS
    sources: [HelloTests]
    settings:
      GENERATE_INFOPLIST_FILE: YES
    dependencies:
      - target: Hello
```

The Watch app's bundle identifier must start with the iPhone app's, or it is not
embedded. Put the code in `Hello/`, `HelloWatch/` and `HelloTests/`. A new
`.swift` file is picked up by itself; only a change to `project.yml` needs
`xcodegen generate` again.

**2. `.vscode/settings.json`**: format on save, and let SwiftLint run without
clicking "Trust & Enable" in Xcode.

```json
{
  "[swift]": {
    "editor.defaultFormatter": "swiftlang.swift-vscode",
    "editor.formatOnSave": true
  },
  "sweetpad.build.args": ["-skipPackagePluginValidation"],
  "debug.internalConsoleOptions": "openOnSessionStart"
}
```

The last line shows the Debug Console, where the app's log is;
[`vscode`](../vscode/README.md) keeps it closed. The formatter is not SweetPad's: that one
rewrites the file on disk, and VS Code does not wait for it.

**3. `.vscode/launch.json`**: F5 builds, starts and debugs the app.

```json
{
  "version": "0.2.0",
  "configurations": [
    { "type": "sweetpad-lldb", "request": "launch", "name": "SweetPad: Build and Run" }
  ]
}
```

**4. `.swiftlint.yml`**: without it, SwiftLint also lints the build output.

```yaml
excluded:
  - .build
  - DerivedData
```

**5. `.gitignore`**: what is generated, or holds paths on this Mac.

```gitignore
*.xcodeproj/
DerivedData/
.build/
buildServer.json
.sweetpad/
```

Then, in the folder:

```sh
xcodegen generate     # makes the .xcodeproj
sweetpad bsp init     # makes buildServer.json, for autocomplete
sweetpad build --scheme Hello \
  --destination "platform=iOS Simulator,name=iPhone 18 Pro" -- -skipPackagePluginValidation
code .
```

Build before you open VS Code the first time. Otherwise its indexing gets there first and
leaves a file where the Watch app's build wants a folder, and every build after that stops
with `HelloWatch.swiftmodule`: "Not a directory". To get out of it, run
`sweetpad clean --purge --scheme Hello` and build again. `EXCLUDED_ARCHS` is there because
the debugger cannot choose between two architectures in the Watch app.

In SweetPad's sidebar, pick the `Hello` scheme and an iPhone simulator, then
build and run. For the Watch app, pick `HelloWatch` and a Watch simulator. Lint
warnings show in the Problems panel, and tests run from SweetPad's Tests view.

### Go to definition and autocomplete

If they do nothing in the app's own files, `buildServer.json` is missing from
the folder VS Code opened. Nothing reports it, and a local Swift package works
without it.

```sh
sweetpad bsp init     # run once in each checkout: the file holds absolute paths
sweetpad bsp doctor   # checks that the server really starts
```

If answers are stale, run "Swift: Restart LSP Server" in VS Code. Searching the
whole project for references needs one build first. Claude Code's `swift-lsp`
reads the same file. For a project with its own build folder, see
[Details](#a-project-with-its-own-deriveddata).

### On a real iPhone or Apple Watch

1. Sign in once under **Xcode > Settings > Accounts**. This is the one step that
   needs Xcode's window: signing certificates are only made for an account added
   there.
2. Turn on Developer Mode on the device, under Settings > Privacy & Security.
3. Pick a signing team for the project, and the device in SweetPad's list.
   `sweetpad device info` says whether it is ready.

A free Apple ID is enough for your own devices; shipping needs the paid
membership. With that, an App Store Connect API key
(`-authenticationKeyPath`) can replace the sign-in. A Watch app installs through
the iPhone it is paired with.

### A Mac app

Set `platform: macOS` on the target and `macOS:` under `deploymentTarget`, and
pick "My Mac" as the destination. It needs no simulator. Outside the App Store
it must be signed with a Developer ID, which needs the paid membership, and
notarized with `sweetpad notarize`.

### "Simulator device type is not available"

macOS's simulator service was running before this Xcode came, and does not know its
devices. Doctor does not see it. Restart the service, or the Mac:

```sh
killall com.apple.CoreSimulator.CoreSimulatorService
```

### Upgrading Xcode

`brew upgrade` does not touch Xcode, and each version needs its own simulators:

```sh
xcodes install --latest --select --experimental-unxip
dot apply                             # fetches the new simulators
xcodes uninstall <old version>        # once your projects build with the new one
xcrun simctl runtime list
xcrun simctl runtime delete <id>      # the old runtimes, several GB each
```

A simulator you made yourself stays on its old runtime. Recreate it before you
delete that runtime.

## Files

| File | In `$HOME` | Holds |
| --- | --- | --- |
| `home/.swift-format` | `~/.swift-format` | linked: 4 spaces and 100 columns, for projects without their own |
| `data/vscode-extensions` | not linked | the VS Code extensions, read by all three hooks |
| `data/claude-plugins` | not linked | the Claude Code plugins, read by all three hooks |

## What doctor checks

- **A working Xcode is selected**, not just the Command Line Tools.
- **Xcode has installed its own components**, which the simulators need.
- **An iOS and a watchOS simulator are there.** Without one, SweetPad lists no
  destination and gives no reason. One of another version than Xcode builds for,
  or made for a single iPhone model, is a warning.
- **Both VS Code extensions are installed.**
- **`swift-lsp` is installed in Claude Code** for your user. With no `claude`
  command it is not checked, and doctor says so.

What each message means is in
[troubleshooting](../../docs/troubleshooting.md#ios).

## Removing it

`dot remove ios` takes the link away and deletes nothing else. The rest is large
or may serve something else, so it is named with the command to remove it:

| Left alone | Yours to run |
| --- | --- |
| the two VS Code extensions | `code --uninstall-extension <id>` |
| the `swift-lsp` plugin | `claude plugin uninstall <id>` |
| iOS and watchOS simulator runtimes | `xcrun simctl runtime delete <id>` |
| Xcode | `xcodes uninstall <version>` |

[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) takes all
four. The hook is silent unless `~/.swift-format` is still linked here, since
Xcode is on many Macs that never used this module.

## Details

### Not automatic

- **Xcode** needs an Apple ID with two-factor sign-in, and `sudo` to select it,
  so it is a [step you say yes to](../../docs/architecture.md#installed-is-not-set-up).
  `xcodes install --select` also accepts the licence. An Xcode from the App Store
  does not, so `apply.sh` runs `sudo xcodebuild -runFirstLaunch` for its
  components.
- **The simulators** wait until Xcode is selected. `apply.sh` then downloads only
  the versions that Xcode builds for and that are missing.
- **The `swiftlint` command** waits for an `/Applications/Xcode*.app`, because
  Homebrew refuses it without one. In a project, SwiftLint runs as a build plugin
  and does not need the command.
- **The Claude Code plugin** waits for `claude`, from the
  [`claude-code`](../claude-code/README.md) module. One you disabled with
  `/plugin` stays disabled; one you uninstalled comes back. It is installed with
  `claude plugin install`, since `enabledPlugins` in the settings only declares it.

The `sweetpad` command comes from a third-party Homebrew tap, which Homebrew
refuses until it is trusted. `trusted: true` in the Brewfile trusts that one
formula, not the whole tap.

### `~/.swift-format`

swift-format uses the nearest `.swift-format` in the file's folder or above it,
so a project's own wins. Without this one, the default of 2 spaces would reformat
every file Xcode makes on its first save. The file allows no comments, so the
reason is here.

### Why the editor settings are per project

Your own `settings.json` applies to every project, also those with no `.swift-format`,
and format on save would restyle them. In the project, a collaborator gets the settings
too.

### A project with its own DerivedData

With `-derivedDataPath` or `sweetpad.build.derivedDataPath`, autocomplete still
looks in Xcode's default folder, where packages are stale or missing. Add the
path after `bsp init`:

```sh
plutil -insert argv -string --derived-data-path -append buildServer.json
plutil -insert argv -string "$PWD/build/DerivedData" -append buildServer.json
```

### `buildServer.json` in other ways

SweetPad can write it on each build
(`sweetpad.build.autoGenerateBuildServerConfig`) or with "SweetPad: Set up Swift
code intelligence (BSP)", but leaves another tool's file alone. Without SweetPad,
build once and run
`xcode-build-server config -project <name>.xcodeproj -scheme <scheme>`; it reads
the build log.

### Doctor reads the disk

It never asks `code`, `claude`, `xcodebuild` or `simctl`, which can create the
state they report on. `xcode-select -p` still prints a path after Xcode is
deleted, so doctor also looks for `xcodebuild` there. Xcode 27 mounts simulators
only when they are used, so it reads `CoreSimulator/Images/images.plist` too.
