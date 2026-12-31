# ios

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

iPhone and Apple Watch apps, written in VS Code. Xcode is installed because its
SDKs, simulators, `xcodebuild` and `lldb-dap` exist nowhere else, but it is
not the editor: nothing in the daily loop below opens it.

## What it manages

| Job | Tool |
|---|---|
| Build, run, simulators, devices, tests | [SweetPad](https://sweetpad.hyzyla.dev) extension (`sweetpad.sweetpad`) |
| Autocomplete (its build server) and debugging (`sweetpad dap`, Xcode's lldb-dap) | `sweetpad` CLI, from `sweetpad-dev/tap` |
| Swift language support, SwiftPM, test explorer | [Swift](https://marketplace.visualstudio.com/items?itemName=swiftlang.swift-vscode) extension (`swiftlang.swift-vscode`) |
| The `.xcodeproj`, generated from YAML | [XcodeGen](https://github.com/yonaskolb/XcodeGen) |
| Formatting | `swift-format`, bundled with Xcode; SweetPad's default |
| Linting | [SwiftLint](https://github.com/realm/SwiftLint), as a build plugin per project, and as a CLI once Xcode is installed |
| `buildServer.json` for an `.xcodeproj` outside SweetPad | [xcode-build-server](https://github.com/SolaWing/xcode-build-server) |
| Readable build logs | `xcbeautify`, which SweetPad pipes through when it is installed |
| Installing and switching Xcode | [xcodes](https://github.com/XcodesOrg/xcodes), with `aria2` for parallel downloads |
| Swift in Claude Code: diagnostics, go-to-definition | the `swift-lsp` plugin (`swift-lsp@claude-plugins-official`), on Xcode's `sourcekit-lsp` |
| The editor, and the `code` CLI `apply.sh` installs extensions with | the `visual-studio-code` cask |
| Reading VS Code's and Claude Code's install records in all three hooks | `jq` |

```mermaid
flowchart LR
  Y["project.yml"] -- xcodegen --> P[".xcodeproj"]
  P --> S["SweetPad<br/>build · run · test"]
  S -- xcodebuild --> X["Xcode toolchain"]
  X --> SIM["iPhone + Watch<br/>simulators"]
  S -- "sweetpad bsp" --> L["SourceKit-LSP<br/>autocomplete"]
```

`apply.sh` installs the two VS Code extensions and the Claude Code plugin
when they are missing, and, once Xcode is selected, Xcode's own components
and the iOS and watchOS simulator runtimes.

### Not automatic

**Xcode itself.** `xcodes` needs an Apple ID with two-factor sign-in, and
selecting the result needs `sudo`; neither belongs in a run that should finish
unattended. `apply.sh` warns until Xcode is selected, and `dot apply` offers
the download as its [last step](../../docs/architecture.md#installed-is-not-set-up),
no by default. `xcodes install --select` also accepts the licence and runs the
first-launch step. An Xcode from the App Store does neither: `dot apply` asks
about the licence before it runs brew, and `apply.sh` runs
`sudo xcodebuild -runFirstLaunch` before the simulators, which cannot be
downloaded without it.

**The SweetPad CLI's tap is trusted in the Brewfile.** Homebrew refuses a
formula from a third-party tap until someone trusts it. `trusted: true` on that
one line trusts that one formula, not the rest of `sweetpad-dev/tap`.

**The `swiftlint` CLI waits for Xcode.** Homebrew will not install it with only
the Command Line Tools, so its Brewfile line applies only once an
`/Applications/Xcode*.app` exists. From then on `doctor` reports it missing
until the next `dot apply`.

**The simulators wait for Xcode.** Once one is selected, `apply.sh` runs
`xcodebuild -downloadPlatform iOS` and `watchOS` for whichever runtime is
missing in the version that Xcode's SDK has. That is several gigabytes each, and it is announced before it starts.

**The Claude Code plugin waits for `claude`.** The CLI comes from the
`claude-code` module, and a module cannot depend on another, so without it
`apply.sh` says the plugin waits and moves on. With it, `apply.sh` runs
`claude plugin install <id> --scope user` for each line of
`data/claude-plugins` that `~/.claude/plugins/installed_plugins.json` does not
list at user scope. Writing `enabledPlugins` into `~/.claude/settings.json`
would not do: that only declares a plugin, it never installs one. The install
registers the official marketplace when it is missing. Disabling the plugin
with `/plugin` is left alone; only an uninstalled one is put back.

## Files

| File | In `$HOME` | Holds |
| --- | --- | --- |
| `home/.swift-format` | `~/.swift-format` | the fallback swift-format config, linked |
| `data/vscode-extensions` | not linked | the extension ids `apply.sh` installs and `doctor.sh` checks |
| `data/claude-plugins` | not linked | the Claude Code plugin ids, likewise |

### `~/.swift-format`

swift-format looks for `.swift-format` in the file's directory and every
directory above it, so this one is the fallback for any project under `$HOME`
that has none of its own. It sets 4-space indentation and 100-column lines:
Xcode's indentation and your editor's ruler. swift-format's own default is 2
spaces, which would reformat every Xcode-generated file on its first save. The
file is plain JSON and swift-format accepts no comments in it, which is why
the reason lives here.

A project that commits its own `.swift-format` wins over this one, which is
what you want for anything shared.

## Using it

### First time on a machine

```sh
dot add ios                                          # packages, extensions, swift-lsp, ~/.swift-format
dot apply                                            # say yes to Xcode at the end: Apple ID + sudo; 10+ GB
dot doctor
```

With an Xcode from the App Store, `dot apply` is enough: it asks about the
licence, installs Xcode's components and fetches the simulators.

### A new project

These five files are the whole setup. Nothing about them is global;
[why the editor settings are per project](#why-the-editor-settings-are-per-project)
says why.

`project.yml`, one iPhone app with its Watch app inside it:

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
    buildToolPlugins:
      - plugin: SwiftLintBuildToolPlugin
        package: SwiftLintPlugins
    scheme: {}
  HelloTests:
    type: bundle.unit-test
    platform: iOS
    sources: [HelloTests]
    dependencies:
      - target: Hello
```

The Watch app's bundle identifier has to start with the iPhone app's, or the
iPhone app will not embed it. With `syncedFolder`, a new `.swift` file needs
no regenerate; only a change to `project.yml` does.

`.vscode/settings.json`:

```json
{
  "[swift]": {
    "editor.defaultFormatter": "sweetpad.sweetpad",
    "editor.formatOnSave": true
  },
  "sweetpad.build.args": ["-skipPackagePluginValidation"]
}
```

`-skipPackagePluginValidation` is what lets `xcodebuild` run the SwiftLint
plugin without first clicking "Trust & Enable" in Xcode's GUI.

`.vscode/launch.json`, so F5 builds, launches and attaches:

```json
{
  "version": "0.2.0",
  "configurations": [
    { "type": "sweetpad-lldb", "request": "launch", "name": "SweetPad: Build and Run" }
  ]
}
```

`.swiftlint.yml`, at least the exclusions, or SwiftLint lints the build
output:

```yaml
excluded:
  - .build
  - DerivedData
```

`.gitignore`, for what is generated or holds this machine's paths:

```gitignore
*.xcodeproj/
DerivedData/
.build/
buildServer.json
.sweetpad/
```

Then:

```sh
xcodegen generate     # or: SweetPad: Generate an Xcode project using XcodeGen
sweetpad bsp init     # buildServer.json; see the next section
code .
```

In SweetPad's sidebar, pick the `Hello` scheme and an iPhone simulator, then
build and run. Pick `HelloWatch` and a Watch simulator for the Watch app.
Lint warnings land in the Problems panel with the build. Tests run from
SweetPad's Tests view.

### Go to definition and autocomplete

SourceKit-LSP understands a Swift package on its own, but an `.xcodeproj` only
through a build server, which it finds as `buildServer.json` in the folder VS
Code opened. Without that file nothing fails: autocomplete and go to definition
work inside a local package and do nothing in the app's own files.

```sh
sweetpad bsp init     # writes buildServer.json next to the .xcodeproj
sweetpad bsp doctor   # checks that its argv really starts a server
```

`xcode-build-server config -project <name>.xcodeproj -scheme <scheme>` writes
the same file without SweetPad, for a project opened in another editor.

The SweetPad extension can also write it when it builds
(`sweetpad.build.autoGenerateBuildServerConfig`), and "SweetPad: Set up Swift
code intelligence (BSP)" does it on demand. It leaves a file that another tool
wrote alone. SweetPad's server reads the compiler arguments from the project, so
completion works before the first build; searching the whole project for
references needs the index a build writes. `xcode-build-server` reads the build
log instead, so with it, build once first. If answers are stale, run "Swift:
Restart LSP Server", or reload the window.

**The file holds absolute paths**, to the project and to the `sweetpad`
binary, so it is ignored rather than committed. Each checkout runs `bsp init`
once.

**A project that builds into its own DerivedData has to say so.** With
`-derivedDataPath` or `sweetpad.build.derivedDataPath` set, the server still
hands SourceKit-LSP compiler arguments that point at Xcode's default
DerivedData, where the project's own packages are stale or missing. `bsp
serve` takes `--derived-data-path`, but `bsp init` does not write it, so add
it to `argv` afterwards:

```sh
plutil -insert argv -string --derived-data-path -append buildServer.json
plutil -insert argv -string "$PWD/build/DerivedData" -append buildServer.json
```

`plutil` rewrites the file as compact JSON, which SourceKit-LSP reads fine.
The `swift-lsp` plugin runs the same SourceKit-LSP, so Claude Code gets go to
definition in the app's files from the same file.

### A Mac app

The same tools build one: set `platform: macOS` on the target and `macOS:` under
`deploymentTarget` in `project.yml`, and pick "My Mac" as the destination. It
needs no simulator. Outside the App Store, a Mac app has to be signed with a
Developer ID, which needs the paid membership, and notarized; `sweetpad
notarize` does the second.

### Why the editor settings are per project

Your VS Code `settings.json` is JSONC you write by hand, comments included. No
tool here can merge a key into that without rewriting the file, and the repo
does not rewrite a file the user owns. So the module installs the two
extensions and leaves every setting to the project's `.vscode/settings.json`,
which is where SweetPad's own documentation puts them, and where a
collaborator who clones the project gets them too.

### On a real iPhone or Apple Watch

SweetPad lists a connected device next to the simulators. A device needs
Developer Mode turned on (Settings > Privacy & Security), and the build needs
a signing team. A free Apple ID works for running on your own devices, and a
paid membership is only needed to ship. A Watch app installs through the
iPhone it is paired with.

**Signing is the one step that needs Xcode's window.** `xcodebuild
-allowProvisioningUpdates` creates certificates and profiles only for an
account added under Xcode > Settings > Accounts, so sign in there once. The
alternative is an App Store Connect API key (`-authenticationKeyPath`), which
needs the paid membership. `sweetpad device info` then says whether a device
is ready to build to.

### Upgrading Xcode

`brew upgrade` does not touch Xcode, and each version builds against its own
simulators:

```sh
xcodes install --latest --select --experimental-unxip
dot apply                             # fetches the simulators the new SDKs need
xcodes uninstall <old version>        # once your projects build with the new one
xcrun simctl runtime list
xcrun simctl runtime delete <id>      # the old runtimes, several GB each
```

A simulator device stays on the runtime it was created with, so recreate the ones
you made yourself before deleting that runtime.

## What doctor checks

`doctor.sh` checks what fails without saying so:

- Xcode, not just the Command Line Tools, is the selected developer directory.
  `xcode-select -p` keeps printing a path after the app is deleted, so it also
  checks that `xcodebuild` exists there.
- Xcode has installed its own components, which the simulators need. If not, that
  is a failure and `dot apply` installs them.
- An iOS and a watchOS simulator runtime are on disk. Without one, SweetPad
  simply lists no destination. One in another version than the selected Xcode's
  SDK is a warning, and so is one made for a single iPhone model. Older Xcodes leave a `.simruntime` under
  `/Library/Developer/CoreSimulator`. Xcode 27 mounts each runtime as a
  cryptex under `/var/run`, which is empty until CoreSimulator mounts it, so
  the check also reads the registry in `CoreSimulator/Images/images.plist`.
- Both extensions are installed in VS Code.
- `swift-lsp` is installed in Claude Code at user scope. Without it, Claude
  edits Swift blind and offers the plugin again. With no `claude` CLI at all it
  is not checked, and says so.

It reads all of it from disk, never from `code`, `claude`, `xcodebuild` or
`simctl`: a tool asked a question can create the very state it reports on, and
a doctor never writes.

## Removing it

`dot remove ios` deletes nothing. Xcode, the runtimes, the extensions and the
plugin are large or easy to use for something else, and nothing can tell which
of them this module put there, so it names what is left and the commands that
remove each:

| Left alone | Yours to run |
|---|---|
| the two VS Code extensions | `code --uninstall-extension <id>` |
| the `swift-lsp` Claude Code plugin | `claude plugin uninstall <id>` |
| iOS and watchOS simulator runtimes | `xcrun simctl runtime delete <id>` |
| Xcode | `xcodes uninstall <version>` |

[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) takes all four.

It stays silent on a machine that never ran the module, even one with Xcode
and all the rest: `uninstall.sh` calls every `remove.sh`, and Xcode is on many
Macs for other reasons. The proof that the module ran is `~/.swift-format`
still linked into it, since `remove` runs the hook before it takes the links.
