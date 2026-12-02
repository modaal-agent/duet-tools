# Changelog

## 0.40.1 — 2026-12-02

### Added — `doctor` checks `main`, `module` and `flavor` on target rows at `schema` 2

In a `.modaal/project.json` with `"schema": "modaal.project/2.<minor>"`:

- a target's `main` is `true` when present, and at most one of an app's
  targets of one platform carries it;
- a `main` iOS or watchOS target is one the app's `xcodegen.yml` declares
  (a variant's base app's spec at `layout` 2, the spec under
  `settings.ios.xcodegenRoot`, else `src-ios/App`, at `layout` 1);
- an Android target's `module`, when present, is a Gradle project path the
  settings file includes: `settings.gradle.kts` or `settings.gradle` at the
  repository root at `layout` 2, under `src-kmp/` or else `src-android/` at
  `layout` 1. `include(":a")`, `include(":a", ":b")` and `include ':a'` are
  read, and `app` and `:app` name one project;
- `module` is a non-empty string, and `flavor` is a non-empty string on an
  Android target only.

A spec or settings file that is absent, or that this reader cannot follow
(no block-style `targets:`, no `include`), gives no finding. An app whose
template is another toolchain's gets the key rows and no row that reads its
files.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.40.1: no generated file, fixture or other committed output changes. What a
tree can meet:

- `doctor` reports two `main` targets of one platform in one app, a `main`
  value other than `true`, a `main` iOS or watchOS target its spec does not
  declare, an Android target's `module` the settings file does not include,
  and a `flavor` on a target of another platform. Correct the declaration,
  or the spec or settings file it disagrees with.

## 0.40.0 — 2026-12-01

### Added — `doctor` reads `.modaal/project.json` at `schema` 2

A file with `"schema": "modaal.project/2.<minor>"` is checked by its own
rows:

- `layout` is 1 or 2, and `apps` is a non-empty object at both layouts,
  with one app at `layout` 1;
- each app's `targets` lists its targets, and a target carries no template
  of its own: it has its app's `template`, a variant's base app's;
- a layout-2 app declares its `name`, and a variant declares no `template`;
- a target is listed under one app;
- the platform rows, the manifest's shape rows, the iOS spec rows and the
  per-app parts rows of a registry of mixed shapes run as they do in a file
  without `schema`, with each target's template taken from its app;
- an app carrying `migration` holds its targets out of the shape rows and
  the platform rows: the target its graft added has the destination's
  shape before the app's template moves;
- a layout-1 app's iOS spec is under its `settings.ios.xcodegenRoot`, else
  `src-ios/App`;
- no app needs `kotlinPackage`.

A `schema` of another major version, or of another form, is a finding. A
file without `schema` keeps the rows of 0.39.0, and `doctor --json` counts
the targets listed under the apps in `targetsChecked`.

### Added — `doctor` leaves another toolchain's apps alone

A template outside the `duet-` namespace belongs to another toolchain. An
app or a target that names one gets no finding for its name and no shape,
platform or iOS spec row. A `duet-` name this toolchain does not model is
still a finding. In a file without `schema`, such an app still needs
exactly one of `kotlinPackage` and `variantOf` at `layout: 2`.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.40.0: no generated file, fixture or other committed output changes. What a
tree can meet:

- Move the pin to 0.40.0 before `.modaal/project.json` takes `"schema":
  "modaal.project/2.<minor>"`. An older `doctor` reads such a file by the
  rows of a file without `schema`: at `layout: 2` it reports every app
  without `kotlinPackage`, and it checks no target.
- `doctor` refuses a `schema` other than `modaal.project/2.<minor>`, and at
  `schema` 2 the shapes listed above. Correct the declaration.

## 0.39.0 — 2026-11-30

### Changed — each row's Kotlin core follows from its module's place

The module-name mirror pin reads a row's Kotlin core from where its module
is: `subtrees/<name>/core` is a multiplatform module (sources in
`src/commonMain`) and `subtrees/<name>/android/logic` a plain JVM module
(sources in `src/main`), whatever `kotlinCore:` says. `kotlinCore:` decides
the places that name no core, `subtrees/<name>/logic` and `feature-<name>`.
One manifest therefore holds a multiplatform row, a JVM row, and the Swift
twin of either. The two findings that tied `subtrees/<name>/core` to the
absence of `kotlinCore: jvm` and `subtrees/<name>/android/logic` to its
presence are gone. A `subtrees/<name>/core` path outside a multiplatform
source set is a finding ("is a multiplatform module, but the path is in
src/main/"), and a plain JVM module's source-set findings name their reason:
the `android/logic` place or the key.

### Changed — an unscoped `record` runs each row's writer

A row's `scenario:` is the writer of its fixtures. An unscoped `record` runs
the Swift package roots of the rows whose scenario is Swift, and one Gradle
launch with the lane tasks of the rows whose scenario is Kotlin or which have
no Swift package. A dual row whose Kotlin scenario writes keeps its Swift
package out of the Swift leg, so it records once, and the unscoped pass no
longer refuses it. Two states are refused before any fixture is touched:

- such a row in a Swift package that a Swift-scenario row shares, whose run
  would also run the row's own Swift scenario ("dual-writer feature(s) in
  the manifest: …");
- a chain recorded only from a Swift package the Swift leg skips ("chain
  '<name>' records only from the Swift package of a feature whose fixtures
  its Kotlin scenario writes …").

### Added — `doctor` models `duet-kotlin-android`, and checks apps of mixed shapes per app

`duet-kotlin-android` is a modeled template (a Kotlin lane, an Android target
only) and `kotlin` a modeled `duet.flavor`. An iOS or watchOS target with
`duet-kotlin-android` is a finding.

At `layout: 2` an app may name its `template` in the `apps` registry: an
unmodeled or non-string value is a finding, and so is a target whose template
differs from its app's. A registry whose apps differ in shape — some with a
Kotlin lane, some Swift-only — is checked per app in place of the two
template-shape rows: a `duet-kmp` app has `apps/<id>/core/build.gradle.kts`,
the other templates' apps have none unless they carry `migration`, and a
`duet-kotlin-android` or `duet-twins` app has
`apps/<id>/android/build.gradle.kts`.

### Changed — `protocol-run` with no `--platform` runs both runners when the repo has both

With no `--platform` and no `--runner`, a repo whose Swift runner package
(`replayRunner:`) and Kotlin runner project (`kotlinReplayRunner:`, else
`:replay-runner`) are both on disk runs both runners, each against the
features and chains of its side, as `--platform both` does.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.39.0: no generated file, fixture or other committed output changes. What a
tree can meet:

- `lint` refuses a `kotlin:` path at `subtrees/<name>/core` outside a
  multiplatform source set. Move the module's sources to `src/commonMain`,
  or the module to `subtrees/<name>/android/logic` for a plain JVM core.
- `doctor` refuses, at `layout: 2`, an app `template` it does not model and
  a target whose template differs from its app's; in a registry of mixed
  shapes, an app whose parts on disk differ from its template's. Correct
  the declaration, or the app's parts.
- `protocol-run` with no flags, in a repo with both runners, also builds and
  drives the Kotlin runner. Pass `--platform swift` or `--platform kotlin`
  to drive one runner, checked against its side's features.

## 0.38.1 — 2026-11-27

### Fixed — the host lane and `materialize --clean` in a Gradle build at the repository root

In 0.38.0, a tree whose Gradle build is at the repository root has its
`.build/` directory inside the Gradle root: SwiftPM checks out package
dependencies there, and `mocks` checks out the family's sources there,
Kotlin test sources included. The walk that finds the module hosting a
chain's replay read those checkouts, added a task such as
`:.build:duet-sources:duet:kotlin:kernel-test:test` that the build does not
define, and the host lane failed. `materialize --clean` deleted
`Materialized_*` files inside the checkouts. Both walks now skip build
products, tool state and dependency checkouts (`.build`, `build`, `.gradle`,
`.kotlin`, `checkouts`, `.git` and the other directories every inventory
walk skips).

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.38.1: no generated file, fixture or other committed output changes, and
no command gains a refusal.

## 0.38.0 — 2026-11-27

### Added — a Gradle build at the repository root

The Gradle root of a manifest is the nearest ancestor of its first
`kotlin:` path that holds `settings.gradle.kts` or `settings.gradle`, the
repository itself included; without one it is the path's first component, as
before. Every feature's module path, Gradle project and test task are taken
relative to it, so `subtrees/<name>/core/src/commonMain/…` in a build at the
repository root is the project `:subtrees:<name>:core` with the task
`:subtrees:<name>:core:jvmTest`. The Kotlin lanes run Gradle there, and the
host lane's walk over `project(…)` edges and `scope`'s routing read the same
root. A tree whose build is in `src-kmp/` or `src-android/` resolves as
before.

### Added — feature directories with one folder per part

The module-name mirror pin accepts three more shapes, for a feature whose
directory holds a folder per part:

- a Kotlin module at `subtrees/<name>/core`: the multiplatform logic. It is
  refused under `kotlinCore: jvm`, naming `subtrees/<name>/android/logic`;
- a Kotlin module at `subtrees/<name>/android/logic`: a JVM core, under
  `kotlinCore: jvm` only;
- a Swift package at `subtrees/<name>/ios/<X>Feature/Sources/<X>Feature/`.

A single-source module must be `subtrees/<name>/logic` or
`subtrees/<name>/core`. A dual feature with either half in the new shapes has
both halves under one `subtrees/<name>/`; a Swift half under `Subtrees/` and
a Kotlin half under `subtrees/` stay valid, as do `feature-<name>` and
`Subtrees/<Name>/<X>Feature/`. `contracts/manifest.md` lists the shapes.

### Added — `kotlinReplayRunner:` names the Kotlin replay runner's project

An optional top-level scalar: the Gradle project of the Kotlin replay
runner, such as `:tools:replay-runner`. `protocol-run` builds
`<project>:installDist` and runs `<project dir>/build/install/<leaf>/bin/<leaf>`.
Absent means `:replay-runner`. A value that is not a Gradle project path is
an error. The key rides the `duet lint --json` plan, and the
unknown-top-level-key error lists it.

### Added — `doctor` reads `"layout": 2` in `.modaal/project.json`

A declaration file with `"layout": 2` keeps an `apps` registry, and
`doctor`'s `[declarations]` row checks it:

- each app has exactly one of `kotlinPackage` and `variantOf`;
- `variantOf` names an app of the registry that is no variant itself;
- each target with a `template` names a registry app in `app`, and `pair` on
  it is a finding;
- an app's targets, its variants' included, agree on `template`;
- an iOS target's spec is `apps/<app>/ios/xcodegen.yml`, a variant's at its
  base app's, in place of `xcodegen_root`'s.

A `layout` other than 1 or 2, or one that is not an integer, is a finding. A
file without `layout` is checked as before.

### Added — token values per app: the resolver's `app` modifier

`duet design-tokens` reads a second modifier, `app`, with one context per
app and a `default`. Each context is generated alone; the vocabularies stay
one, and the colour values become one table per group of apps with equal
colours:

- `TokenApp.swift` and `TokenApp.kt` declare one case per context and
  `TokenApp.current`, which the application sets from its app id;
- while two apps' colours differ, the Swift palette's `colorSet(for:)` and
  the Kotlin palette's `color(token)` switch over `TokenApp.current`; while
  every app has the default app's colours the palettes are the ones a
  resolver without the modifier generates;
- `tokens.css` appends each differing app's colours under
  `[data-app="<id>"]`, per appearance, and `tokens.json` gives each colour an
  app changes an `apps` member.

A context that changes anything but colour values is refused, naming the
app and the token. A context name must be lower-case letters and digits that
compile as a Swift case and a Kotlin entry. A top-level token group named
`primitive` is read for aliases and generates no vocabulary case: it holds
the values an app overrides, once per appearance, which the colour files
alias. `contracts/design-tokens.md` ("Values per app") gives the layout.

### Changed — diagnostics

- The mirror-pin error names the third accepted Kotlin shape:
  ``(want `feature-<name>`, `subtrees/<name>/logic` or `subtrees/<name>/core`)``,
  `subtrees/<name>/android/logic` under `kotlinCore: jvm`.
- The geometry error reads ``swift IS under a subtree but kotlin is NOT under
  subtrees/<name>/``.
- `protocol-run`'s missing-runner error names the project's directory:
  ``no `tools/replay-runner` Gradle module at <path>``. With no
  `kotlinReplayRunner:` it reads as before, ``no `replay-runner` Gradle
  module at <path>``.
- An unknown resolver modifier's error lists both modifiers, `appearance`
  and `app`.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.38.0 when its Gradle build is in a subdirectory (`src-kmp/`, `src-android/`)
and its token files have no top-level group named `primitive`: no generated
file, fixture or other committed output changes, and no command gains a
refusal on it.

- **A token file with a top-level `primitive` group** generates no
  vocabulary case for it from 0.38.0. Run `tools/duet design-tokens`; if code
  names one of those cases, rename the group in the token files and in every
  alias that names it, then regenerate.

A tree that takes one of the new shapes writes:

- **The Gradle build at the repository root:** `settings.gradle.kts`,
  `gradlew` and `gradle/` at the root; every `kotlin:` and Kotlin `scenario:`
  path from the module (`subtrees/<name>/core/src/…`); every Gradle call in
  its own scripts and workflows from the root.
- **The Kotlin replay runner at another project:**
  `kotlinReplayRunner: :tools:replay-runner` (its project path) in
  `parity/manifest.yaml`.
- **Feature directories with one folder per part:** each module at
  `subtrees/<name>/core`, `subtrees/<name>/android/logic` or
  `subtrees/<name>/ios/<X>Feature`, and the manifest's paths with it; both
  halves of a twins feature under one `subtrees/<name>/`.
- **`"layout": 2`:** the `apps` registry in `.modaal/project.json`, `app` on
  each templated target in place of `pair`, and each app's spec at
  `apps/<app>/ios/xcodegen.yml`.
- **Token values per app:** a `primitive` group the colour files alias, a set
  holding it first in `resolutionOrder`, then the `app` modifier with one
  context per app and its `default`, then `appearance`; a line in each
  application target that sets `TokenApp.current` from the app's id before
  the first view draws or the first composition; then `tools/duet
  design-tokens`, and commit `TokenApp.swift` and `TokenApp.kt` with the
  regenerated palettes.

## 0.37.0 — 2026-11-07

### Added — `duet pins` checks a tree's family pins

`duet pins [<path>] [--latest] [--json]` lists every Duet family pin the
tree declares, one row per pin with its version, its kind and the file and
line it is read from:

- each `.package(url: …/modaal-agent/duet…)` of every `Package.swift`,
  read whole when the call spans several lines;
- each package of every `project.yml` and `xcodegen.yml` whose `url:` names
  a family repository, with the version key beside the url;
- the `duet`, `duetServices` and `mocksProcessor` keys of every
  `libs.versions.toml`;
- `parity/duet-tools.ref` and the manifest's `mocks: bundle:`.

`.build`, `.duet-family`, `DerivedData`, `checkouts`, `build`, `.gradle`,
`.git` and `node_modules` are not read. The run exits 1 and prints a `✗`
line for each pin that is not one exact version (`from:`, a range, a
branch, a revision, or an XcodeGen package with no version key) and for
each package pinned at two versions, and prints `duet pins: OK` otherwise.

`--latest` adds the network reads: the run exits 1 when the duet tag that
the tree's duet-services or duet-migration release pins differs from the
tree's duet pin, or when a read fails, and lists the newest release of duet,
duet-tools, duet-services, duet-macros and duet-migration (each pinner with
the duet tag it pins), of the swift-sourcery-templates bundle (`templates-`
tags) and of `dev.modaal:mocks-processor` on the family's Maven host. It
needs `github.com`, `raw.githubusercontent.com` and `modaal-agent.github.io`.

Like `version` and `assert-replayed`, the verb runs outside a parity repo:
the root is the directory holding `parity/fixtures` above `<path>` (default:
the working directory), else `<path>`.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.37.0: no generated file, fixture or other committed output changes, and
no command gains a refusal. A workflow that checks the tree's pins with its
own script can run `tools/duet pins` instead.

## 0.36.0 — 2026-11-07

### Changed — `doctor` checks the declaration layer only in a repo that keeps one

A repo without `.modaal/project.json` declares no targets, and `doctor`'s
`[declarations]` row reports nothing for it: the run prints
`duet doctor: PASS — no .modaal/project.json, no target declarations to
check, <n> Swift source file(s) scanned` when the `[workers]` row finds
nothing either, and exits 0. In a repo that keeps the file, every
declaration check runs as before. The `[workers]` row runs in every repo.
`doctor --json` carries `"declarations": "absent"` or `"present"`.

### Fixed — `duet help` names every tool `duet mcp` serves

The `duet mcp` entry of the usage text names all nine tools, `duet_lint`
and `duet_lanes` included.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.36.0: no generated file, fixture or other committed output changes, and
no command gains a refusal. A workflow that runs `doctor` on a repo without
`.modaal/project.json` passes where it exited 1.

## 0.35.1 — 2026-10-27

### Fixed — lane logs are created in a sandbox that refuses the user's temporary directory

In 0.35.0, a run inside a sandbox that allows writes under `$TMPDIR` and
refuses them in the user's temporary directory still exited 1 before the
lane ran, with `The file "duet-<lane>-<pid>.log" doesn't exist`. The CLI
created each log with `FileManager.createFile`, which writes atomically,
and Foundation stages an atomic write in the user's temporary directory
whatever directory the file is in. `verify`, `record`, the host lane,
`mutate`, `protocol-run`'s runner build and `mocks` now create each log with
a plain write, under `$TMPDIR` as before. `materialize` writes the test file
it generates with a plain write too.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.35.1: no generated file, fixture or other committed output changes, and
no command gains a refusal.

## 0.35.0 — 2026-10-26

### Changed — lane logs and scratch files go under `$TMPDIR`

`verify`, `record`, the host lane and `mutate` write each lane's log
(`duet-<lane>-<pid>.log`, the path a failing run prints) under `$TMPDIR`
when the variable is set and not empty, and under the user's temporary
directory otherwise. So does `mocks`, for the file that holds
`swift package describe`'s stderr. On macOS that temporary directory is
the per-user folder whatever `$TMPDIR` says, so a run inside a sandbox
that allows writes only under `$TMPDIR` could not create its log and
exited 1 before the lane ran.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.35.0: no generated file, fixture or other committed output changes, and
no command gains a refusal.

## 0.34.0 — 2026-10-20

### Added — `doctor` models the `duet-twins` template and the `twins` flavor

`duet doctor` accepts `duet-twins` as a target or repo template and
`duet.flavor: twins`. A twins repo carries a Swift twin the iPhone app runs
and a Kotlin twin the Android app runs, each feature declaring both `swift:`
and `kotlin:`. The template is Kotlin-shaped and Android-capable: a manifest
deriving both lanes holds its shape rows, as does one deriving the Kotlin
lane alone, and a Swift-only manifest is a finding. The pair rule is
unchanged, and the flavor finding lists `swift`, `kmp` and `twins`.

### Added — the `kotlinCore: jvm | multiplatform` manifest key

An optional top-level scalar stating how the repo builds its Kotlin modules.
Absent means `multiplatform`, the rules every manifest had before the key.
Under `kotlinCore: jvm` every Kotlin module is a plain JVM module, with
sources in `src/main` and tests in `src/test`:

- a feature with no `swift:` twin may live in `src/main`, under
  `subtrees/<name>/logic` or `feature-<name>`;
- a `kotlin:`-only path in another source set is an error asking for
  `src/main`;
- a multiplatform source set (`commonMain`, `commonTest`, `jvmMain`,
  `jvmTest`) in a `kotlin:` path or a `.kt` `scenario:` path is an error
  naming the path.

Any other value is an error. The key rides the `duet lint --json` plan beside
`replayRunner`, and the unknown-top-level-key error lists it.
`contracts/manifest.md` states the rules.

### Added — `protocol-run --platform swift|kotlin|both`

`--platform` takes `swift`, `kotlin` or `both`. `both` builds and drives the
Swift runner, then the Kotlin runner, and fails if either fails. With
`--platform`, each runner is checked against the features that declare its
side and the chains whose participants all declare it, the rule `verify`'s
coverage gate follows; the features and chains a runner is not sent are
listed in its block (`notSent` in `--json`). Without `--platform` the runner
choice and the checks are unchanged. The text output names each runner's
side (`protocol-run [swift]: …`) and tags each failure line; `--json` adds
`platform` and `runners`. The MCP tool's `platform` enum gains `both`.

### Changed — `record --platform` must name the language of the feature's scenario

`duet record --feature X --platform P`, with or without `--check`, is refused
when `P` is not the language of X's `scenario:` (`.kt` is Kotlin, `.swift` is
Swift), before any sum-coder regeneration or fixture delete. The refusal
names the scenario and the command to run. In 0.33.0, `--platform kotlin` on
a row whose Swift scenario writes the fixtures deleted the committed
fixtures and exited 0 with them gone.

A Kotlin record whose scope derives no Kotlin lane task (a row with no
`kotlin:` path, or `kotlin: pending`) is refused before the pre-delete; its
message names `--platform kotlin` only when it was passed. Every other exit
between the pre-delete and the lanes' results writes the deleted fixtures
back, so a run that records nothing leaves `parity/fixtures` byte-identical.

### Changed — declaration parity compares Kotlin cases by `@SerialName`

`duet lint`, and `verify`'s meta-gate, compare Action and EffectPayload cases
by wire name: the Swift case name against a Kotlin case's `@SerialName`, or,
for a case without one, its PascalCase class name folded to camelCase. The
annotation counts only in the case's own annotation run (the annotations,
modifiers, KDoc and line comments directly before its `data object` or
`data class`); a `@SerialName` on a parameter or a property of the previous
case does not carry over. A `data class` named inside such a comment is not
counted as a case.

### Changed — help, contract and refusal text

- `verify`'s help and the README name the Kotlin lane's tasks:
  `:<module>:test` for a `src/main` module, `:<module>:jvmTest` for a
  `commonMain` one.
- The contract and the `lint`, `record` and `doctor` text describe a row
  declaring both `swift:` and `kotlin:` as a crossing's coexistence window
  or a permanent twins row.
- The dual-writer refusal names its two ways out: point `scenario:` at the
  Swift twin's scenario, or record scoped with `--feature` or `--chain`.
- The MCP tool's `record` schema states the default platform as the CLI
  derives it.
- The README's current-release line and install example name 0.34.0.

### Adopting

**No change to the tree is required** to move `parity/duet-tools.ref` to
0.34.0: no generated file, fixture or other committed output changes.

**New refusals and errors, each with its fix:**

- `record --feature X --platform P` with `P` other than the language of X's
  `scenario:` exits 1. Drop `--platform`, which follows the scenario, or pass
  the scenario's language. To check the recordings on the other side, run
  `duet verify --feature X --kotlin-only` or `--swift-only`.
- `protocol-run --platform` with a value other than `swift`, `kotlin` or
  `both`, or `--platform both` with `--runner`, exits 2; 0.33.0 ran the
  default runner for any other value. Pass one of the three values, or drop
  the flag.
- `lint` compares a Kotlin case that has a `@SerialName` by that name. A
  Swift case named after the Kotlin class rather than its serial name is now
  a declaration-parity violation. Rename the Swift case to the serial name,
  the name both sides' coders write.
- A manifest that declares `kotlinCore:` is checked by the rules above, and
  a value other than `jvm` or `multiplatform` is a lint error.

**Optional:** a twins repo whose Kotlin modules are plain JVM modules
declares `kotlinCore: jvm`; its `.modaal/project.json` may name the
`duet-twins` template and the `twins` flavor.

## 0.33.0 — 2026-10-14

### Added — `tokens.json` names each text style's Dynamic Type style

Each font entry of the web target's `tokens.json` carries `textStyle`, the
`UIFont.TextStyle` its token names (`$extensions["dev.modaal.duet"].textStyle`
at config version 2, `swift: { textStyle: … }` at version 1). A token that
names none, as in a config without a `swift:` target, has no `textStyle` key.
A tool that draws a token at another Dynamic Type size reads the style from
`tokens.json`, as it reads every other value there. The contract's section
"The web target" states the field.

### Adopting

**Regenerate the token targets** with `duet design-tokens` in the commit that
moves `parity/duet-tools.ref` to 0.33.0: `tokens.json` gains `textStyle` on
every font entry whose token names one, so `duet design-tokens --check` fails
until it is regenerated.

## 0.32.0 — 2026-10-09

### Added — a comment on a fractional size or line height

A text style whose size, or whose line height its lines step at, is not a
whole number gets a comment above its entry in the Swift and Kotlin value
tables and above its rule in `tokens.css`, after the token's own `note`. The
line height is the declared one, or the face's where the declared one is
under it and the face's is fractional. The comment states, in the target's
unit, how each renderer draws the value: WebKit lays each line box out at a
whole CSS px, rounding down, and Compose rounds each line up to whole device
pixels, so a block of `n` lines differs from `n × lineHeight` by up to the
fraction times `n` px in WebKit and up to `n` device px in Compose. A value
whole at the hundredth the targets write gets none, so `11 × 1.181818` (13.00)
gets none. Nothing is refused and the run prints nothing new. The contract's
section "Line heights" states the rule.

### Added — `tokens.css` declares a class per appearance

`.appearance-light` and `.appearance-dark` redefine every colour and gradient
that differs by appearance at that appearance's value, with its
`color-scheme`. A page fixed to one appearance — a splash screen drawn dark in
both — sets the class on its `<body>` and keeps reading the same custom
properties; the class holds under either `prefers-color-scheme`.

### Added — the Swift vocabularies are `CaseIterable`

`SemanticColor`, `SemanticFont` and `SemanticGradient` conform to
`CaseIterable`, so a test or a debug surface iterates a vocabulary with
`allCases` instead of listing its cases.

### Adopting

**Regenerate the token targets** with `duet design-tokens` in the commit that
moves `parity/duet-tools.ref` to 0.32.0: the Swift vocabularies and
`tokens.css` change for every config, and the value tables for one with a
fractional size or line height, so `duet design-tokens --check` fails until
they are regenerated.

## 0.31.0 — 2026-10-08

### Changed — the app targets carry each line height as declared

The Swift, Kotlin and `tokens.json` targets write a text style's line height
as the source declares it, and the run no longer names a style whose line
height is under its face's. `tokens.css` keeps writing `max(lineHeight,
faceHeight)`, rounded up to 0.01 and measured as in 0.30.0, and its rule
gains a comment naming the declared value where the two differ.

The apps' theming code reads the face's line height from the font at run
time and draws each line at the larger of the two; a browser draws a
`line-height` under the face's as given, so only the web target writes the
face's value. The contract's section "Line heights" states what each target
writes and the box the apps' theming code draws.

A source whose line heights are all at least their faces' generates the same
files as 0.30.0. A family whose first face is in no font file and is not a
system face is still named; its notice says that `tokens.css` writes its
styles' line heights as declared.

### Adopting

**The app's theming code draws `max(lineHeight, faceHeight)`** before
`parity/duet-tools.ref` moves to 0.31.0 (contract, "Line heights"). With a
declared line height under the face's, code that draws the generated line
height as given overlaps the lines of a multi-line text on Compose and UIKit;
SwiftUI's leading, which cannot go below zero, draws the same either way.

## 0.30.0 — 2026-10-06

### Changed — a text style's line height is at least its face's

Every target is written `max(lineHeight, faceHeight)` as a text style's line
height, rounded up to 0.01, and the run names each style it raised with both
values; `--json` lists the same lines under `notices`. The source keeps its
value. `faceHeight` is the face's own line height:

- the `hhea` ascender − descender + line gap of the family's font file for
  the style's weight, for a family with `files`;
- 1.1934 em for a family whose stack starts with a system face, and for the
  version-1 families.

A family whose first face is in no font file and is not a system face is
written as declared, and the run names it.

No platform draws a line shorter than its face, so before this a style with
a line height under its face's laid out at the line height on the web and at
the face's height in the apps. A source whose line heights are all at least
their faces' generates the same files as 0.29.0.

The contract's new section "Line heights" states the box every target draws:
each line the style's line height, the face centred in it.

## 0.29.0 — 2026-10-05

### Changed — the rules a token follows, enforced with a fix

`contracts/design-tokens.md` states eight rules, R1–R8, for what generates
code that compiles, and `duet design-tokens` refuses every token that breaks
one. A refusal names the token's file, type and path, the rule and a fix
(`rename it 'onLight'`, `rename it 's4'`). Every refusal in the sources is
reported in one run, and nothing is generated while one stands; before, the
run stopped at the first.

- **Fixed: keys that generated code that does not compile.** A version-2
  source checked only the scale keys. A colour, text-style, gradient or
  family key that was not lowerCamelCase (`on-light`), started with a capital
  (`Primary`), was a Swift or Kotlin keyword (`default`), or repeated another
  token's key in the same vocabulary under a different group generated
  Swift or Kotlin that failed to compile, and the run exited 0. They are
  refused (R1–R3). A key that starts with a capital letter, which generated
  a capitalised case before, is refused with its lowerCamelCase form.
- **Reserved names (R2).** 64 keys that do not compile as a generated name
  are refused in every vocabulary, version 1 included; the contract lists
  them.
- **The scales (R4).** A token of any type other than `dimension` under
  `spacing` or `radius` is refused with the dimension to write; before, a
  `number` there was skipped. The notice for a skipped token names its group.
- **Families (R7).** A run that adds or removes a font family prints the
  change the app's font resolvers need; `--json` lists it under `notices`.

### Added — `source`

`$extensions["dev.modaal.duet"].source`, on any token, names the design tool
and the name the token has there (`"Figma: Labels/Primary"`). `tokens.json`
copies it into the token's entry; no code target reads it.

## 0.28.0 — 2026-10-05

### Added — spacing and corner-radius scales

`duet design-tokens` reads `dimension` tokens in `px` under the top-level
`spacing` and `radius` groups of a version-2 source. Each scale generates
constants beside its names: `SemanticSpacing.swift` and `SemanticRadius.swift`
(`public static let <key>: CGFloat`, in points) and `SemanticSpacing.kt` and
`SemanticRadius.kt` (`const val <key>: Float`, in dp). The web target writes
`--spacing-<key>` and `--radius-<key>` on `:root` and lists the scales under
`spacing` and `radii` in `tokens.json`. A config without the scales
generates the same files as 0.27.0. A length that differs between the
appearances, a key that is not lowerCamelCase, a size in `rem` and an
extension key other than `note` are refused by name; a `dimension` token in
any other group is skipped with a notice. `--check` owns the four files and
reports one a config stops generating.

## 0.27.0 — 2026-10-04

### Added — the token source in the W3C Design Tokens format

`parity/design-tokens.yaml` version 2 names a resolver document in the Design
Tokens Community Group format, 2025.10 (`tokens: design-tokens.resolver.json`),
and keeps only the targets. `duet design-tokens` reads the resolver and the
token files it names: `color`, `fontFamily`, `typography` and `gradient`
tokens, aliases resolved per appearance, one modifier `appearance` with the
contexts `light` and `dark`. A colour or gradient whose values are equal in
both appearances generates one value. A value the targets cannot draw is
refused by name: a `hex` that disagrees with its components, a colour space
other than sRGB, a size in `rem`, a line height given as a dimension, a token
defined only for the dark appearance, an alias to a missing token, unevenly
spaced gradient stops, a misspelt key, a newer resolver version. Token types
no target has a vocabulary for are skipped with a notice.
`$extensions["dev.modaal.duet"]` carries `textStyle`, `axes`, `note` and a
family's `files`. contracts/design-tokens.md states both versions.

Version 1 is read as before.

### Added — `duet design-tokens migrate`

Rewrites a version-1 config as version 2: the resolver, one colour file per
appearance (each holding every colour), a type file and a gradient file under
`parity/design-tokens/`, and a config that keeps the targets. The generated
files after `duet design-tokens` differ from the version-1 ones in the line
naming their source only. It refuses a config already at version 2 and a
target file that exists.

### Added — the web target

`css: {output: <dir>}` writes `tokens.css` (one custom property per colour
and per gradient's stop list, light on `:root` and dark under
`prefers-color-scheme: dark`; one `.font-<name>` class per type token;
`--font-family-<family>` per family), `tokens.json` (every token with its CSS
name, its values per appearance, its metrics and prose), and a copy of each
font file a family's `files` names under `<dir>/fonts/`, declared with
`@font-face`. `--check` covers all of them; a file in `fonts/` the config no
longer names is reported as orphaned. At version 1, `css.families` sets a
family's stack.

### Added — app-declared font families on the Kotlin target

A config that declares a family other than `serif`, `sans` and `mono`
generates `SemanticFontFamily.kt`, `enum class SemanticFontFamily :
FontFamilyToken` with one entry per family, and the palette names its
entries. It compiles against a theming engine whose `FontFamilyToken` is an
interface. A config with the engine's three families generates the Kotlin it
generated before.

### Changed — `design-tokens` finds its repo by its config

`duet design-tokens` runs in a tree that has `parity/design-tokens.yaml` and
no `parity/fixtures/`, such as an app that generates its theme and keeps no
parity fixtures.

### Changed — `tokens.json` and the token files have one printer

Two-space indentation, keys in document order, an array of scalars on one
line, whole numbers without a fraction.

## 0.26.0 — 2026-09-17

### Changed — the host-lane check resolves a root whose `Package.resolved` is missing

Check 1 of the host-lane rule reads a Swift host-lane root's resolved set
from its `Package.resolved`. A root whose manifest tree declares a
`.package(url:` and has no lockfile is now resolved in place first —
`swift package resolve` in the root, output to a log file under the
temporary directory, one `host-lane: resolved …` line printed — and the
check then reads the file that wrote. A root whose tree declares only
`.package(path:` dependencies still passes without a lockfile and without a
resolve. A resolve that exits non-zero is a finding naming its exit code and
log; a resolve that writes no lockfile is a finding too.

A lockfile is a build product that any resolution of the root writes, and a
fresh checkout of a repository that does not commit them carries none, so
the earlier finding on that state ("declares remote dependencies but has no
committed Package.resolved — run `swift package resolve` there and commit the
lock") asked for a file the check can produce itself. Repositories that commit
their lockfiles are unaffected: a present file is read as before.

### Removed — `doctor`'s third row and the "tests that have never run" line

`duet doctor` no longer reports a Swift package outside the manifest that
declares a test target, names a remote dependency and has no
`Package.resolved`; `duet lanes` and `duet verify` no longer print the
"tests that have never run anywhere" line, and the `--json` reports drop the
`swiftPackagesWithUnrunTests` key under `uncovered` / `notCovered`. The row
read the lockfile's absence as "nothing has ever resolved this package as a
root". A lockfile is written by any resolution, kept or not, and a repository
that does not commit lockfiles has none on every checkout, so the absence
says nothing about whether the tests ran. The receipt for a package's tests
is the lane that runs them; `duet lanes` still lists every Swift package the
manifest does not claim under `uncovered.swiftPackages`.

## 0.25.0 — 2026-09-09

### Changed — `duet mocks --check` reads the row it is checking against

The check branch passes each generator row's `template:` and one `--args`
per `args:` entry to `mock-templates validate`, which the generate branch
already passes to `mock-templates generate`. The bundle's CLI rebuilds the
`template=… args=…` description from them and fails when it differs from the
one the file's fingerprint block records.

Those two keys are the generation inputs the block records and the check did
not cover. Everything else it verifies against the world — the recorded input
hashes against the files, the body hash against the body, the bundle tag
against the manifest's `bundle:` pin — while the config line was verified
against its own SHA-256 alone. A row whose `template:` or `args:` an author
edits without regenerating therefore validated green over a file that no
longer matched it.

A row now red under `--check` needs one `tools/duet mocks` run and a commit
of the result. A tree whose rows and files agree stays green.

### Changed — a `mocks:` row's list keys refuse an inline value

`sources:` and `args:` take their items one `- item` per line below the key,
which is the grammar `contracts/manifest.md` states. A value on the key's own
line is now a named error:

```
[mocks.counter_mocks] args: expected one '- item' per line below it or [],
got '[testable=Counter, import=Foundation]'
```

`[]` is excepted — it spells the empty list, as it does in the presentation
ledger.

`duet lint` reported `status: ok` for such a row and stored the line as a row
scalar, so the row's `args` were empty: the row declared two arguments to
anyone reading it and `duet mocks` generated with none, producing a body
missing every `import=` the author wrote.

### Changed — `mocks: bundle:` has a floor, and lint names it

A `mocks:` section declaring rows pins 0.7.0 or later, and a lower tag is a
lint error:

```
[mocks] bundle: 0.6.2 is below the 0.7.0 floor — `--check` passes each row's
template: and args: to the bundle's mock-templates validate, whose flags for
them arrive in 0.7.0
```

The floor is checked where the manifest is read, so it reports once with the
tag to raise. An unchecked one surfaces as `Unknown option '--template'` once
per row, part way through a run, under advice to regenerate — which does not
fix it.

### Adopting

**`mocks: bundle:` moves to 0.7.0 or later**, in the same commit as
`parity/duet-tools.ref`.

A manifest carrying the inline list form turns `duet lint` red. The fix is
one edit per row — the block form:

```yaml
      args:
        - testable=Counter
        - import=Foundation
```


## 0.24.0 — 2026-08-29

### Changed — the empty features block is a valid starting state

A `features:` block that exists and declares nothing is the shape a repo has
between its creation and its first feature. The meta-checks pass on it, and
the verbs whose subject is the declared feature set report the vacuous
result instead of failing to derive a lane:

- `duet lint`: `lockstep-lint: OK (0 feature(s), …)`, plus a note that the
  platform lanes engage with the first manifest entry.
- Unscoped `duet verify`: meta-checks pass, both lanes are skipped, and the
  run reports `0/0 fixture report(s) passed` with the same note — exit 0.
- Unscoped `duet record` / `duet record --check`: nothing to record /
  nothing to drift — exit 0.
- `duet doctor` reads the declaration layer, not the feature rows, and
  already passes on this shape — unchanged.

Two boundaries keep the pass from reclassifying damage as emptiness:

- Scoped invocations stay strict: `--feature <name>` on a manifest that
  does not declare `<name>` is still an error.
- Only the genuinely empty block passes. A `features:` section whose lines
  parse to nothing keeps `manifest.yaml: no features parsed`, and each
  unplaced line is named beside it
  (`manifest.yaml: unparseable features entry: '<line>'`). An absent
  `features:` section keeps the error too.

A workflow that holds its feature-keyed steps until the first manifest
entry keeps working unchanged; after this release the hold saves the
vacuous steps rather than avoiding a failure.


## 0.23.0 — 2026-08-28

### Changed — the unscoped Kotlin lane names its modules

`duet verify`'s unscoped Kotlin lane runs the manifest's own module tasks —
one `:<module>:jvmTest` or `:<module>:test` per feature, deduped — instead of
the unqualified `test` / `jvmTest` names it passed before. `Manifest` splits
the two derivations: `unscopedGradleTasks` is what a lane RUNS, and
`laneFamilyTasks` is the unqualified family a hand-written `./gradlew` line
needs to reach every declared module — what the lane-task shape lint holds a
repo's automation to, and what `duet lanes` now reports beside the module set.

Gradle expands an unqualified name in every project that has it, declared in
the manifest or not. On a tree carrying an Android application module, `test`
reaches `:app:testDebugUnitTest`, which cannot be configured without an SDK
location, so a lane whose job was replaying two feature fixtures ended in:

```
Could not determine the dependencies of task ':app:testDebugUnitTest'.
> SDK location not found. Define a valid SDK location with an ANDROID_HOME
  environment variable or by setting the sdk.dir path in your project's local
  properties file
```

0.22.0 removed that for a `--feature` run by deriving the scope's own task.
This is the unscoped half: on a mixed manifest, `duet verify` in a shell with
no `ANDROID_HOME` and no `local.properties` now passes where it failed for
every developer who had not exported the variable. A repo with a Kotlin lane
and no features yet derives no task at all and the lane is skipped — that
state picked bare `test` before, which is `:app`'s.

Coverage matches what the verb already claimed: `verify` prints every Gradle
module outside the manifest as its own boundary ("not covered by verify — run
these in your workflow"), and it now runs exactly that. Chain fixtures are
still replayed — an unscoped run adds the modules hosting each chain's tests,
discovered the way `record --chain` discovers them.

**Adopters:** a module whose suites this lane swept for you — a services,
telemetry or theming module — needs a step naming it in your own workflow
(`./gradlew :services:jvmTest`, one per module you gate). `duet lanes`
reports both task sets, and `verify`'s "not covered" line lists the modules
to name.

## 0.22.0 — 2026-08-28

### Changed — the declaration shape rows ask only where the manifest answers

`duet doctor`'s two `[declarations]` template-shape rows — "declares
'duet-kmp' but the parity manifest derives no Kotlin lane" and its mirror —
fire only where the manifest derives exactly ONE lane, and never for a target
the `migration` marker in `.modaal/project.json` names.

The rows compared each target's template against one repo-wide bit
(`androidDir != nil`), and two legitimate states contradict that bit. A repo
migrating feature by feature derives BOTH lanes for the whole window: the app
keeps its Swift template while crossed rows already declare `kotlin:` paths,
so the mirror row fired on every run — measured on a migrating tree as
`✗ [declarations] target 'X' declares 'duet-swift-ios' but the parity manifest
derives a Kotlin lane`, exit 1 on every push until the last feature crossed. A
repo with no features yet derives NEITHER lane, so both `duet-kmp` targets of
a day-0 Kotlin-shaped repo were findings — which is what the "declares
features" gate on adopter doctor steps was working around.

`Doctor.Geometry` gains `swiftShaped` beside `kotlinShaped`: a row asks its
question when the manifest derives the other lane and only that one. The
marker exemption is narrow — the targets named in `migration.targets` (the app
being migrated and the target grafted onto it); every other target is checked
as before.

### Changed — a scoped run's Kotlin lane is the scope's own, or none

`Manifest.gradleTasks(scope:)` derives a run's lane tasks: the feature's own
task when scoped, the manifest's set when not, and NO task for a scoped
feature that declares no `kotlin:` path — `verify` skips the Kotlin lane
there, the mirror of the Swift lane's existing skip for a feature with no
`swift:` twin.

That case fell back to the unscoped task set, so on a mixed tree
`duet verify --feature <a swift-only row>` ran every Kotlin module's suites:
the run could fail on another feature's suite, and the bare `test` task
matched `:app:testDebugUnitTest`, which exits with "SDK location not found"
unless `ANDROID_HOME` or `local.properties` is set — for a scope with no
Android surface at all.

`record --platform kotlin --feature <that row>` refuses with the feature named
instead of regenerating every other feature's fixtures. `--swift-only` and
`--kotlin-only` are checked against the scope as well: a flag naming a lane
the named feature does not have is the meta-error the manifest-level check
already reported.

## 0.21.0 — 2026-08-25

### Changed — the Gradle lanes resolve the newest installed JDK, not exactly 21

`Lanes.gradleEnvironment()` asks `/usr/libexec/java_home` for `21+` where it
asked for `21`. It runs only when the caller has no `JAVA_HOME`, and 21 is the
floor the lane configures on rather than the JVM a repo's modules ask for: a
bare major selects that major exactly, so on a machine holding both a 21 and a
25 the lane started its daemon on 21 while the repo's modules declared
`jvmToolchain(25)`.

What that costs is not a compile-target mismatch — Gradle resolves a declared
toolchain independently. It is the daemon's own JVM, which starts the compile
workers, KSP's included: a KSP processor jar published at a newer class-file
major than the daemon fails to load, and `record`, `verify` and the protocol
lane all report a Kotlin compilation failure whose cause is
`UnsupportedClassVersionError` naming the processor, on a machine that has the
right JDK installed.

`21+` selects the newest installed JDK at or above the floor. Three answers, in
the order Gradle takes them: `gradle/gradle-daemon-jvm.properties`
(`toolchainVersion=<major>`) decides the daemon's JVM over `JAVA_HOME`, so a
repo that carries one is unaffected by this probe; an exported `JAVA_HOME` is
used when the repo states no criteria, and the probe does not run at all in
that case; the probe is what answers when neither is present.

## 0.20.0 — 2026-08-21

### Added — two-appearance gradients, in both languages

A gradient declares either `stops:` (one list, both appearances) or `light:`
and `dark:` (a stop list each), the same alternative the colour form already
takes. Configs written against 0.19.0 read unchanged.

Both languages carry the values. The Swift table emits
`GradientSet(.static(…))` for the first form and
`GradientSet(.auto(light:dark:))` for the second; the Kotlin palette gains a
third table, `fun gradient(token: SemanticGradient): GradientToken`, emitting
`GradientToken.fixed(listOf(…))` and
`GradientToken.auto(light = listOf(…), dark = listOf(…))` over
`0xAARRGGBB` stops. A wash built off a surface ramp inverts with the page on
both platforms, from the one config, and a Kotlin surface reads its stops from
the palette instead of holding a second copy of them at the call site. The
Kotlin table requires `dev.modaal.duet.services:theming` 0.8.0, which is where
`GradientToken` lands; a config with no `gradients:` block names it neither in
the palette's imports nor anywhere else, and needs no re-pin.

Direction is not a token column in either language: a stop list is the whole
value, and the surface picks the axis.

### Added — the cross-language value gate

`DesignTokenParityTests` reads the two emitters against each other rather than
against the config: for every token in the golden config, the generated Swift
text and the generated Kotlin text must resolve to the same value in the same
appearance — colours to the same ARGB, gradients to the same stops in paint
order, type tokens to the same family, weight, size, line height, tracking and
axes. `textStyle` is asserted present on the Swift side and absent from the
Kotlin side, being the one column with no cross-platform expression. An
emitter that drops an appearance or rounds an alpha differently fails here even
when both goldens are regenerated to match it.

## 0.19.0 — 2026-08-21

### Added — `duet design-tokens`, the cross-platform token generator

A repo's design tokens get one master: `parity/design-tokens.yaml`, an
app-authored document carrying the semantic colour, type and gradient
vocabularies with their values (grammar in
[contracts/design-tokens.md](contracts/design-tokens.md)). The verb generates
each declared language's vocabulary enums and value tables from it — Swift and
Kotlin today — and `--check` fails while a generated file disagrees.

The layers that split this way are the ones with a twin on the other platform.
A colour's value and a type token's family, weight, size, line height,
tracking and variable-font axes read the same on both sides, so they are
config. The role bindings do not: Material slots and Apple roles are different
sets, and a binding has no counterpart to agree with. Neither do the resolvers
that turn a family token into a registered face, which read app-owned font
resources. Those stay hand-authored, and the generated Swift table hands the
app's `fontSet(for:)` a record rather than a font.

One column has no cross-platform expression and is carried per platform: the
`UIFont.TextStyle` a cut scales against, declared as `swift: { textStyle: … }`
and required on every font token whenever a `swift:` target is declared.

Colours are authored as `#RRGGBB` with an optional alpha in 0…1. The Kotlin
table carries `0xAARRGGBB`, with `AA` the fraction times 255 rounded half away
from zero — the rule Android's own float-to-byte conversion uses.

`--check` follows `duet canonical-sum` rather than `duet mocks`: regenerate in
memory and compare whole files. The mocks fingerprint block exists because
that verb's regeneration costs a bundle download and a Sourcery run; this
generator is compiled into the binary, so there is nothing to amortize and no
input list to keep accurate. Two failure shapes, both named with the path:
stale (the file differs from what the config generates) and orphaned (a file a
target owns that the config no longer declares — it still compiles, so the
check reports it).

Cross-language identity holds by construction: both languages are emitted from
one input in one declaration order, so the case lists and the values are equal
without a pin comparing them.

A repo with no `parity/design-tokens.yaml` generates nothing and passes.

### Changed — the toolchain reads YAML with a YAML engine, in one place

`duet design-tokens` parses its config with Yams. The parity manifest keeps
its own hand-rolled line parser: its grammar is a fixed flat shape and
rejecting what the contract does not name is the point there, while the token
config nests lists of maps and carries folded block scalars for every token's
prose. The token config holds the same strictness at its schema walk — every
key checked against the known set for its position, an unknown one named
against the token it sits on.

## 0.18.0 — 2026-08-21

### Changed — the gated-Kotlin allowlist admits the telemetry artifact

`HostLane.gradleDependencyAllowlist` gains `libs.duet.services.telemetry`.

A gated reducer types its `Track` effects on the event grammar, so the module
that declares that grammar is reachable from every gated module in an app with
analytics, and the check recurses into it through `project(...)`. With the
grammar's substrate published as `dev.modaal.duet.services:telemetry`, that
module declares one external artifact and the scan rejected it.

The artifact qualifies on the same property the kernel does: it carries the
kernel and kotlinx serialization, no platform SDK and no app library, so a
gated module that resolves it still compiles and replays on a bare JVM. The
rest of the services tier is not admitted — the Kotlin allowlist names
artifacts, not groups, so an app-services or platform-bound coordinate under
the same group is still a violation.

## 0.17.0 — 2026-08-20

### Changed — `duet mocks` reads a dependency's layout from that dependency's own manifest

A derived scan root resolved to `<dependency>/Sources`, a directory name this
tool assumed rather than read. A family package that keeps its Swift half
under `swift/` — the framework's layout, which leaves the repository root
free for the other language halves — therefore contributed no roots, and a
mock over a protocol it declares generated incomplete: an inherited
requirement Sourcery never parsed lands in the consumer's test target as
"does not conform to protocol".

Every scanned dependency now reports its own layout, through `swift package
describe --type json` run in its directory. The roots are that package's
Swift target directories, wherever its manifest puts them —
`Sources/<Target>`, `swift/Sources/<Target>`, or a `path:` of the package's
choosing. Three consequences beyond the layout itself:

- The targets a product compiles come from `product_memberships`, so the
  per-linked-product rule for the services package no longer needs a product
  name to match a directory name, and a product spanning several targets
  resolves.
- A directory SwiftPM does not compile as a Swift target is not a root: a
  TEST target parked under `Sources/`, a binary target's xcframework, a C
  target, a build-tool plugin. A dependency that keeps its specs under
  `Sources/` had them hashed into the consumer's fingerprint until now, so
  editing one failed `mocks --check` with no mock having changed.
- A dependency whose layout cannot be read fails the run and names the
  package, where it previously contributed no roots and the run generated
  short mocks silently. A dependency path that holds no manifest is part of
  that: `swift package` searches ancestors for one, so reading such a path
  answers with whichever package encloses it unless the run stops there.

`describe` costs one manifest compile, the same as the `dump-package` the
derivation already runs on the row's own `package:`: no dependency
resolution, no network, and nothing written into the scanned package. The
consumer package stays on `dump-package`, which is what carries each
dependency's requirement and location and the `.product(name:package:)`
pairs. Derived roots are sorted, so a row's argument list is stable between
runs.

Run generation, not `--check`, on this bump. A repo whose scanned file set is
unchanged regenerates byte-identical output; one whose dependency parks a
test target under `Sources/` drops those entries from its recorded input
lists.

## 0.16.0 — 2026-08-19

### Changed — the manifest contract states the bundle floor for a zero-match row

A `mocks:` generator row whose scan matches no annotated declaration is legal
and stays green, from template bundles **0.6.2** onward: the templates render
one marker comment under the header, so the committed output exists — and
`mocks --check` validates it — before the row's first annotation. Under an
older bundle the engine writes nothing for an empty render and the row fails
generation on the missing output file, so a row registered ahead of its first
annotation needs the `bundle:` pin at 0.6.2 or later. The rule is now in
`contracts/manifest.md`'s mocks section; no verb changed, and a repo whose
rows all match at least one annotation is unaffected.

## 0.15.0 — 2026-08-19

### Added — the host-lane gate admits the Kotlin mock engine, test-side only

A gated Kotlin module may now apply the KSP plugin (`libs.plugins.ksp`) and
wire `dev.modaal:mocks-processor` (`libs.mocks.processor`) into its TEST
compilation: `kspTest(...)`/`kspJvmTest(...)` join the scan, checked against
a new processor allowlist. Placement is part of the rule — a processor in
any other `ksp*` configuration (`ksp(...)`, `kspJvm(...)`, a native
target's) is rejected regardless of artifact, because generated code must
never reach a main/commonMain classpath. The per-line build-script scan is
extracted as `HostLane.scanGatedBuildScript` and unit-tested rule by rule,
red controls included.

### Fixed — `duet mocks` scans a family pin from one place

A family URL pin is scanned from `.build/duet-sources/<identity>` in every
run. The checkout a build leaves at
`.build/SourcePackages/checkouts/<identity>` is now the clone ORIGIN when it
sits on the pin — same content, no network, no credentials — and never a scan
root. The fingerprint records the paths it enumerated, so preferring that
directory as a root made the same sources validate in a fresh clone and
report every input `unlisted` in a repo that had been built locally. A
checkout on any other tag is ignored rather than hashed as if it were the
pin.

## 0.14.0 — 2026-08-18

Pre-1.0 minor: the manifest grows a `mocks:` section and the CLI a `duet
mocks` verb — Swift code generation joins the toolchain.

### Added — the `mocks:` manifest section

`parity/manifest.yaml` may declare a `mocks:` section (contracts/manifest.md):
a `bundle:` pin naming the swift-sourcery-templates release tag, and one
generator row per committed generated file — `output:`, `template:`, explicit
`sources:` roots and/or a `package:` whose manifest derives the rest, and
`key=value` `args:`. `duet lint` checks the section's shape offline (required
keys, tag form, on-disk roots, arg form, row-name uniqueness) and the
`--json` plan carries it. An absent or row-less section changes nothing.

### Added — `duet mocks [--check]`

`duet mocks` regenerates every row from the pinned release bundle: one
checksum-verified download (asset + published `.sha256`, the same rung the
`tools/duet` wrapper uses for the toolchain binary) carrying engine,
templates and the `mock-templates` CLI, cached per tag under `.build/`.
`duet mocks --check` validates each file's fingerprint block instead — the
CLI-only zip (kilobytes), inputs re-hashed with family clones at the
manifests' exact pins, no engine run, no template compile.

Scan roots: a row's `sources:` first, then the `package:` derivation — every
path dependency's sources, `duet` whole at its exact pin, `duet-services`
per linked product, either dependency form. Rows run producers-first,
derived from the resolved roots at run time (a row whose roots contain
another row's output runs after it); mutual containment is a named error.
`TEMPLATES_DIR` / `SOURCERY` / `MOCK_TEMPLATES` override provisioning for
template iteration.

The verb needs bundle 0.6.1 or later when a row's output lands inside one of
its own scan roots — earlier `mock-templates` releases record a self-hash
the write invalidates.

## 0.13.0 — 2026-08-17

Pre-1.0 minor: the host-lane allowlist admits `duet-services`, and the CLI
re-pins the framework.

### Changed — `duet-services` counts as a family package in the host-lane check

`HostLane.swiftFamilyAllowlist` is `["duet", "duet-services"]`. The check has
two branches: with a committed `Package.resolved` it reads the resolved set,
and without one it walks the manifest tree. A feature root that reached the
services tier by local path took the manifest-tree branch and passed; the same
root pinning `duet-services` by URL commits a lockfile, takes the resolved-set
branch, and failed with "outside the allowlist". Both branches now accept it.

### Changed — the framework pin moves to 0.2.1

`Package.swift` pins `duet` at `exact: "0.2.1"`. The linked API does not move
across that span — `DuetReplay` and `DuetTesting` are unchanged — so this is a
re-pin rather than an upgrade. Pre-1.0 minors stay breaking by family
convention, and moving the pin stays a deliberate commit.

### Changed — workflows, comments and fixtures describe the published shape

The `ci` and `release` workflows drop the token step and the credential-rewrite
cleanup: SwiftPM resolves the framework anonymously. `README.md` and the CLI's
own comments describe a repository that pins the toolchain rather than one that
checks the family out as siblings, and the test fixtures use example
identifiers.

## 0.12.0 — 2026-08-12

Pre-1.0 minor: the CLI owns its manifest — the meta-checks that lived in
each adopter repo's `parity/scripts/lockstep-lint.py` are now the
toolchain's, in-process.

### Added — `duet lint`, the in-process manifest parser, and the grammar contract

`duet lint [--json]` runs the manifest meta-checks alone, no lanes — the
fast authoring-loop red while editing `parity/manifest.yaml` or moving
feature sources: scenario existence, fixture symmetry (listed ⊆ disk, no
orphans), the module-name mirror pin, the presentation ledger's entry
shape, and — while a feature declares BOTH `swift:` and `kotlin:` sources —
declaration parity (State property names, Action/EffectPayload case names,
camelCase ↔ PascalCase fold), the check every per-feature migration passes
through. Which rules apply to a feature is derived from the manifest itself
(which source keys exist, and whether the Kotlin path names a `commonMain`
source set), never from repo-level configuration. `--json` emits the plan
(status/errors/features/chains/presentation + top-level scalars) other
tools consume instead of re-parsing the yaml. Served over MCP as
`duet_lint`; `verify` runs the same checks as its first meta-gate,
unchanged in sequence.

The grammar the parser accepts is now a contract:
[contracts/manifest.md](contracts/manifest.md). One deliberate
strictness: unknown TOP-LEVEL manifest keys are a named error (listing the
known set) — the top level routes whole blocks, so a typo'd section header
(a misspelled `chains:`) would otherwise drop its entire block without a
sound, un-gating every chain fixture it declared. Strictness is safe under
the pin regime: the CLI version is pinned per repo, so a manifest never
meets an older parser that doesn't know its keys. Unknown PER-FEATURE keys
remain accepted and ride the plan verbatim.

The test surface gained the fixture-repo harness: three miniature adopter
trees (dual-source, Swift-only, KMP single-source) under `Tests/`, copied
to a temp directory and broken programmatically — every check row has at
least one negative control asserting its named error, and the red-tree
sequencing (lint stops `verify` before any lane) is asserted at the
function seam.

### Changed — manifest loading is in-process; no interpreter runtime needed

Loading the manifest no longer shells to a repo-local python script:
parsing and the meta-checks run inside the CLI, so every verb sheds a
subprocess per invocation and running the toolchain needs no python3
anywhere — build it, run it. An adopter repo's
`parity/scripts/lockstep-lint.py` is dead code from this version's pin
bump onward: delete it when bumping `parity/duet-tools.ref`, in the same
commit.

## 0.11.0 — 2026-08-12

Pre-1.0 minor: a new verb — the mutation drill.

### Added — `duet mutate`

`duet mutate [<name>]` seeds each behavioral mutation declared in
`parity/mutations.json` one at a time (an exact-string substitution that
must match its file exactly once), runs the full suite, and requires it to
go red, recording which lane caught it (swift/kotlin/meta/coverage). A
surviving mutation is a behavior the corpus does not pin — the run fails on
it. A stale row (`old` no longer matching exactly once) is a config-error
that also fails the run: mutation rows target sources, so they die with the
code they target, and the drill sweeps its own table instead of relying on
discipline. The clean tree is verified green before any seeding, and every
mutation is restored — the exact prior bytes, so uncommitted edits in the
target file survive — before the next row runs. `<name>` runs one row: the
authoring loop for a new row. Add at least one row per migration wave; the
row is the wave's permanent negative control.

A suite with no verdict within 10 minutes is treated as hung: the row
counts as caught (a hang never goes green), but the drill stops and fails,
reporting the remaining rows as skipped — the interrupted run's lane
children can still hold build locks, and verdicts taken behind those locks
would be noise.

Not served over MCP: the drill runs the full suite once per row plus a
baseline — minutes, not seconds — outside that surface's synchronous
contract.

### Changed — the version of record is `Sources/duet/Version.swift`

`duetToolsVersion` lives in its own file. A top-level global in `main.swift`
initializes only when the file's top-level code runs, so anything reading it
from a test process reads it uninitialized — the first in-process test
through a `--json` report path crashed on exactly that. The release
workflow's version gate and CONTRIBUTING's version-of-record pointer name
the new file.

## 0.10.0 — 2026-08-11

Pre-1.0 minor: the worker-isolation lint reads three shapes it used to read
wrong. Two of them change what the gate reports, which is what makes this a
minor rather than a patch.

### Fixed — attribute order on a `Sendable` conformance

`@retroactive @unchecked Sendable` declares the same conformance as
`@unchecked Sendable`, and the lint matched only the second spelling, so a
worker stamped the first way passed. The inheritance clause is now parsed
attribute-by-attribute in any order, with attribute arguments consumed
alongside the attribute (`@available(*, deprecated) Foo`), so
`extension Worker: @retroactive Working` also registers as the conformance
it is. No repo in the family stamps its own types with `@retroactive` — it
applies to conformances a module adds to another module's type — so this
widens what the gate catches without changing any current repo's result.

### Fixed — `extension Outer.Inner` attributed to `Outer`

The declaration regex captured the first identifier, so a conformance added
to a nested type marked its enclosing type instead: a stamped `Outer` was a
finding on the strength of `Inner`'s conformance, and a stamped `Inner` was
not. Dotted paths are now captured whole and attributed to their last
component, which is the type the conformance is added to.

### Changed — a worker finding carries its evidence

The finding named the stamped type and left the reader to find the
conformance. It now names the protocol or superclass the conformance came
through and, when that declaration is in another file, its path and line.

The lint resolves names textually: matching declarations by bare name across
the whole scan is what carries a conformance from the file declaring a seam
protocol to the file declaring the worker, and no textual parser can tell
two unrelated same-named types apart. When a name is declared in more than
one place the finding now says so and lists the declarations, so a false
positive from a name collision is read off the message instead of
reconstructed by hand.

### Fixed — doctor's own surfaces name all three rows

0.9.0 added the third row and left `duet doctor`'s usage text and both MCP
descriptions (the server instructions and the `duet_doctor` tool) describing
two. All three now name it.

## 0.9.0 — 2026-08-11

Pre-1.0 minor: `duet doctor` gains a third row, so a repo can no longer hold
a test target that nothing runs.

### Added — `doctor` row 3: tests that have never run

`verify` has printed every build unit outside the manifest since 0.6.0, so a
run states its own coverage boundary. Measured outcome on the reference
repo: the list named a package with a test target for months, on every run,
and nobody acted on it. The list is long and mixes packages another lane
genuinely covers with packages nothing runs at all, so it reads as
inventory, not as a defect.

This row is its narrow half. **A Swift package with no `Package.resolved`
has never been resolved as a root** — a package acquires one the first time
anything builds it standalone (`swift test`, `xcodebuild` against its
scheme) and never from being consumed as a dependency, because the
consumer's lock is the one that gets written. So a test target in such a
package has never run anywhere, and that is a finding.

Two conditions keep it from over-firing, both measured rather than guessed:

- **A test target must be declared.** A library no lane builds standalone is
  the normal case.
- **A remote dependency must be declared.** SwiftPM writes no lock for a
  package whose dependencies are all local paths, however often it is built.
  The reference repo's boundary-lane package runs on every push and has no
  lock for exactly this reason; without the condition it is a false positive.

- **No aggregate `.xcworkspace` may list the package.** A workspace that
  gathers several packages so one scheme runs them all — the "AllTests"
  shape — is a resolution root for its members and writes ONE lock, at
  `<workspace>/xcshareddata/swiftpm/Package.resolved`. Its members' own
  roots stay empty however often their tests run. Measured on a probe
  workspace over a single package, and the shape is in use: a sibling repo
  runs its whole suite this way and has no per-package lock anywhere.
  Membership alone is the exemption, whether or not the workspace's lock is
  committed — the signal cannot see through a workspace, so it must not
  claim through one either. A project's own `project.xcworkspace` is not an
  aggregate: the packages it lists are the project's dependencies, not
  roots.

Both spellings of a remote dependency are recognised (`url:` first, or after
`name:`), across line breaks, and `//` comments are stripped first — with
string literals tracked, so the `//` in an `https://` URL is not mistaken
for one.

Scope is packages OUTSIDE the manifest; the ones inside it are what `verify`
itself runs. The signal is existence on disk, which in CI — a fresh
checkout, where this gates — is exactly "committed". A local tree holding an
untracked lock from a one-off build makes the check silent there: it
under-reports rather than misreports.

Also exposed, unchanged in meaning, for a workflow that generates its steps:
`duet lanes` prints the list under the existing outside-the-manifest block,
and both `lanes --json` and `verify --json` carry it as
`swiftPackagesWithUnrunTests`.

## 0.8.0 — 2026-08-11

Pre-1.0 minor: a new verb — `duet doctor` joins the gate surface.

### Added — `duet doctor`: the declaration-vs-disk cross-check

A repo carries a declaration layer the byte gates never read:
`.modaal/project.json` names the app targets, their platform, the template
each was emitted from, and the cross-platform pair they belong to. Nothing
validated it — a target claiming a template whose shape the repo does not
have, or a template name nothing models, stayed green through every lane.
`duet doctor` reads the declarations and answers: this repo says X; here is
what X implies; here is what is on disk.

Row 1 — declarations. Findings for: a missing or unparseable
`.modaal/project.json`; a target without `platform`; a `template` the
toolchain does not model (models: `duet-kmp`, `duet-swift-ios`,
`duet-swift-scene`); `pair` without `template`; pair members disagreeing on
`template`; an iOS target whose `xcodegen.yml` is absent at the declared (or
default) `xcodegen_root`; and a template whose implied shape contradicts the
manifest — `duet-kmp` on a repo whose manifest derives no Kotlin lane, a
single-core swift template on a repo whose manifest derives one, an Android
target on a template with no Android arm. Targets that declare no `template`
are outside the row's jurisdiction — absence of the marker marks nothing.

Row 2 — the worker-isolation lint. A `Working` conformer declared
`@unchecked Sendable` in non-test sources is a finding, at file:line.
Conformance is closed transitively over the scanned declarations — a seam
protocol refining `Working`, a superclass, or an `extension` adding the
conformance all count, because that is how workers actually conform. The
compiler cannot hold this rule: under complete concurrency checking a
`@MainActor` class is already implicitly `Sendable`, so the redundant
`@unchecked` stamp compiles with no diagnostic while silencing the checking
on a worker that is not isolated. Test sources are out of scope — a double
conforming to a `@MainActor` protocol infers isolation whatever `Sendable`
conformance it declares, so linting it buys nothing.

Boundaries, on purpose: doctor is read-only and rewrites nothing; gate
derivation stays manifest-only — this is the CLI's only `.modaal` consumer;
the source scan is textual (the lint runs on repos whose sources need not
compile on this host) and skips build products, checkouts, and any directory
component ending in `Tests`. Served over MCP as `duet_doctor`.

## 0.7.0 — 2026-08-10

Pre-1.0 minor: changed `record --feature` semantics on the Kotlin path and a
widened host-lane check — gate semantics move, the family's breaking lane.

### Changed — the lockless host-lane check sweeps path dependencies

With no committed `Package.resolved` at a Swift host-lane root, the check used
to grep the ROOT manifest alone for `.package(url:` — a remote dependency
declared in a `.package(path:` child was invisible until a resolution wrote
the root's lockfile, and the meta-check runs before the lanes, so a fresh
checkout (every CI run) passed green with an outside artifact one build away.
The no-lockfile branch now walks the manifest tree: `.package(path:` edges
recursed (both declaration forms, cycle-guarded, comments stripped), any
`.package(url:` in the tree flagged with the path chain that reaches it — the
mirror of the Gradle half's `project(...)` recursion. A path dependency whose
manifest cannot be read is flagged at the declaring edge. Roots with a
committed lockfile are unaffected: the resolved set is already the receipt,
and path-dep growth still needs no allowlist entry.

### Changed — `record --feature` pre-deletes the feature's committed fixtures on the Kotlin path

A behavioral re-record of an EXISTING feature through the Kotlin runner used
to require hand-deleting its fixture files first: the Kotlin writer
regenerates MISSING files only, and the feature's lane task also runs its
golden replays — so the committed files failed their own replay before the
writer ran, and the writer would have skipped them anyway. `record --feature
<name>` now deletes the feature's manifest-declared fixture files before the
lane runs (the recording is bless-by-git; the delete is part of the rewrite),
prints what it pre-deleted, and turns both paths into regeneration.

Boundaries, unchanged on purpose:

- `--check` never pre-deletes: it asks whether the committed files are stale,
  so it must replay them.
- The scoped Swift path needs none of this — the Swift writer overwrites
  under REGEN and the scoped run filters to the scenario class.
- A failed record restores whatever the pre-delete removed and the run did
  not rewrite, so a red lane leaves no fixture missing.
- A pre-deleted fixture the run does NOT regenerate is reported as a removal
  (`removed` in `--json`) instead of disappearing behind "no fixture
  changes" — the manifest still declares it, so retire it from the manifest
  or restore it via git.

## 0.6.0 — 2026-08-09

Pre-1.0 minor: two new verbs, a new advisory meta-check, and changed `record`
semantics (a failing `--check` no longer mutates the fixture tree, unscoped
`record` refuses in the dual-writer window) — gate semantics move, the
family's breaking lane.

### Added — `duet lanes`: the lane inventory as a queryable contract

`verify` computes which Gradle task each module's lane needs, which package
roots resolve, and which fixture×platform pairs must report — and none of it
was reachable from outside the process, so every consumer around the CLI (a
workflow, a fallback runner, a doc) re-derived the lane set by hand.
`duet lanes [--json]` exposes the same derivation: per-feature lane tasks and
filters, the unscoped task set, chains with participants, the protocol lane's
runner, and what `verify` does NOT cover (gradle modules and Swift packages
outside the manifest). Generate workflows from this instead of re-deriving.
Also served over MCP as `duet_lanes`.

### Added — `verify` reports its non-coverage

Silence read as coverage twice: a fallback runner's `./gradlew test` reached
no feature module after a KMP conversion, and a CI comment asserted the host
lane covered every module's JVM battery while `jvmTest` and `test` reach
disjoint module sets. Every unscoped `verify` now ends with the units it makes
no claim about — gradle modules and Swift packages outside the manifest, and
the protocol lane — as a printed footer and a `notCovered` object in `--json`.
Scoped runs state their scope instead.

### Added — `duet assert-replayed`: the empty-pass gate as a verb

`swift test` exits 0 on a target that discovers zero tests, so every
hand-written lane script re-acquires the empty-pass hole the coverage gate
closes inside `verify`. `duet assert-replayed <log|-> [--min <n>]` fails
unless the log shows at least `--min` (default 1) executed tests, taking the
MAXIMUM across runner summaries — XCTest's `Executed N tests`, swift-testing's
`Test run with N tests`, and Gradle's `N tests completed`; `swift test` always
prints both Swift summaries, so a zero line is normal on a green run. Runs
outside a parity repo (it reads a log, not a manifest) — usable from any CI.

### Added — lane-task shape lint (advisory) in `verify`'s meta phase

A KMP migration swaps a module's lane task from `test` to `jvmTest`; the CLI
models that in the unscoped task set while the repo's own automation keeps its
old task list and silently stops reaching migrated modules. `verify` now scans
`.github/workflows/*.yml` and `parity/scripts/*.sh` for `gradlew` lines whose
unqualified lane-family tasks name FEWER tasks than the manifest derives, and
warns with file, line, and the missing task. Module-qualified tasks
(`:app:test`), extra tasks (a superset runs more, not less), and comment lines
stay silent. Warnings never fail the run; `--json` carries them as `warnings`.

### Added — `record --chain <name>`: a chain's own recording scope

The manifest declares chains as fixture names only, so a chain had no scoped
recording path — `--feature` reaches it only when the chain's tests happen to
live in a feature's module, and unscoped `record` is exactly what the
dual-writer window forbids. `record --chain <name>` discovers the test sources
that mention the fixture by name (quoted), derives their lane scopes (Gradle
task + `--tests` filter per module, `swift test --filter` per package root),
and runs exactly those under the regen flag.

### Changed — a failing `record --check` leaves the fixture tree byte-identical

`record --check` used to materialize its rewrite before reporting failure, so
every scenario-drift control needed a fixture-tree restore, not just a source
restore. The rewrite now lands in `parity/.runs/record-check/` and
`parity/fixtures` is restored byte-identically on every failing path —
behavioral drift AND a red lane (Swift runners write directly, so a crashed
pass could leave a partial rewrite). `--write` keeps the rewrite in the tree
(the inspect-in-place repair path, exit code unchanged). Green paths are
unchanged: metadata-only churn still materializes for committing.

### Changed — unscoped `record` refuses in the dual-writer window

A feature declaring BOTH a `swift:` twin and a Kotlin `scenario:` has two
writers for the same fixture files, and an unscoped pass runs every Swift root
under REGEN — the retiring twin re-records fixtures the Kotlin scenario owns.
The CLI can see the condition exactly and now refuses unscoped `record`
(including `--check`) with the dual-writer features named; `--feature` and
`--chain` are the in-window recording paths. Scoped record on a dual-writer
feature now follows the manifest's scenario: a Kotlin `scenario:` records
through the Gradle lane even while the `swift:` twin is still declared
(previously the platform default picked the Swift branch and filtered on a
Kotlin class name — zero tests).

## 0.5.0 — 2026-08-08

Pre-1.0 minor: manifest representation widens (a Swift-only manifest becomes
legal), and two silent-green holes become named meta-errors — gate semantics
move, the family's breaking lane.

### Changed — Swift-only manifests are legal (the KMP mirror)

A manifest with no `kotlin:` paths (the single-lane `duet-swift-ios` shape)
used to die in `Manifest.load` — `layoutUnderivable: no feature kotlin: path
names the Android root directory` — before any verb ran. The Android root is
now derived as optional, the exact mirror of the `swift:` side the KMP flavor
already enjoys: `verify` runs the Swift lanes only and the kotlin half of the
coverage gate doesn't apply; `record` / `record --check` default to the Swift
runner; `protocol-run` builds the Swift `replay-runner` product; `scope`
classifies without an Android tree. Kotlin-rooted repos are unaffected — the
lane derivation reads the same manifest fields it always did. The only
remaining `layoutUnderivable` is a manifest declaring NEITHER side, which no
lane flag can repair.

Mid-migration coexistence gets the mirror too: a fixture owned by a feature
with no Kotlin lane (`kotlin:` empty or `pending`) expects no kotlin-lane
report, and a chain expects one only while every participant has a Kotlin
lane — the participant rule from 0.4.0, applied in both directions.

### Changed — lane flags that name a missing lane are meta-errors

`verify --swift-only` on a KMP-flavor repo (no `swift:` twins) used to skip
BOTH lanes and report PASS having replayed nothing — the coverage gate
expects nothing when both halves are excused. That run, `verify
--kotlin-only` on a Swift-only repo, `record --platform kotlin` without a
Kotlin root, and `protocol-run --platform kotlin` without one now fail with
named errors (exit 1) instead of a silent green or a crash.

### Fixed — `scope` misclassified every path on single-source repos

Rule 4 matched paths against each feature's declared sources with
`hasPrefix`; a single-source feature's undeclared side is the empty string,
and every path has the empty prefix — so on a KMP-flavor repo any path
outside rules 1–3 classified as the alphabetically first feature's module
source. Undeclared sides (empty or `pending`) are now excluded from the
match, and the lockstep note renders as `single-source reducer: <path>` when
only one side exists.

## 0.4.0 — 2026-08-03

Pre-1.0 minor: a changed gate (the family's breaking lane).

### Changed

- **`verify`'s chain coverage follows participants.** A chain fixture expects
  a Swift-lane report only while EVERY participant feature (the fixture's own
  `initialStates` keys — the spec↔fixture meta-check's derivation) still has a
  `swift:` twin. The aggregator's chain scenario cannot compile a retired
  twin's reducer, so its authoring retires with the twin and the committed
  fixture is frozen bytes — the Kotlin lane's chain replays and the protocol
  lane keep gating it — until the chain corpus itself ports.
  Falsifier pair on the adopter's first retired-participant chain
  (`chain-invitecode-finish`): 0.3.0 red (`missing … [swift]`) vs 0.4.0 green;
  negative control: an all-twin chain's dropped report still fails.
  (`record --check` needs no twin change: an unrecorded chain's committed file
  is untouched, so the digest comparison is naturally silent about it.)

## [0.3.0] — 2026-08-03

**Breaking per family convention** (pre-1.0 minors are the breaking lane):
gate semantics move — `record --check`'s red narrows to behavioral drift,
the unscoped Kotlin lane's task set widens on mixed trees, and `verify`
grows a meta-check (the spec↔fixture cross-reference) on repos that carry
`parity/feature-specs/`. This is the toolchain minor a per-feature
twin→single-source migration needs, folded with the approved graduation
rows: landed before the first port wave so the wave oracle, the
mixed-tree lane, and the graduated checks are toolchain-owned, not
per-repo scripts and aliases.

### Changed — `record --check` gates behavioral drift only (metadata-aware)

The drift gate used to hash whole fixture files, so a scenario-language port
— which rewrites `scenario.source` and step `label`/`line` metadata by design
— read as staleness: every fixture in a port wave would go red while being
behaviorally byte-identical. `--check` now splits the digest and gates only
the replay protocol's field set (leaves: `initialState` + each step's
`action`/`expectedState`/`expectedEffects`; chains: `initialStates` + the
step's `node` as well). Metadata-only churn reports green as the admissible
diff, with its own listing (`metadataOnly` in `--json` and the MCP report);
behavioral drift stays exit 1. Plain `record` annotates metadata-only
rewrites in its summary.

### Changed — per-module lane-task selection on mixed trees

A KMP module's JVM host lane is `jvmTest`; a plain JVM module's is `test`.
The unscoped lane task was picked all-or-nothing (`jvmTest` only when EVERY
manifest feature was KMP-shaped), so a mid-migration mixed tree ran `test`
and silently skipped every migrated module — caught only as missing fixture
reports, and until now bridged by a per-module `test`-task alias in the
adopter repo. The lane now derives the task SET from the manifest's source
sets (`test`, `jvmTest`, or both) and lets Gradle match them per module,
with a per-task `--rerun` (it is a task option — one trailing `--rerun`
would leave the earlier task UP-TO-DATE and its reports unwritten). The
adopter-side alias retires.

### Fixed — the drift digest compared prefix hashes, not bytes

Found while landing the split, red-team control in hand: the whole-file
digest used `Data.hashValue`, and Foundation's Data hash considers only the
first ~80 bytes plus the length (NSData `-hash` bridging — verified
empirically: two 200-byte blobs differing at offset 150 hash EQUAL). A
same-length fixture change past the header — e.g. a step's expected count
`1` → `9` deep in the file — hashed identical, so `record --check` since
0.1.0 could report "up to date" over real drift. Both halves of the new
split snapshot the full bytes and compare them directly.

Mixed-tree coexistence rides the same change end-to-end (a feature with no
`swift:` twin beside features that still have one):

- **verify's coverage gate** expects a migrated feature's fixtures on the
  Kotlin lane only (chains keep the manifest-level rule — they ride the
  aggregator's Swift lane until the chain corpus itself ports).
- **Scoped runs of a migrated feature** (`verify`/`record --feature X`) skip
  the Swift lane / default to the Kotlin runner instead of failing to derive
  a Swift package root.
- **Unscoped `record` (and so `record --check`)** adds one Gradle launch for
  the migrated features' scoped lane tasks beside the Swift package roots —
  without it the drift gate would silently stop covering every ported
  feature for the whole span of the migration.

### Added — the spec↔fixture cross-reference joins `verify`'s meta-checks

Graduated from the adopter repos' `parity/scripts/spec-fixture-lint.py`
(until now the one meta-check the CLI did not own), checks
verbatim: every manifest feature has a one-pager in `parity/feature-specs/`,
every declared leaf fixture is mentioned in its feature's spec (backticked
id or the `family.*` + `.slug` shorthand), every backticked `chain-*` token
names a real chain fixture, and every chain fixture is mentioned in every
participating feature's spec (participants = the chain's `initialStates`
keys). Applies only when `parity/feature-specs/` exists — the directory is
the adopter's opt-in to the prose discipline. The CLI has no config surface,
so the spec filename convention is `<feature>.md` exactly: a repo whose
historical spec stems differ renames the files when it adopts this release,
and retires its copy of the lint plus the separate CI step.

### Added — `protocol-run` builds either flavor's runner, speaks `--json`, and is MCP-visible

The flavor-neutral byte gate could not build its own runner on the
single-source flavor (no Swift `replay-runner` package to probe — the caller
had to hand-build `installDist` and pass `--runner`), and was absent from
the MCP catalog. Now: with no `--runner` override the
CLI builds the repo's own runner — the Swift `replay-runner` product when
the manifest has a package for it, else the Kotlin lane's
`:replay-runner:installDist` (convention: the `replay-runner` Gradle module
at the Android root); `--platform swift|kotlin` forces the choice on repos
carrying both, which is also how a mid-migration tree byte-gates the corpus
through the *other* flavor's runner. `protocol-run --json` emits the
structured report, and `duet_protocol_run` serves it over MCP.

### Added — every `--json` report is stamped with the toolchain version

`toolchain: "<version>"` rides every `--json` report (and so every MCP tool
result via `structuredContent`), so gate receipts record which toolchain ran
without hand-assembly.

## [0.2.1] — 2026-08-02

Gate semantics unchanged — a patch release.

### Fixed — a red lane with no fixture failures now names what failed

When a lane fails with zero failed fixture reports (a compile error, a crashed
suite, a red non-fixture test), `verify` used to print only a fixed 30-line
log tail — which can scroll past the one line naming the failing test, and
did, in the first adopter CI run under the CLI shape: the output showed
"Executed 97 tests, with 1 failure" with the failing row's name
unrecoverable. `verify` now mines the red lane's log for failure-shaped lines
and prints them above the tail: XCTest case + assertion lines, swift-testing
issues, Swift traps, swiftc/kotlinc compile errors, and Gradle test-row /
task / build failures, capped at 40 with an elision count (a looping test's
repeated assertion details fill the cap — every such line still carries the
test's name, and the count points at the log). `--json` lane entries (and so
the MCP verbs' reports) carry the same lines as `failureLines`, present only
on a red lane.

## [0.2.0] — 2026-08-01

**Breaking per family convention** (pre-1.0 minors are the breaking lane): the
gate grew — a repo green under 0.1.0 can be red under this release. Nothing
about the lanes, the fixture dialect, or the framework pin changed; the new
red is a meta-check verdict, repaired in the adopter repo (move the offending
dependency to its node package / app side), never by pinning the toolchain
back.

### Added — the host-lane meta-check (`duet verify`)

`verify` now gates **the host-lane rule** — a gated unit resolves the Duet
family and nothing else — in the meta phase beside the lockstep lint, on both
build systems (`HostLane.swift`). SwiftPM's `condition: .when(platforms:)`
gates linking only; version resolution and build-tool-plugin planning walk
straight through it, so an app library reachable from a host-lane root puts
its whole toolchain surface (codegen plugins included) inside the parity
gate's blast radius. Three checks, with gated units derived from the manifest
exactly as the lanes are — coverage is total by construction, and a new
feature package arrives pre-gated:

- **Swift host-root lockfiles** — every host-lane root's `Package.resolved`
  pins family identities only. No lockfile is legal exactly when the root's
  manifest declares no remote dependency (the private phase's local-path
  family graph); a remote dependency without a committed lock is red.
- **The Gradle twin** — every gated Kotlin module declares the family
  plugin/dependency allowlist only, recursing `project(...)` edges so a
  module reached through one must hold the line too (errors name the path).
  `kotlin.multiplatform` is allowed for the single-source flavor's gated
  modules; AGP plugins are not, anywhere.
- **Kernel declaration scope** — reducers, and the manifest's
  State/Action/EffectPayload types, may be declared in gated packages only;
  outside a lane a declaration is invisible to both declaration-parity and
  the fixture gate.

The allowlists are toolchain-owned family constants — adopter repos get the
gate without copying a lint, and there is no repo override. App-local growth
needs none: Swift path dependencies never enter a lockfile and Gradle
`project(...)` dependencies recurse instead of matching, so only a new
EXTERNAL artifact inside a gated unit is a family decision. `record` stays
ungated — it is how a red tree gets repaired.

### Added — `duet version`

Prints the toolchain version (matches the release tag; `--version` aliases
it), resolving before repo discovery so it works from anywhere — gate
receipts can now record which toolchain produced them.

## [0.1.0] — 2026-07-29

The first tagged release — the toolchain pin matching duet `0.1.0`
(`DuetReplay`, the byte-gate writer, resolved from the published tag: the
package is self-contained, no sibling checkout). The `duet` CLI's initial
verb surface:

- `verify` — meta-checks (lockstep lint + fixture symmetry), then both
  platform lanes in parallel with the per-fixture coverage gate. One
  `swift test` per package root, derived from the manifest — multi-package
  repos (subtree feature packages beside an aggregator) are first-class.
- `record` / `record --check` — scenario-driven fixture regeneration through
  the framework's one canonical writer, sum-coder regen folded in; `--check`
  is the CI drift gate.
- `explain`, `materialize`, `scope` — failure rendering, standalone failing
  tests per fixture step, and the module→gates map.
- `protocol-run` — byte-gates the corpus through any replay-protocol runner
  (the repo's own Swift runner by default; `--runner` drives a prebuilt
  flavor, e.g. the Kotlin lane's installDist output).
- `write-fixtures`, `canonical-sum` — the record pipeline's standalone
  halves.
- `mcp` — the verification verbs as a stdio MCP server.
- Single-source (KMP-flavor) repos: kotlin-only manifests (no `swift:`
  twins → no Swift lane), `record` defaults to the Kotlin runner, KMP
  modules' lane task is `jvmTest`, and the manifest-level `replayRunner:`
  key covers repos whose replay glue lives outside every feature package.
- The CLI module is `DuetCLI` while the product stays `duet` (a module named
  `duet` case-collides with the framework's `Duet` library on
  case-insensitive APFS).
