# duet-tools

[![ci](https://github.com/modaal-agent/duet-tools/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/modaal-agent/duet-tools/actions/workflows/ci.yml)

The open `duet` CLI — the verification toolchain for
[Duet](https://github.com/modaal-agent/duet) repos: dual-platform fixture
verification, scenario-driven recording, the replay-protocol lane, the
manifest and declaration checks (`lint`, `doctor`), the mutation drill, and
the codegen verbs (sum coders, generated mocks, design tokens). Current
release: **0.36.0** — [CHANGELOG.md](CHANGELOG.md) states what each release
carries; a new or changed gate is a minor, and pre-1.0 minors are breaking by
family convention.

The CLI is one executable with no runtime dependencies: an adopter repo runs
it as the released binary through its `tools/duet` wrapper, pinned in
`parity/duet-tools.ref`. Everything a verb does is derived from the repo's
own `parity/manifest.yaml` — the grammar is
[contracts/manifest.md](contracts/manifest.md) and this CLI is its one parser.

The CI matrix (each job writes its toolchain and verdict to the run's job
summary; both lanes resolve `duet` from its published tag):

| lane | toolchain | proves |
| --- | --- | --- |
| `swift` · macos-26 | Xcode 26.6 (Swift 6.3.3) | the GA floor — the adopter toolchain |
| `swift` · xcode-27 | Xcode 27 beta (Swift 6.4) | the newest proven line |
| `release` (tag push) | macos-26 | builds `duet-macos-arm64.zip` + its `.sha256` sidecar and attaches both to the tag's GitHub release; refuses a tag that disagrees with the version constant |

## Install

Each release publishes a prebuilt binary for macOS on Apple silicon
(macOS 13+) beside a checksum file:

```sh
TAG=0.40.1   # the current release, or the tag in the adopter repo's parity/duet-tools.ref
BASE=https://github.com/modaal-agent/duet-tools/releases/download/$TAG
curl -fsSLO $BASE/duet-macos-arm64.zip
curl -fsSLO $BASE/duet-macos-arm64.zip.sha256
shasum -a 256 -c duet-macos-arm64.zip.sha256
unzip duet-macos-arm64.zip     # a bare 'duet' executable
./duet version                 # expect: duet 0.40.1
```

Put it on `PATH`, or point `DUET_BIN` at it — an adopter repo's `tools/duet`
wrapper takes either, and running it needs no Swift toolchain. The `.sha256`
file is `shasum` output, so verification is a command rather than a value to
compare by eye.

On any other platform, build from source at the pinned tag:

```sh
git clone --branch $TAG https://github.com/modaal-agent/duet-tools.git
cd duet-tools && swift build -c release   # .build/release/duet
```

## Why a separate repo

SwiftPM resolves package-level dependencies for every consumer regardless of
which products they link, and resolves one URL package per repository root.
The toolchain carries a swift-syntax dependency (for the sum-coder codegen);
if it lived inside the `duet` library repo, every Duet consumer would fetch
and pin swift-syntax forever. Here the pin stays in the tool's own graph —
apps and test lanes never see it.

## Verbs

```sh
swift run duet help      # the full usage text; every verb also takes --json
duet version             # the toolchain version, matching the release tag; works outside a repo
```

- `duet verify [--feature <name>] [--swift-only|--kotlin-only]` — meta-checks
  (lockstep + fixture symmetry + the host-lane rule + the spec↔fixture
  cross-reference when `parity/feature-specs/` exists: one-pager per feature,
  every declared fixture mentioned, chain participation claims true), then
  both platform lanes in parallel, with the fixture coverage gate. A
  `--feature` run takes the lanes THAT feature declares — a row with no
  `kotlin:` path runs the Swift lane alone, rather than the whole Kotlin
  plane its manifest derives. The Kotlin lane names its modules
  (`:<module>:test` per feature for a `src/main` module, `:<module>:jvmTest`
  for a `commonMain` one, plus the module hosting each chain's replay on an
  unscoped run) rather than the unqualified `test` / `jvmTest`, which Gradle
  expands into every module in the tree — including an Android application
  module, whose unit-test task needs an SDK location. A feature reports only
  from the lanes it declares (no `swift:` twin: the Kotlin lane alone; no
  Kotlin lane: the Swift lane alone), and a CHAIN expects a row from a lane
  only while every participant — its fixture's `initialStates` keys —
  declares that lane. The Swift lane runs one
  `swift test` per package root (per-feature roots derived from the manifest —
  multi-package repos with subtree packages are first-class; JSON:
  `lanes.swift` is an array). The host-lane rule (`HostLane.swift`,
  toolchain-owned so no adopter copies a lint): a gated unit resolves the Duet
  family only — Swift host-root lockfiles pin family identities only (a root
  that declares a remote dependency and has no `Package.resolved` is resolved
  first, and the file that writes is what the check reads), gated
  Kotlin modules declare the family plugin/dependency allowlist only
  (recursing `project(...)` edges), and kernel-shape declarations (reducers,
  State/Action/EffectPayload) live in gated packages only.
- `duet lint` — the manifest meta-checks alone, no lanes: the fast
  authoring-loop red while editing `parity/manifest.yaml` or moving feature
  sources. The CLI is the manifest's ONE parser
  ([contracts/manifest.md](contracts/manifest.md) is the grammar; unknown
  top-level keys are a named error, so a typo'd section cannot silently drop
  its block), and the same checks run in-process as `verify`'s first
  meta-gate: scenario existence, fixture symmetry (listed ⊆ disk, no
  orphans), the module-name mirror pin (which rules apply is derived from
  the manifest's own per-feature keys and source sets, and from each row's
  module place: `subtrees/<name>/core` is a multiplatform module and
  `subtrees/<name>/android/logic` a plain JVM module, and the `kotlinCore:`
  key decides the places that name no core; in a plain JVM module a
  `kotlin:`-only feature lives in `src/main` and a multiplatform source set
  is an error), the presentation
  ledger's entry shape, and — while a feature declares BOTH `swift:` and
  `kotlin:`, during a crossing or permanently on a twins row — declaration
  parity (State fields, and Action/EffectPayload cases by wire name: the
  Swift case name, against a Kotlin case's `@SerialName` or else its
  PascalCase class name folded to camelCase). `--json` emits the plan other
  tools consume instead of re-parsing the yaml. Running the toolchain needs
  no interpreter runtime.
- `duet record [--feature <name>|--chain <name>] [--platform swift|kotlin]
  [--check [--write]]` — scenario-driven fixture regeneration through the
  framework's ONE pretty writer; sum-coder regen is folded in; `--check` is the
  CI drift gate: red on behavioral drift (the replay protocol's field set),
  green through metadata-only churn (scenario.source, step label/line — the
  admissible diff of a scenario-language port). A failing `--check` leaves
  `parity/fixtures` byte-identical: the would-be rewrite lands in
  `parity/.runs/record-check/` (`--write` materializes it into the tree
  anyway). `--chain` scopes to one chain fixture — the CLI finds the test
  sources that mention it (quoted) and runs exactly those, so a chain whose
  participants share no module records mid-migration without an unscoped
  pass. Each row's `scenario:` is the writer of its fixtures: an unscoped
  record runs the Swift package roots of the rows whose scenario is Swift,
  and one Gradle launch with the lane tasks of the rows whose scenario is
  Kotlin or which have no Swift package, so a dual row whose Kotlin
  scenario writes keeps its Swift package out of the Swift leg. Two states
  are refused, with the feature or chain named, before any fixture is
  touched: such a row in a Swift package that a Swift-scenario row shares
  (that package's run would also run the row's own Swift scenario: point
  the row's `scenario:` at the Swift twin's scenario, or record per feature
  or per chain), and a chain recorded only from a Swift package the Swift
  leg skips (record it with `--chain <name>`). With `--feature`,
  `--platform` must name the language of the feature's scenario, the
  writer of its fixtures; another value is refused before any fixture is
  touched. Without `--platform`, a manifest with no `swift:` paths records
  through Kotlin; otherwise a `--feature` record takes Kotlin when the
  feature has no `swift:` twin or a `.kt` scenario and Swift when it does
  not.
- `duet lanes` — the lane inventory as data: every lane task, package root,
  and filter the manifest derives (`unscopedGradleTasks` is what `verify`
  runs; `laneFamilyTasks` is the unqualified family YOUR `./gradlew` line
  needs to reach every declared module), the chains and their participants,
  the protocol lane's runner, and what `verify` does NOT cover (gradle
  modules and Swift packages outside the manifest — name those in your own
  workflow steps). Generate workflows and fallback runners from this instead
  of re-deriving lane sets by hand — `verify` prints the same non-coverage on
  every unscoped run.
- `duet assert-replayed <log|-> [--min <n>]` — the empty-pass gate for
  hand-written lane scripts: fail unless the log shows at least `--min`
  (default 1) executed tests, taking the MAXIMUM across runner summaries
  (XCTest's `Executed N tests`, swift-testing's `Test run with N tests`,
  Gradle's `N tests completed`) — `swift test` always prints both Swift
  summaries, so a zero line is normal on a green run. Works outside a parity
  repo (it reads a log, not a manifest).
- `duet explain` / `duet materialize <fixture>#<step> --platform <p>` — render
  the last run's failures from `parity/.runs` (no re-run); emit a standalone
  failing unit test for one step. `duet materialize --clean` deletes every
  generated `Materialized_*` test.
- `duet protocol-run [--platform swift|kotlin|both] [--runner <path>]` —
  byte-gate the full corpus through any conforming replay-protocol runner
  (flavor-neutral). Builds the repo's own runner itself: the Swift
  `replay-runner` product when the manifest has one, else the Kotlin lane's
  `<project>:installDist` for the manifest's `kotlinReplayRunner:` project
  (`:replay-runner` when absent), and drives it against every feature and
  chain. A repo with both runners on disk runs both, as `--platform both`
  does. `--platform swift|kotlin` builds that side's runner and drives it
  against the features that declare that side and the chains whose
  participants all declare it, so a Swift-only row is not sent to the Kotlin
  runner; `--platform both` runs the Swift runner, then the Kotlin runner,
  and fails if either fails — the protocol gate for a repo where each app
  runs its own core. Each result line names its runner; `--runner` drives a
  prebuilt runner as the side `--platform` names, and is refused with
  `both`.
- `duet canonical-sum [--check]` — (re)generate the committed sum coders for
  every `CanonicalSumCodable` enum (normally implicit via `record`).
- `duet write-fixtures` — materialize pending record artifacts into pretty
  fixture files (framework repos' own-corpus regen path).
- `duet mocks [--check]` — the manifest-driven codegen runner: each `mocks:`
  generator row (contracts/manifest.md) regenerates its committed file from
  the pinned swift-sourcery-templates release bundle — one checksum-verified
  download carrying engine + templates + the `mock-templates` CLI. `--check`
  validates each file's fingerprint block instead: inputs re-hashed at the
  manifest's pins, the block's recorded `template=`/`args=` checked against
  the row's own `template:` and `args:`, no engine run, no template compile,
  kilobytes of download.
  Scan roots come from a row's `sources:` plus the roots derived from its
  `package:` manifest (path dependencies + the Duet family at exact pins,
  duet-services per linked product); rows run producers-first, derived from
  the resolved roots. Overrides for template iteration: `TEMPLATES_DIR`,
  `SOURCERY`, `MOCK_TEMPLATES`.
- `duet scope <path>` — which gates govern a file, and the authoring loop for
  it (the module→gates map, both routing directions; derived from the
  manifest, no configuration).
- `duet doctor` — the declaration-vs-disk cross-check: every target declared
  in `.modaal/project.json` (platform present, template one the toolchain
  models, pair members agreeing on template, an iOS target's `xcodegen.yml`
  present — at `xcodegen_root`, or, in a file with `"layout": 2`, at
  `apps/<app>/ios/xcodegen.yml` of the target's app, a variant's at its base
  app's; at `layout` 2 also the `apps` registry: each app has exactly one of
  `kotlinPackage` and `variantOf`, `variantOf` names an app that is no
  variant, each templated target names a registry app in `app`, an app's
  targets agree on template and with the app's own `template` when it names
  one, and `pair` is a finding —, the template's
  implied shape matching the manifest's derived
  lanes — that last row asked only of a manifest deriving exactly ONE lane,
  and never of a target the `migration` marker names, because a repo
  migrating feature by feature and a twins repo derive both and a repo with
  no features derives neither; at `layout` 2, a registry whose apps differ
  in shape (a Swift app beside an app with a Kotlin lane) is checked per
  app instead: a `duet-kmp` app has `apps/<id>/core/build.gradle.kts`, the
  other templates' apps have none unless they carry `migration`, and a
  `duet-kotlin-android` or `duet-twins` app has
  `apps/<id>/android/build.gradle.kts`; a template outside the `duet-`
  namespace is another toolchain's, and its app and targets get no row; a
  file with `"schema": "modaal.project/2.<minor>"` lists `apps` at both
  layouts (one app at `layout` 1), each with its `targets`: a target has its
  app's template (a variant's base app's), an app carrying `migration` holds
  its targets out of the shape and platform rows, a layout-1 app's iOS spec
  is under its `settings.ios.xcodegenRoot`, else `src-ios/App`, no app
  needs `kotlinPackage`, at most one of an app's targets of a platform
  carries `main: true`, a `main` iOS or watchOS target is one the app's
  `xcodegen.yml` declares, an Android target's `module` is a project the
  Gradle settings file includes, and `flavor` sits on Android targets only;
  a repo without
  `.modaal/project.json` declares no targets, and that row reports
  nothing), plus the worker-isolation lint — a `Working` conformer (direct,
  via a refining protocol, or via a superclass) declared
  `@unchecked Sendable` in non-test sources. The compiler accepts that stamp
  with no diagnostic even under complete concurrency checking, so only a
  lint can hold the rule. Read-only; exit 1 lists findings.
- `duet mutate [<name>]` — the mutation drill (test the tests): seed each
  behavioral mutation from `parity/mutations.json` one at a time
  (exact-string substitution that must match the file exactly once), run the
  full suite, and require it to go red, recording which lane caught it
  (swift/kotlin/meta/coverage). A surviving mutation is a behavior the corpus
  does not pin — the run fails on it, and on any stale row (`old` no longer
  matching once: mutation rows target sources, so they go stale when sources
  move, and the drill sweeps its own table instead of relying on discipline).
  The clean tree is verified green first, and every mutation is restored
  before the next runs. `<name>` runs one row — the authoring loop for a new
  row. Add at least one row per migration wave: the row is the wave's
  permanent negative control. Minutes, not seconds (the full suite runs once
  per row plus a baseline), which is why this verb is not on the MCP surface.
- `duet design-tokens [--check]` — the design-token codegen verb. Reads
  `parity/design-tokens.yaml` ([contracts/design-tokens.md](contracts/design-tokens.md)):
  at version 2 it names W3C Design Tokens (DTCG 2025.10) files through a
  resolver — one colour file per appearance, type, gradients — which design
  tools read and write too; at version 1 it carries the tokens. It writes
  each declared target's output: the Swift and Kotlin vocabulary enums and
  value tables, the spacing and corner-radius constants, and the web target's
  `tokens.css`, `tokens.json` and font files. Every target comes from one input in one declaration order, so their
  case lists and values cannot diverge. What stays hand-authored is what has
  no twin: the role bindings (Material slots and Apple roles are different
  sets), the resolvers that turn a family token and its axes into a
  registered face, and the theme registration. `--check` regenerates in
  memory and compares whole files — the generator is compiled in and a run
  costs milliseconds, so there is no fingerprint block and a hand-edit
  anywhere in a generated file is red; a file the config no longer declares
  is reported as orphaned. Every token follows the contract's rules R1–R8
  (keys that compile, the scales, the extension keys); the generator reports
  every refusal in one run with its file, rule and fix, and names the change
  a new or removed font family needs in the app's resolvers. Every target
  carries a text style's line height as declared, except `tokens.css`, which
  writes at least the face's own, measured from the family's font file or the
  system face: the line height the apps draw. A text style whose size or drawn
  line height is fractional carries a comment in each target stating how each
  renderer rounds it. The Swift vocabularies are `CaseIterable`, and
  `tokens.css` declares `.appearance-light` and `.appearance-dark` for a page
  fixed to one appearance. A repo with no
  config generates nothing and passes. `duet design-tokens migrate` rewrites a version-1 config as
  version 2. `Tests/terrazzo/` cross-checks the version-2 fixture against an
  independent DTCG implementation (development only; needs Node).
- `duet pins [<path>] [--latest]` — the Duet family pins a tree declares,
  checked against the exact-pin rule. It reads each family `.package(url:)`
  of every `Package.swift`, each family package of every `project.yml` and
  `xcodegen.yml`, the `duet`, `duetServices` and `mocksProcessor` keys of
  every `libs.versions.toml`, `parity/duet-tools.ref` and the manifest's
  `mocks: bundle:`, skipping build output and dependency checkouts, and
  exits 1 when a family package is pinned by anything but one exact version
  or when two pins of one package name two versions. `--latest` also reads
  the network: it exits 1 when the duet tag that the tree's duet-services
  (or duet-migration) release pins differs from the tree's duet pin, and
  prints the newest release of each family repository, of the
  swift-sourcery-templates bundle and of mocks-processor. Works outside a
  parity repo.
- `duet mcp` — the same verification verbs as a stdio MCP server
  (`duet_verify`, `duet_lint`, `duet_record`, `duet_explain`,
  `duet_materialize`, `duet_protocol_run`, `duet_scope`, `duet_lanes`,
  `duet_doctor`); tool
  results are the
  verbs' `--json` reports, each stamped with the toolchain version that
  produced it. The
  authoring verbs (scaffold/convert/audit) are not served — they are not part
  of the open toolchain.

Run from anywhere inside an adopter repo — the root is discovered via
`parity/fixtures`, and the platform roots are derived from the repo's own
parity manifest (no configuration).

## Agent harness setup (MCP)

One entry, launched with `cwd` inside the adopter repo:

```json
{
  "mcpServers": {
    "duet": { "command": "duet", "args": ["mcp"] }
  }
}
```

(A repo that pins the toolchain can point `command` at its own `tools/duet`
wrapper instead — same verbs, resolved at the repo's pin.) The server is
synchronous by design:
every verb is seconds-fast on a warm tree, so there is no streaming and no
cancel surface; results carry `structuredContent` alongside the text report.

`CanonicalSumEmission` is exported for
[duet-macros](https://github.com/modaal-agent/duet-macros): both ceremony-killer
vehicles assemble from the one emission rule-set.

## Agent skill

The duet repository's agent skill,
[`skills/duet/`](https://github.com/modaal-agent/duet/tree/main/skills/duet),
teaches a coding agent the framework and this CLI's verbs, MCP tools and
diagnostics, and runs the CLI at a tree's pin. Install it in Claude Code with
`/plugin marketplace add modaal-agent/duet`, then
`/plugin install duet-ios-android@modaal-duet`, or in another agent with
`npx skills add modaal-agent/duet`.

## Contracts

Two grammars are fixed here, in `contracts/`, because this CLI is the one
parser of both files:

| contract | fixes |
| --- | --- |
| [`manifest.md`](contracts/manifest.md) | `parity/manifest.yaml` — the features, chains, presentation ledger and `mocks:` generator rows a repo declares, and the plan (`duet lint --json`) the toolchain derives from it |
| [`design-tokens.md`](contracts/design-tokens.md) | `parity/design-tokens.yaml` and the DTCG token files it names — the semantic colour, type and gradient vocabularies, the spacing and corner-radius scales, and the generated shape `duet design-tokens` writes per target |

The framework's own contracts (kernel, serialization, replay protocol,
presentation, mock dialect) live in the
[`duet`](https://github.com/modaal-agent/duet/tree/main/contracts) repo.

## Layout

```
Package.swift                 the manifest at the repo root; resolves duet at an exact tag,
                              swift-syntax (the sum-coder codegen) and Yams (the manifest parser)
Sources/duet/                 the executable — one file per verb (Doctor, Lanes, Mocks, Mutate,
                              DesignTokensVerb, …), the manifest parser and lints, HostLane,
                              Mcp (the stdio server), Version
Sources/CanonicalSumEmission/ the one emission rule-set both ceremony-killer vehicles use
Sources/CanonicalSumGen/      the codegen vehicle over that rule-set (`duet canonical-sum`)
Tests/DuetCLITests/           the verbs' suites over fixture repos under Tests/DuetCLITests/Resources
Tests/CanonicalSumGenTests/   the golden expansion the macro repo's lockstep test pins too
contracts/                    manifest.md · design-tokens.md
.github/workflows/            ci.yml (the two Swift lanes) · release.yml (the tag-triggered binary)
```

## License

MIT — see [LICENSE](LICENSE).
