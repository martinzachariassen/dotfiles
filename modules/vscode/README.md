# vscode

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

VS Code, set up the same on every Mac from this repo instead of Settings Sync.

**Installs** VS Code, 44 extensions (about 3 GB), 2 fonts and 2 tools · **Links** 2 files · **By hand** turning
Settings Sync off · **Taste** all of it: theme, fonts and formatters

## What you get

| Part | What |
| --- | --- |
| `settings.json` | theme, fonts, git, formatting and one block per language, with comments on why |
| `keybindings.json` | [eight shortcuts](#shortcuts) for the terminal, tests and Claude Code |
| Extensions | below; [`data/vscode-extensions`](data/vscode-extensions) is the list |
| JetBrains Mono | the editor's font, and its Nerd Font build for the terminal |

| For | Extensions |
| --- | --- |
| Every project | Claude Code, Catppuccin theme and icons, EditorConfig, Error Lens, GitHub pull requests and Actions, YAML, TOML, XML, Markdown rules |
| Shell and `just` | Bash IDE, ShellCheck, Bats, Just |
| Web | Biome, ESLint, Prettier, Tailwind, Astro, Vitest, Playwright |
| Containers | Dockerfile and Compose |
| APIs | GraphQL, Protocol Buffers |
| Go | Go |
| Infrastructure | HashiCorp Terraform and HCL, Bicep |
| Java | Red Hat Java with debugger, tests, Maven and Gradle; Spring Boot |
| Kotlin | JetBrains' Kotlin server, [still an alpha](#kotlin) |
| Python | Python with debugger, tests and environments; Ruff, ty, Jupyter |
| Databases | PostgreSQL |
| Formatting on save with a command | Run on Save, for Kotlin |

Swift and SweetPad belong to [`ios`](../ios/README.md); only Swift's formatter is chosen
here.

## Set up

1. If VS Code has settings you want to keep, compare first; yours are moved to the
   backups, not merged:

   ```sh
   diff ~/Library/Application\ Support/Code/User/settings.json \
     "modules/vscode/home/Library/Application Support/Code/User/settings.json"
   ```

2. Quit VS Code, then `dot add vscode`.
3. Turn [Settings Sync](#settings-sync) off, if it is on.

## Using it

Change settings in VS Code as usual. The file is a link, so the change shows up in
`git diff`, and [committing it](../../docs/how-to.md#change-a-vs-code-setting) brings
it to your other Macs. What only one project needs goes in its
`.vscode/settings.json`.

### Shortcuts

All of them are `Ctrl+Cmd` and a letter, which VS Code leaves free on a Mac. If one does
nothing, another app has probably taken it for the whole Mac.

| Keys | Does |
| --- | --- |
| `Ctrl+Cmd+J` | to the terminal, and back to the editor |
| `Ctrl+Cmd+M` | the panel in full size, and back |
| `Ctrl+Cmd+T` | run the test at the cursor |
| `Ctrl+Cmd+R` | run the last tests again |
| `Ctrl+Cmd+A` | to Claude Code, with the selected lines, and back |
| `Ctrl+Cmd+Y` | review what Claude Code changed in this session |

### Formatting

A file is formatted on save only where the language has one style or the project has
chosen one. Elsewhere, use **Format Document** (`Shift+Option+F`).

| Language | On save | With |
| --- | --- | --- |
| Go | always | `golangci-lint`: the project's `.golangci.yml`, or plain `gofmt` |
| Terraform | always | `terraform fmt` |
| JavaScript, TypeScript, CSS | with a `biome.json` in the folder you opened | Biome |
| Kotlin | with an `.editorconfig` | `ktlint` |
| Astro, Bicep, HTML, Java, JSON, `just`, Markdown, Protocol Buffers, Python, SCSS, shell, Swift, TOML, XML, YAML | no | the language's extension |

`golangci-lint` and `ktlint` come from [`dev-cli`](../dev-cli/README.md). To turn it on
for one project, put this in its `.vscode/settings.json`:

```json
{ "[python]": { "editor.formatOnSave": true } }
```

### A project's own config

It wins over these settings: `.editorconfig`, `biome.json`, `eslint.config.js`,
`.prettierrc`, `ruff.toml`, `ty.toml`, `.golangci.yml`, `.shellcheckrc`,
`.markdownlint.json`, `taplo.toml`, `buf.yaml`, `.swift-format`, `tsconfig.json`,
`.graphqlrc` and `.vscode/settings.json`. Know this:

- **Trailing spaces and the last newline** are only tidied on save where an
  `.editorconfig` asks for it.
- **Biome** follows `.editorconfig` only with `"useEditorconfig": true` in `biome.json`.
- **`taplo.toml`** must be in the folder you opened.
- **TypeScript** is the version VS Code comes with. Set `js/ts.tsdk.path` for the
  project's own.
- **Not read by anything here:** `.tflint.hcl`, `.hadolint.yaml`, `.yamllint`,
  `.sqlfluff`, Checkstyle and Spotless. Run those in the terminal.

### ESLint and Prettier

Both stay quiet in a project without a config of their own. Biome is still the formatter
for JavaScript, TypeScript and CSS, so a Prettier project names Prettier in its
`.vscode/settings.json`:

```json
{
  "[javascript][javascriptreact][typescript][typescriptreact][css]": {
    "editor.defaultFormatter": "esbenp.prettier-vscode"
  }
}
```

### Kubernetes

A `.yaml` or `.yml` file below a folder called `k8s`, `kubernetes` or `manifests` is
checked as Kubernetes, custom resources such as Config Connector and Argo CD too. For
another folder, set `yaml.schemas` in the project. Helm templates show errors that are not
there, since `{{ }}` is not YAML; the Kubernetes extension below knows them.

### Google Cloud and Azure

Terraform completes and checks `google`, `google-beta`, `azurerm` and `azapi`, also before
`terraform init`. Bicep needs no `az`. Files are checked by name: `cloudbuild.yaml`,
`skaffold.yaml`, `cloud-run-v1.yaml`, `firebase.json`, `azure-pipelines.yml`, `host.json`,
`function.json` and `local.settings.json`, and an ARM template by its `$schema`. For a YAML
file with another name, put this on its first line:

```yaml
# yaml-language-server: $schema=https://...
```

### Questions VS Code asks

The settings answer the ones they can. These have no setting, so answer them once:

| Question | Answer |
| --- | --- |
| Pylance is disabled because the language server is "None" | **Don't show again**. "Switch to Default" turns ty off |
| Kotlin: language server setup | accept the licence |
| Sign in to GitHub | sign in, or it comes back |

VS Code does not offer the extensions a project recommends. Search for `@recommended` in
the Extensions view to see them. A new folder opens in Restricted Mode, where some
extensions do nothing: click **Manage** in the banner to trust it.

### Python in one project

The environment in the project's `.venv` is found by itself, also one `uv sync` made. For
tests in the Testing view, put this in the project's `.vscode/settings.json`:

```json
{ "python.testing.pytestEnabled": true }
```

A project that needs Pylance, as a large Django one may, can use it instead of ty:

```json
{
  "python.languageServer": "Pylance",
  "ty.disableLanguageServices": true,
  "ty.diagnosticMode": "off"
}
```

### Kotlin

Read and write Kotlin here: completion, go to definition and running tests work. Java and
Kotlin find each other's classes in a Gradle project. These do not work:

- **Debugging.** JetBrains took it out of the free extension, and no setting brings it
  back. Run a test, or log, instead.
- **Java files that use Kotlin classes, with Maven.** They show errors that are not
  there: Red Hat's Java extension reads Kotlin only through Gradle.
- **Spring Boot** help is for Java and `application.yml`, not for `.kt` files.
- **`build.gradle.kts`** gets colours and keywords, not completion.

JetBrains' paid extension, `JetBrains.intellij-server`, says it does the first three. It
replaces both the Kotlin extension and Red Hat's Java.

### Extensions for one project

These are useful in some projects and noise in the rest, so no list here has them.
Name them in the project's `.vscode/extensions.json`, and they are listed under
`@recommended` in the Extensions view:

```json
{ "recommendations": ["unifiedjs.vscode-mdx"] }
```

| For | Id |
| --- | --- |
| MDX: colours, no completion when tried | `unifiedjs.vscode-mdx` |
| Helm templates and Kubernetes clusters | `ms-kubernetes-tools.vscode-kubernetes-tools` |
| Azure Pipelines templates | `ms-azure-devops.azure-pipelines` |
| Vue, Svelte, Rust, Prisma | `vue.volar`, `svelte.svelte-vscode`, `rust-lang.rust-analyzer`, `prisma.prisma` |
| SonarQube | `sonarsource.sonarlint-vscode` |

One you install this way shows up as `unlisted` in `dot doctor`. That is information,
not a warning.

## Settings

```toml
[settings.vscode]
sync_check = true
```

| Key | Default | Notes |
| --- | --- | --- |
| `sync_check` | `true` | `false` stops doctor from warning about Settings Sync. Anything but `true` counts as `false` |

## Files

| File | In `$HOME` |
| --- | --- |
| `home/.../User/settings.json` | `~/Library/Application Support/Code/User/settings.json` |
| `home/.../User/keybindings.json` | `~/Library/Application Support/Code/User/keybindings.json` |
| `data/vscode-extensions` | not linked; read by all three hooks |

## What doctor checks

- **Every extension in the list is installed.** Doctor reads VS Code's own list and
  never starts VS Code.
- **What is installed that no module lists**, as information. An extension that a
  listed one brings along is not named, nor one from a module you have turned off.
- **Settings Sync is off.**

What each message means is in
[troubleshooting](../../docs/troubleshooting.md#vscode).

## Removing it

`dot remove vscode` takes the links away, and VS Code starts with its defaults. The
extensions stay, and the command to remove one is printed. Your old
files are [in the backups](../../docs/how-to.md#get-back-a-file-that-apply-moved-to-backups).
[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) takes the rest of
VS Code's data.

## Details

### Settings Sync

Sync writes to the same file, through the link, so what another Mac synced would land
in this repo. Turn it off: gear > **Settings Sync is On** > **Turn Off**. The box there
also deletes the copy in the cloud. Leave it unticked until every Mac you have uses this
module.

VS Code has no setting that keeps Sync off, so doctor reads the answer from
`state.vscdb`, VS Code's own database: one row, read-only. A VS Code update could rename
that row, and it would then read as off.

### Choosing extensions

- **One module lists an extension.** `ios` has its own two, so a Mac without it does not
  get them.
- **No packs.** The Java pack is left out and its members are listed, so the list says
  what is installed. The Python extension is one too, and brings Pylance along. It is
  installed but not used: ty does its work.
- **ShellCheck and Bash IDE are both here** because only the first one reads `.bats`.
- **Error Lens' repo was archived in December 2026.** It works, and nothing in VS Code
  replaces it yet. Look again when it breaks.
- **A dropped line uninstalls nothing.** The extension becomes `unlisted`; remove it with
  `code --uninstall-extension <id>`.

### Settings that look odd

- **`java.gradle.buildServer.enabled` is off** so that Java files see Kotlin classes. The
  price is a Gradle build each time you save a Kotlin file. In a large project where that
  is slow, set it to `on` in the project.
- **`evenBetterToml.schema.associations`** names each TOML file, because the extension
  cannot read SchemaStore's list (seen in December 2026). Any other TOML file is only checked
  for syntax, unless its first line is `#:schema https://...`.
- **`golangci-lint-v2` is a bare name**, not mise's shim like the two beside it. The Go
  extension takes the shim for an old build and compiles `golangci-lint` again at every
  start. So the problems shown when you save come from the global version, also in a
  project that pins its own.
- **A Go file that does not format on save** usually means `golangci-lint` rejected the
  project's config. The extension says nothing; `golangci-lint fmt` in the terminal does.
- **`claudeCode.newLook`** is there because Claude Code writes it where it is missing,
  which would be a change in this repo.
- **Extensions update after 72 hours**, so a hijacked release has time to be pulled. A
  first install gets the newest one.

### What is not here

- `mcp.json` can hold tokens, and this repo is public.
- `~/.vscode/argv.json` holds an id made for one Mac.
- `globalStorage` and `workspaceStorage` are VS Code's own state.

### Paths in the settings

`~` and `$HOME` instead of a user name, so the file works on any Mac. Not every
extension expands them; check before you add one.
