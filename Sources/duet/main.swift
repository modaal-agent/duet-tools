// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// Parsed command line. Deliberately hand-rolled (zero third-party dependencies —
/// swift-argument-parser would enter every toolchain build for one flag loop).
struct Options {
  var command: String?
  var feature: String?
  var chain: String?
  var platform: String?
  var runner: String?
  var target: String?
  var min: Int?
  var json = false
  var swiftOnly = false
  var kotlinOnly = false
  var clean = false
  var check = false
  var write = false
  var latest = false

  enum OptionsError: Error, CustomStringConvertible {
    case unknownFeature(String)

    var description: String {
      switch self {
      case let .unknownFeature(name):
        return "unknown feature '\(name)' (not in parity/manifest.yaml)"
      }
    }
  }

  func resolveFeature(in manifest: Manifest) throws -> Feature? {
    guard let name = feature else { return nil }
    guard let found = manifest.feature(named: name) else {
      throw OptionsError.unknownFeature(name)
    }
    return found
  }

  static func parse(_ arguments: [String]) -> Options? {
    var options = Options()
    var rest = arguments.dropFirst()
    if let first = rest.first, !first.hasPrefix("-") {
      options.command = first
      rest = rest.dropFirst()
    }
    var iterator = rest.makeIterator()
    while let argument = iterator.next() {
      switch argument {
      case "--feature":
        guard let value = iterator.next() else { return nil }
        options.feature = value
      case "--chain":
        guard let value = iterator.next() else { return nil }
        options.chain = value
      case "--min":
        guard let value = iterator.next(), let number = Int(value) else { return nil }
        options.min = number
      case "--platform":
        guard let value = iterator.next() else { return nil }
        options.platform = value
      case "--runner":
        guard let value = iterator.next() else { return nil }
        options.runner = value
      case "--json":
        options.json = true
      case "--swift-only":
        options.swiftOnly = true
      case "--kotlin-only":
        options.kotlinOnly = true
      case "--clean":
        options.clean = true
      case "--check":
        options.check = true
      case "--write":
        options.write = true
      case "--latest":
        options.latest = true
      case "-":
        options.target = "-"
      case "--help", "-h":
        options.command = "help"
      case "--version":
        options.command = "version"
      default:
        if argument.hasPrefix("-") { return nil }
        options.target = argument
      }
    }
    return options
  }
}

let usage = """
  duet — the Duet parity toolchain CLI

  usage:
    duet verify [--feature <name>] [--swift-only|--kotlin-only] [--json]
        meta-checks (lockstep + fixture symmetry + the host-lane rule: a gated
        unit resolves the Duet family only, on both build systems + the
        spec↔fixture cross-reference when parity/feature-specs/ exists), then
        the manifest's platform lanes in parallel (a single-source manifest —
        `swift:` or `kotlin:` paths only — runs its one lane; a lane flag
        naming the missing lane is a meta-error). --feature runs the lanes
        THAT feature declares: a row with no `kotlin:` path runs the Swift
        lane alone, and a lane flag naming the lane it lacks is the same
        meta-error. The Kotlin lane runs the manifest's own module tasks
        (:<module>:test per feature for a `src/main` module, :<module>:jvmTest
        for a `commonMain` one, plus the module hosting each chain's replay
        when unscoped) — never the unqualified `test`, which Gradle
        expands into every module, an Android app module's SDK-bound unit
        tests included. Failures render with step label, JSON path, and
        scenario line.
    duet lint [--json]
        the manifest meta-checks alone, no lanes — the fast authoring-loop
        red: parse parity/manifest.yaml (the CLI's own parser; grammar in
        contracts/manifest.md — unknown TOP-LEVEL keys are an error so a
        typo'd section cannot silently drop its block), then scenario
        existence, fixture symmetry (listed ⊆ disk, no orphans), the
        module-name mirror pin, the presentation ledger's entry shape, and —
        for features declaring BOTH `swift:` and `kotlin:` (during a
        crossing, or permanently on a twins row) — declaration parity
        (State fields, and Action/EffectPayload cases by wire name: the
        Swift case name, against a Kotlin case's `@SerialName` or else its
        class name folded to camelCase). --json emits the plan
        (status/errors/features/chains/presentation + top-level scalars).
        `verify` runs the same checks as its first meta-gate.
    duet record [--feature <name>|--chain <name>] [--platform swift|kotlin]
                [--check [--write]] [--json]
        recompile fixtures from scenarios (scoped when --feature or --chain
        given), then a review summary of what changed. Fixtures are build
        products — review the diff like code. --chain scopes to one chain
        fixture: the CLI finds the test sources that mention it and runs
        exactly those, so a chain records mid-migration without an unscoped
        pass. --platform kotlin records through the Kotlin runner: it emits
        compact artifacts and the CLI materializes the fixtures (one writer).
        --check = CI regen gate: exit 1 on BEHAVIORAL drift (the replay
        protocol's field set); metadata-only churn (scenario.source, step
        label/line — a scenario port's admissible diff) reports green. A
        failing --check leaves parity/fixtures byte-identical — the would-be
        rewrite lands in parity/.runs/record-check/ instead (--write
        materializes it into the tree anyway). Each row's `scenario:` is the
        writer of its fixtures: an unscoped record runs the Swift package
        roots of the rows whose scenario is Swift and one Gradle leg for the
        rest. It refuses, before any fixture is touched, a dual row whose
        Kotlin scenario writes in a Swift package a Swift-scenario row
        shares (point its `scenario:` at the Swift twin's, or record per
        feature or per chain), and a chain recorded only from a Swift package
        that leg skips (record it with --chain). With --feature, --platform
        must name the language of the feature's scenario (the writer of its
        fixtures) and is refused otherwise, before any fixture is touched.
        Without --platform, a manifest with no `swift:` paths records through
        Kotlin; otherwise --feature takes Kotlin for a row with no `swift:`
        twin or a `.kt` scenario and Swift for the rest.
    duet lanes [--json]
        the lane inventory as data: every lane task, package root, and filter
        the manifest derives (unscopedGradleTasks = what `verify` runs;
        laneFamilyTasks = the unqualified family YOUR ./gradlew line needs to
        reach every declared module), the chains and their
        participants, and what verify does NOT cover (gradle modules and
        Swift packages outside the manifest, the protocol lane) — generate
        workflows and fallback runners from this instead of re-deriving.
    duet assert-replayed <log|-> [--min <n>] [--json]
        fail unless a lane log shows at least --min (default 1) executed
        tests — the empty-pass gate for hand-written lane scripts (`swift
        test` exits 0 on a target that discovers zero tests). Counts the
        MAXIMUM across runner summaries (XCTest "Executed N tests",
        swift-testing "Test run with N tests", Gradle "N tests completed") —
        both Swift summaries print on every run, so a zero line is normal.
    duet explain [--json]
        re-render the last run's failures from parity/.runs (no logs, no re-run).
    duet materialize <fixture>#<step> --platform swift|kotlin [--json]
        emit a standalone failing unit test for one fixture step on one platform.
    duet materialize --clean
        delete every generated Materialized_* test.
    duet mocks [--check] [--json]
        run the manifest's `mocks:` generator rows (grammar in
        contracts/manifest.md): regenerate each committed file from the
        pinned swift-sourcery-templates release bundle — ONE checksum-
        verified download carrying engine + templates + CLI, so there is
        no engine/templates version pair to keep matched — or, with
        --check, validate each file's fingerprint block: inputs re-hashed
        at the manifest's pins (family clones at their exact versions),
        no engine run, no template compile, kilobytes of download. A
        touched input, an added source file, a hand-edit below the block,
        or a bundle-tag mismatch is red. Scan roots come from each row's
        sources: list plus the roots derived from its package: manifest
        (path deps + Duet family pins; duet-services per linked product).
        Overrides for template iteration: TEMPLATES_DIR, SOURCERY,
        MOCK_TEMPLATES.
    duet protocol-run [--platform swift|kotlin|both] [--runner <path>] [--json]
        byte-gate the full corpus through a replay-protocol runner
        (contracts/replay-protocol-v1.md). Default: build + drive the repo's
        own runner — the Swift `replay-runner` product when the manifest has
        a package for it, else the Kotlin lane's `:replay-runner:installDist`
        (built by the CLI) — against every feature and chain; a repo with
        both runners on disk runs both, as --platform both. --platform
        swift|kotlin builds and drives that side's runner against the
        features that declare that side and the chains whose participants
        all declare it (a Swift-only row is not sent to the Kotlin runner);
        --platform both runs the Swift runner, then the Kotlin runner, and
        fails if either fails. Each result line names its runner. --runner
        drives any conforming prebuilt runner (checked as the side
        --platform names; not with both).
    duet write-fixtures [--json]
        materialize pending record artifacts (parity/.runs/record/**) into
        pretty fixture files — the framework repos' own-corpus regen path; adopter
        repos normally just run `duet record`.
    duet canonical-sum [--check] [--json]
        (re)generate the committed sum-coder files for every enum declaring
        CanonicalSumCodable (scans the package's Sources/**). Normally implicit:
        `duet record` regenerates first, and `record --check` gates coder drift
        — the standalone verb covers a first generation on a new type.
    duet design-tokens [--check] [--json]
        (re)generate the design-token sources from parity/design-tokens.yaml
        (contracts/design-tokens.md): at version 2 it names W3C Design
        Tokens (DTCG 2025.10) files through a resolver, at version 1 it
        carries the tokens. Each declared target gets its output: the Swift
        and Kotlin vocabulary enums and value tables, and the web target's
        tokens.css, tokens.json and font files. --check regenerates in
        memory and compares — a stale file or a hand-edit is named and exits
        1, and a file the config no longer declares is reported as orphaned.
        The role bindings, the font resolvers and the theme registration
        stay hand-authored; a repo with no config generates nothing and
        passes. Found by parity/design-tokens.yaml or parity/fixtures.
    duet design-tokens migrate [--json]
        rewrite a version-1 parity/design-tokens.yaml as version 2: the
        tokens move to parity/design-tokens.resolver.json and the token
        files under parity/design-tokens/ (one colour file per appearance,
        type, gradients), and the config keeps the targets. Run
        `duet design-tokens` after it; the generated code is unchanged
        except its source line.
    duet scope <path> [--json]
        which gates govern a file (and the authoring loop for it) — the
        module→gates map, derived from the manifest: fixture → its owning
        feature and the record loop; feature source → the feature's verify/
        record commands; app trees → "not governed" with a pointer.
    duet doctor [--json]
        cross-check the repo's declaration layer against what is on disk.
        Row 1: every target in .modaal/project.json — platform present,
        template one this toolchain models, pair members agreeing on
        template, an iOS target's xcodegen.yml present, and the template's
        implied shape matching the manifest's derived lanes ("this repo
        says duet-kmp; the manifest derives no Kotlin lane" is a finding)
        — that last row asked only where the manifest derives exactly ONE
        lane, and never of a target the `migration` marker names: a repo
        migrating feature by feature and a twins repo derive both lanes,
        and one with no features derives neither. A template outside the
        duet- namespace is another toolchain's: its app and targets get no
        row. A file with "schema": "modaal.project/2.<minor>" lists its
        targets under its apps, and a target has its app's template; at
        most one of an app's targets of a platform carries "main": true,
        a main iOS or watchOS target is one the app's xcodegen.yml
        declares, an Android target's "module" is a project the Gradle
        settings file includes, and "flavor" sits on Android targets
        only. A repo
        without .modaal/project.json declares no targets, and Row 1 reports
        nothing.
        Row 2: the worker-isolation lint — a Working conformer (direct,
        via a refining protocol, or via a superclass) declared
        '@unchecked Sendable' in non-test sources; the compiler accepts
        that stamp with no diagnostic even under complete concurrency
        checking, so only a lint can hold the rule. Never rewrites.
    duet mutate [<name>] [--json]
        the mutation drill — test the tests: seed each behavioral mutation
        from parity/mutations.json one at a time (exact-string substitution,
        must match the file exactly once), run the full suite, and require
        it to go red, recording which lane caught it (swift/kotlin/meta/
        coverage). A surviving mutation is a behavior the corpus does not
        pin — the run fails on it, and on any stale row (`old` no longer
        matching once: sources move, so the drill sweeps its own table).
        The clean tree is verified green first; every mutation is restored
        before the next runs. <name> runs one row — the authoring loop for
        a new row. Add at least one row per migration wave. Minutes, not
        seconds: the full suite runs once per row plus a baseline.
    duet mcp
        serve the verification verbs as a stdio MCP server (duet_verify,
        duet_lint, duet_record, duet_lanes, duet_explain, duet_materialize,
        duet_protocol_run, duet_scope, duet_doctor) — one mcpServers entry
        gives any agent harness the toolchain; tool results are the verbs'
        --json reports (each stamped with the toolchain version). Launch
        with cwd inside the repo.
    duet pins [<path>] [--latest] [--json]
        the Duet family pins the tree declares, checked against the
        exact-pin rule: each `.package(url: …/modaal-agent/duet…)` of every
        Package.swift, each package of every project.yml and xcodegen.yml
        whose url names modaal-agent/duet…, the `duet`, `duetServices` and
        `mocksProcessor` keys of every libs.versions.toml,
        parity/duet-tools.ref, and the manifest's `mocks: bundle:`. Build
        output and dependency checkouts are not read. Exit 1 when a family
        package is pinned by anything but one exact version, or when two
        pins of one package name two versions. --latest also reads the
        network: it fails when the duet tag that the tree's duet-services
        (or duet-migration) release pins differs from the tree's duet pin,
        and prints the newest release of each family repository, of the
        swift-sourcery-templates bundle and of mocks-processor. Works
        outside a parity repo: the root is the directory holding
        parity/fixtures above <path> (default: the working directory), else
        <path> itself.
    duet version
        print the toolchain version (matches the release tag), so gate
        receipts can record which toolchain ran. Works outside a repo.

  Run from anywhere inside the repo (root is found via parity/fixtures;
  design-tokens also finds it via parity/design-tokens.yaml).
  """

guard let options = Options.parse(CommandLine.arguments), let command = options.command
else {
  print(usage)
  exit(2)
}
if command == "help" {
  print(usage)
  exit(0)
}
// Version resolves before repo discovery — receipts ask it from anywhere.
if command == "version" {
  print("duet \(duetToolsVersion)")
  exit(0)
}
// So does assert-replayed: it reads a log, not a repo — lane scripts outside
// any parity tree (a framework repo's own CI) get the empty-pass gate too.
if command == "assert-replayed" {
  exit(AssertReplayed.run(options: options))
}
// So does pins: it reads any tree's package manifests, a parity repo or not.
if command == "pins" {
  exit(Pins.run(options: options))
}
let discovered = command == "design-tokens"
  ? Repo.discover(marker: DesignTokenConfig.relativePath) ?? Repo.discover()
  : Repo.discover()
guard let repo = discovered else {
  let looked = command == "design-tokens"
    ? "no \(DesignTokenConfig.relativePath) or parity/fixtures found walking up"
    : "no parity/fixtures found walking up"
  FileHandle.standardError.write(Data("duet: not inside a parity repo (\(looked))\n".utf8))
  exit(2)
}

do {
  let code: Int32
  switch command {
  case "verify":
    code = try Lanes.run(repo: repo, options: options)
  case "lint":
    code = try ManifestLint.run(repo: repo, options: options)
  case "record":
    code = try Lanes.record(repo: repo, options: options)
  case "explain":
    code = Explain.run(repo: repo, options: options)
  case "materialize":
    code = try Materialize.run(repo: repo, options: options)
  case "mocks":
    code = try Mocks.run(repo: repo, options: options)
  case "protocol-run":
    code = try ProtocolLane.run(repo: repo, options: options)
  case "write-fixtures":
    code = try RecordArtifacts.run(repo: repo, options: options)
  case "canonical-sum":
    code = try CanonicalSumVerb.run(repo: repo, options: options)
  case "lanes":
    code = try Inventory.run(repo: repo, options: options)
  case "design-tokens":
    code = try DesignTokensVerb.run(repo: repo, options: options)
  case "scope":
    code = try Scope.run(repo: repo, options: options)
  case "doctor":
    code = try Doctor.run(repo: repo, options: options)
  case "mutate":
    code = try Mutate.run(repo: repo, options: options)
  case "mcp":
    code = try Mcp.run(repo: repo, options: options)
  default:
    print("duet: unknown command '\(command)'\n")
    print(usage)
    code = 2
  }
  exit(code)
} catch {
  FileHandle.standardError.write(Data("duet: \(error)\n".utf8))
  exit(1)
}
