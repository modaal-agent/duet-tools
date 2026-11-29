// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// The manifest meta-checks (`duet lint`, and every verb's `Manifest.load`):
/// scenario existence, fixture symmetry, the module-name mirror pin, the
/// presentation-ledger shape, and — for features declaring BOTH sources — the
/// declaration-parity cross-check, which every swift→kotlin wave passes
/// through during its crossing and a twins row stays under permanently.
///
/// Which rules apply to a feature is derived from the manifest itself — which
/// per-feature keys exist (`swift:`/`kotlin:`) and which source set the Kotlin
/// path names (`commonMain` = single-source) — the same derivation the lane
/// code performs. No config file, and no "absent marker means legacy" keying.
///
/// The error strings predate this file (they are quoted in receipts and docs),
/// so the ported checks keep their shapes verbatim; extraction is regex-level
/// on purpose — symmetric regexes keep the two sides' extraction comparable,
/// and the brace/paren body scanners are scanners, not regexes.
struct ManifestLintResult {
  let parsed: ParsedManifest
  /// Every violation, in check order; empty = the meta-check is green.
  let errors: [String]
  let fixturesOnDisk: Int
  let pendingCount: Int
  let singleSourceCount: Int
}

enum ManifestLint {
  enum LintError: Error, CustomStringConvertible {
    case manifestUnreadable(String)
    var description: String {
      switch self {
      case let .manifestUnreadable(path):
        return "no readable parity/manifest.yaml at \(path) — a parity repo declares its features there"
      }
    }
  }

  /// Parse + all checks — the one manifest entry point (`Manifest.load` and the
  /// `lint` verb both come through here).
  static func lint(repo: Repo) throws -> ManifestLintResult {
    let url = repo.manifestFile
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
      throw LintError.manifestUnreadable(url.path)
    }
    let parsed = ManifestParser.parse(text)
    return check(parsed: parsed, repo: repo)
  }

  /// `duet lint [--json]` — the meta-checks alone, no lanes: the fast
  /// authoring-loop red, and the plan (`--json`) other tools consume.
  static func run(repo: Repo, options: Options) throws -> Int32 {
    let result = try lint(repo: repo)
    if options.json {
      Lanes.emitJSON(plan(of: result))
      return result.errors.isEmpty ? 0 : 1
    }
    if !result.errors.isEmpty {
      print("lockstep-lint: FAIL")
      for error in result.errors { print("  ✗ \(error)") }
      return 1
    }
    var suffix = ""
    if result.pendingCount > 0 { suffix += ", \(result.pendingCount) pending Kotlin port" }
    if result.singleSourceCount > 0 { suffix += ", \(result.singleSourceCount) single-source" }
    let chainsNote =
      result.parsed.chains.isEmpty ? "" : ", \(result.parsed.chains.count) chain(s)"
    let ledgerNote =
      ", ledger: \(result.parsed.waivers.count) waiver(s) / \(result.parsed.islands.count) island(s)"
    let mocksNote =
      result.parsed.mockGenerators.isEmpty
      ? "" : ", mocks: \(result.parsed.mockGenerators.count) generator(s)"
    print(
      "lockstep-lint: OK (\(result.parsed.features.count) feature(s),"
        + " \(result.fixturesOnDisk) fixture(s)\(chainsNote)\(suffix)\(ledgerNote)\(mocksNote))")
    if result.parsed.featuresBlockEmpty {
      print("note: no features declared — the platform lanes engage with the first manifest entry")
    }
    return 0
  }

  /// The machine plan — the same shape the meta-check has always emitted
  /// (status/errors/features/chains/presentation + known top-level scalars),
  /// documented in contracts/manifest.md.
  static func plan(of result: ManifestLintResult) -> [String: Any] {
    var features: [String: Any] = [:]
    for (name, entry) in result.parsed.features {
      var spec: [String: Any] = [:]
      for (key, value) in entry.keys { spec[key] = value }
      spec["fixtures"] = entry.fixtures
      features[name] = spec
    }
    var plan: [String: Any] = [
      "status": result.errors.isEmpty ? "ok" : "fail",
      "errors": result.errors,
      "features": features,
      "chains": result.parsed.chains,
      "presentation": ["waivers": result.parsed.waivers, "islands": result.parsed.islands],
    ]
    for (key, value) in result.parsed.scalars { plan[key] = value }
    if result.parsed.hasMocksSection {
      var generators: [String: Any] = [:]
      for generator in result.parsed.mockGenerators {
        var row: [String: Any] = [:]
        for (key, value) in generator.keys { row[key] = value }
        row["sources"] = generator.sources
        row["args"] = generator.args
        generators[generator.name] = row
      }
      var mocks: [String: Any] = ["generators": generators]
      if let bundle = result.parsed.mocksScalars["bundle"] { mocks["bundle"] = bundle }
      plan["mocks"] = mocks
    }
    return plan
  }

  // MARK: - The checks

  static func check(parsed: ParsedManifest, repo: Repo) -> ManifestLintResult {
    var errors: [String] = []
    errors += parsed.topLevelErrors
    // Zero features parsed is two different states: the genuinely empty
    // `features:` block is the valid pre-first-feature shape and passes (the
    // lanes engage with the first entry); an absent section, or a block whose
    // lines parsed to nothing, is damage and keeps the error.
    if parsed.features.isEmpty, !parsed.featuresBlockEmpty {
      errors.append("manifest.yaml: no features parsed")
      for line in parsed.featuresUnparsedLines {
        errors.append("manifest.yaml: unparseable features entry: '\(line)'")
      }
    }
    errors += parsed.ledgerParseErrors
    errors += presentationErrors(parsed: parsed)
    errors += mocksErrors(parsed: parsed, repo: repo)
    // `kotlinCore:` states how the tree builds its Kotlin modules. Absent is
    // `multiplatform`, so a manifest without the key keeps the source-set
    // rules below unchanged.
    let kotlinCore = parsed.scalars["kotlinCore"]
    if let kotlinCore, !ManifestParser.kotlinCoreValues.contains(kotlinCore) {
      errors.append(
        "manifest.yaml: kotlinCore must be jvm or multiplatform, got \(ManifestParser.pythonRepr(kotlinCore))")
    }
    let jvmCore = kotlinCore == "jvm"
    // `kotlinReplayRunner:` names the Kotlin replay runner's Gradle project.
    if let runner = parsed.scalars["kotlinReplayRunner"], !ManifestParser.isGradleProjectPath(runner) {
      errors.append(
        "manifest.yaml: kotlinReplayRunner must be a Gradle project path such as :replay-runner"
          + " or :tools:replay-runner, got \(ManifestParser.pythonRepr(runner))")
    }

    let fm = FileManager.default
    var listed = Set<String>()
    func fixtureExists(_ name: String) -> Bool {
      fm.fileExists(atPath: repo.fixturesDir.appendingPathComponent("\(name).fixture.json").path)
    }

    for chain in parsed.chains {
      listed.insert(chain)
      if !fixtureExists(chain) {
        errors.append(
          "[chains] fixture listed but missing on disk: \(chain)"
            + " — just declared? run: tools/duet record")
      }
    }

    var pending = 0
    var singleSource = 0
    let kotlinPaths = parsed.featureOrder.compactMap { parsed.features[$0]?.keys["kotlin"] }
    for name in parsed.featureOrder {
      guard let entry = parsed.features[name] else { continue }
      let keys = entry.keys
      // Fixtures are compiled from scenarios — every feature names its
      // scenario source, and the file must exist.
      let scenario = keys["scenario"] ?? ""
      if scenario.isEmpty {
        errors.append("[\(name)] missing scenario: key (fixtures are compiled from scenarios)")
      } else if !fm.fileExists(atPath: repo.root.appendingPathComponent(scenario).path) {
        errors.append("[\(name)] scenario file missing on disk: \(scenario)")
      }

      checkModuleMirror(
        name: name, keys: keys, jvmCore: jvmCore,
        gradleRootDepth: GradleRoot.depth(ofKotlinPaths: kotlinPaths, repoRoot: repo.root),
        errors: &errors)

      let swift = keys["swift"] ?? ""
      let kotlin = keys["kotlin"] ?? ""
      // `kotlin: pending` = declared single-sided; the port has not landed, so
      // no Kotlin-side rule applies yet.
      let kotlinReal = !kotlin.isEmpty && kotlin != "pending"
      if kotlin == "pending" { pending += 1 }
      if kotlinReal && swift.isEmpty { singleSource += 1 }

      let swiftPath = repo.root.appendingPathComponent(swift)
      let kotlinPath = repo.root.appendingPathComponent(kotlin)
      if !swift.isEmpty, !fm.fileExists(atPath: swiftPath.path) {
        errors.append("[\(name)] missing source file: \(swiftPath.path)")
      }
      if kotlinReal, !fm.fileExists(atPath: kotlinPath.path) {
        errors.append("[\(name)] missing source file: \(kotlinPath.path)")
      }

      // Declaration parity — only a feature declaring BOTH sources has a twin
      // to hold in lockstep (the dual state every migration passes through,
      // and the permanent state of a twins row).
      if !swift.isEmpty, kotlinReal,
        let swiftSrc = try? String(contentsOf: swiftPath, encoding: .utf8),
        let kotlinSrc = try? String(contentsOf: kotlinPath, encoding: .utf8)
      {
        for (kind, key) in [("State", "state"), ("Action", "action"), ("EffectPayload", "effectPayload")] {
          guard let type = keys[key], !type.isEmpty else {
            errors.append("[\(name)] missing \(key): key (declaration parity compares the declared types)")
            continue
          }
          let swiftNames =
            kind == "State"
            ? swiftStateFields(swiftSrc, type: type, path: swift, errors: &errors)
            : swiftCases(swiftSrc, type: type, path: swift, errors: &errors)
          let kotlinNames =
            kind == "State"
            ? kotlinStateFields(kotlinSrc, type: type, path: kotlin, errors: &errors)
            : kotlinCases(kotlinSrc, type: type, path: kotlin, errors: &errors)
          compare(kind, feature: name, swift: swiftNames, kotlin: kotlinNames, errors: &errors)
        }
      }

      for fixture in entry.fixtures {
        listed.insert(fixture)
        if !fixtureExists(fixture) {
          errors.append(
            "[\(name)] fixture listed but missing on disk: \(fixture)"
              + " — just declared? run: tools/duet record --feature \(name)")
        }
      }
    }

    let onDisk = ((try? fm.contentsOfDirectory(atPath: repo.fixturesDir.path)) ?? [])
      .filter { $0.hasSuffix(".fixture.json") }
      .map { String($0.dropLast(".fixture.json".count)) }
    for orphan in Set(onDisk).subtracting(listed).sorted() {
      errors.append("fixture on disk but not in manifest: \(orphan)")
    }

    return ManifestLintResult(
      parsed: parsed, errors: errors, fixturesOnDisk: onDisk.count,
      pendingCount: pending, singleSourceCount: singleSource)
  }

  // MARK: - The presentation ledger's entry shape

  static let requiredWaiverKeys = ["kind", "feature", "platform", "manner", "reason", "since"]
  static let requiredIslandKeys = ["id", "feature", "boundary", "reason", "since"]

  static func presentationErrors(parsed: ParsedManifest) -> [String] {
    var errors: [String] = []
    func checkEntry(_ section: String, _ entry: [String: String], required: [String], idKey: String) {
      let label = entry[idKey] ?? "<missing \(idKey)>"
      let missing = required.filter { entry[$0] == nil }.sorted()
      if !missing.isEmpty {
        errors.append("[presentation] \(section) entry \(label): missing keys \(pythonList(missing))")
      }
      let feature = entry["feature"] ?? ""
      if !feature.isEmpty, parsed.features[feature] == nil {
        errors.append(
          "[presentation] \(section) entry \(label): unknown feature \(ManifestParser.pythonRepr(feature))")
      }
      if !feature.isEmpty, let ident = entry[idKey], !ident.isEmpty, !ident.hasPrefix(feature + ".") {
        errors.append(
          "[presentation] \(section) entry \(label): "
            + "\(idKey) must be prefixed \(ManifestParser.pythonRepr(feature + "."))")
      }
      if let since = entry["since"], !since.isEmpty, !isDate(since) {
        errors.append(
          "[presentation] \(section) entry \(label): since must be YYYY-MM-DD, got \(ManifestParser.pythonRepr(since))")
      }
    }
    for waiver in parsed.waivers {
      checkEntry("waivers", waiver, required: requiredWaiverKeys, idKey: "kind")
      if let platform = waiver["platform"], platform != "ios", platform != "android" {
        errors.append(
          "[presentation] waiver \(waiver["kind"] ?? "?"): "
            + "platform must be ios|android, got \(ManifestParser.pythonRepr(platform))")
      }
    }
    for island in parsed.islands {
      checkEntry("islands", island, required: requiredIslandKeys, idKey: "id")
    }
    return errors
  }

  static func isDate(_ value: String) -> Bool {
    let chars = Array(value)
    guard chars.count == 10, chars[4] == "-", chars[7] == "-" else { return false }
    return chars.enumerated().allSatisfy { index, char in
      index == 4 || index == 7 || char.isNumber
    }
  }

  // MARK: - The module-name mirror pin

  /// The source sets of a Kotlin Multiplatform module, refused in a plain
  /// JVM module.
  static let multiplatformSourceSets: Set<String> = [
    "commonMain", "commonTest", "jvmMain", "jvmTest",
  ]

  /// Pin the module-name geometry — the iOS↔Android mirror:
  /// - The Swift module (Sources/<Module>/) is `<X>Feature` with lower(X) ==
  ///   the feature name; in a split subtree the gated half is the subtree
  ///   dir's own child package at `Subtrees/<Name>/<X>Feature/Sources/<X>Feature/`
  ///   — a feature-NAMED leaf, because SwiftPM derives a path dependency's
  ///   identity from the lowercased leaf dir alone, so a generic leaf collides
  ///   with the next subtree's.
  ///   In a feature directory with one folder per part, the package is
  ///   `subtrees/<name>/ios/<X>Feature/Sources/<X>Feature/`.
  /// - The Kotlin module dir is `feature-<name>` (flat),
  ///   `subtrees/<name>/logic` (the split-subtree shape), or, in a feature
  ///   directory with one folder per part, `subtrees/<name>/core` (the
  ///   multiplatform logic) or `subtrees/<name>/android/logic` (a JVM core).
  /// - Subtree geometry moves in lockstep for dual features: swift under
  ///   Subtrees/<Name>/ iff kotlin under subtrees/<name>/; when either half
  ///   is in a feature directory with one folder per part, both halves are
  ///   under the same `subtrees/<name>/`.
  /// - SINGLE-SOURCE features (a `commonMain` source set): the Kotlin module
  ///   is the ONE implementation — geometry lockstep is not asserted, and the
  ///   subtree shape becomes MANDATORY (every migrated wave normalizes).
  ///   A feature with no `swift:` twin must BE single-source (commonMain).
  /// - Each row's module place names its core: `subtrees/<name>/core` is a
  ///   multiplatform module and `subtrees/<name>/android/logic` a plain JVM
  ///   module, so one manifest holds rows of both. `kotlinCore:` decides the
  ///   places that name no core (`subtrees/<name>/logic`, `feature-<name>`):
  ///   under `kotlinCore: jvm` they are plain JVM modules.
  /// - In a plain JVM module a feature with no `swift:` twin lives in
  ///   `src/main`, and a multiplatform source set in the `kotlin:` path or a
  ///   `.kt` `scenario:` path is an error.
  static func checkModuleMirror(
    name: String, keys: [String: String], jvmCore: Bool = false, gradleRootDepth: Int = 1,
    errors: inout [String]
  ) {
    let swift = keys["swift"] ?? ""
    let kotlin = keys["kotlin"] ?? ""
    let kotlinReal = !kotlin.isEmpty && kotlin != "pending"
    var singleSource = false
    var kotlinSubtree = false
    var kotlinAndroidLogic = false
    /// Whether the row's Kotlin module is a plain JVM module (its source sets
    /// are `main`/`test`).
    var jvmModule = jvmCore
    var jvmReason = "the manifest declares `kotlinCore: jvm`"
    /// `<gradle root>/subtrees/<name>` when the Kotlin module is in a subtree.
    var kotlinSubtreeDir: String?
    if kotlinReal {
      let kparts = kotlin.split(separator: "/").map(String.init)
      guard let srcIndex = kparts.firstIndex(of: "src") else {
        errors.append("[\(name)] kotlin path has no <module>/src/ segment: \(kotlin)")
        return
      }
      guard srcIndex >= gradleRootDepth + 1 else {
        errors.append("[\(name)] kotlin path has no module below its Gradle root: \(kotlin)")
        return
      }
      let kmodule = Array(kparts[gradleRootDepth..<srcIndex])
      let flat = kmodule == ["feature-\(name)"]
      let coreShape = kmodule == ["subtrees", name, "core"]
      kotlinAndroidLogic = kmodule == ["subtrees", name, "android", "logic"]
      kotlinSubtree = kmodule == ["subtrees", name, "logic"] || coreShape || kotlinAndroidLogic
      if kotlinSubtree { kotlinSubtreeDir = kparts[..<(gradleRootDepth + 2)].joined(separator: "/") }
      let sourceSet = srcIndex + 1 < kparts.count ? kparts[srcIndex + 1] : ""
      // The module's place names its core: `subtrees/<name>/core` is a
      // multiplatform module and `subtrees/<name>/android/logic` a plain JVM
      // module, whatever `kotlinCore:` says, so one manifest holds rows of
      // both. `kotlinCore:` decides the places that name no core
      // (`subtrees/<name>/logic`, flat `feature-<name>`).
      jvmModule = kotlinAndroidLogic || (!coreShape && jvmCore)
      jvmReason =
        kotlinAndroidLogic
        ? "`subtrees/\(name)/android/logic` is a plain JVM module"
        : "the manifest declares `kotlinCore: jvm`"
      if jvmModule {
        // A plain JVM module: these source-set rules apply in place of the
        // commonMain ones, and the module dir keeps the two mirror forms
        // checked below.
        if multiplatformSourceSets.contains(sourceSet) {
          errors.append(
            "[\(name)] kotlin path is in the multiplatform source set src/\(sourceSet)/, but"
              + " \(jvmReason) (a plain JVM module's sources are src/main/): \(kotlin)")
        } else if swift.isEmpty, !sourceSet.isEmpty, sourceSet != "main" {
          errors.append(
            "[\(name)] single-source feature in a plain JVM module must live in src/main,"
              + " got src/\(sourceSet)/ — a feature with no `swift:` twin is the ONE implementation")
        }
      } else if coreShape, !multiplatformSourceSets.contains(sourceSet) {
        errors.append(
          "[\(name)] kotlin module `subtrees/\(name)/core` is a multiplatform module, but the path"
            + " is in src/\(sourceSet)/ (its sources are src/commonMain/): \(kotlin)")
      } else {
        singleSource = sourceSet == "commonMain"
      }
      if singleSource, !kotlinSubtree {
        errors.append(
          "[\(name)] single-source kotlin module `\(kmodule.joined(separator: "/"))` must be"
            + " `subtrees/\(name)/logic` or `subtrees/\(name)/core` — every migrated wave"
            + " normalizes to the template's subtree shape")
      } else if !(flat || kotlinSubtree) {
        let third = jvmModule ? "subtrees/\(name)/android/logic" : "subtrees/\(name)/core"
        errors.append(
          "[\(name)] kotlin module `\(kmodule.joined(separator: "/"))` breaks the mirror pin"
            + " (want `feature-\(name)`, `subtrees/\(name)/logic` or `\(third)`)")
      }
      if !jvmModule, swift.isEmpty, !singleSource, !sourceSet.isEmpty {
        errors.append(
          "[\(name)] single-source feature must live in commonMain, got src/\(sourceSet)/"
            + " — a feature with no `swift:` twin is the ONE implementation")
      }
    }
    if jvmModule, let scenario = keys["scenario"], scenario.hasSuffix(".kt") {
      let sparts = scenario.split(separator: "/").map(String.init)
      if let srcIndex = sparts.firstIndex(of: "src"), srcIndex + 1 < sparts.count,
        multiplatformSourceSets.contains(sparts[srcIndex + 1])
      {
        errors.append(
          "[\(name)] scenario path is in the multiplatform source set src/\(sparts[srcIndex + 1])/,"
            + " but \(jvmReason) (a plain JVM module's tests are src/test/): \(scenario)")
      }
    }
    if swift.isEmpty {
      if !kotlinReal {
        errors.append("[\(name)] declares no source path (`swift:` or `kotlin:`)")
      }
      return
    }
    let parts = swift.split(separator: "/").map(String.init)
    guard let sourcesIndex = parts.firstIndex(of: "Sources"), sourcesIndex + 1 < parts.count
    else {
      errors.append("[\(name)] swift path has no Sources/<Module>/ segment: \(swift)")
      return
    }
    let module = parts[sourcesIndex + 1]
    if !(module.hasSuffix("Feature") && module.dropLast("Feature".count).lowercased() == name) {
      errors.append(
        "[\(name)] swift module `\(module)` breaks the mirror pin"
          + " (want `<X>Feature` with lower(X) == `\(name)`)")
    }
    // The Swift package's place: `Subtrees/<Name>/<X>Feature/` (a split
    // subtree), `subtrees/<name>/ios/<X>Feature/` (a feature directory with
    // one folder per part), or anywhere else (flat).
    let splitIndex = parts.firstIndex(of: "Subtrees")
    let featureDirIndex = parts.indices.first { index in
      index + 2 < sourcesIndex && parts[index] == "subtrees" && parts[index + 2] == "ios"
    }
    let swiftSubtree = splitIndex != nil || featureDirIndex != nil
    if kotlinReal, !singleSource, swiftSubtree != kotlinSubtree {
      errors.append(
        "[\(name)] subtree geometry diverges: swift"
          + " \(swiftSubtree ? "IS" : "is NOT") under a subtree but kotlin"
          + " \(kotlinSubtree ? "IS" : "is NOT") under subtrees/\(name)/"
          + " — re-cuts move both trees in lockstep")
    } else if kotlinReal, !singleSource, swiftSubtree,
      featureDirIndex != nil || kotlinAndroidLogic
    {
      let swiftDir = featureDirIndex.map { parts[..<($0 + 2)].joined(separator: "/") }
      if swiftDir == nil || swiftDir != kotlinSubtreeDir {
        errors.append(
          "[\(name)] subtree geometry diverges: swift is under"
            + " `\(swiftDir ?? parts[..<sourcesIndex].joined(separator: "/"))` and kotlin under"
            + " `\(kotlinSubtreeDir ?? kotlin)` — in a feature directory with one folder per part,"
            + " both halves are under one `subtrees/\(name)/` (`ios/\(module)` and `android/logic`)")
      }
    }
    if let subtreesIndex = splitIndex, subtreesIndex + 1 < parts.count {
      let subtreeDir = parts[subtreesIndex + 1]
      if subtreeDir.lowercased() != name {
        errors.append(
          "[\(name)] subtree dir `Subtrees/\(subtreeDir)` ≠ feature `\(name)` (mirror pin)")
      }
      // Split subtree: the gated half is the subtree dir's own child package,
      // and its leaf directory name IS the module (SwiftPM path-dep identity).
      if sourcesIndex != subtreesIndex + 3 || parts[sourcesIndex - 1] != module {
        errors.append(
          "[\(name)] subtree package root `\(parts[..<sourcesIndex].joined(separator: "/"))`"
            + " breaks the subtree-layout pin (want"
            + " `Subtrees/\(subtreeDir)/\(module)/Sources/\(module)/` — feature-named"
            + " leaf, one level under the subtree dir)")
      }
    } else if let dirIndex = featureDirIndex {
      let subtreeDir = parts[dirIndex + 1]
      if subtreeDir != name {
        errors.append(
          "[\(name)] subtree dir `subtrees/\(subtreeDir)` ≠ feature `\(name)` (mirror pin)")
      }
      // The package is the `ios` folder's child, named for the module.
      if sourcesIndex != dirIndex + 4 || parts[sourcesIndex - 1] != module {
        errors.append(
          "[\(name)] subtree package root `\(parts[..<sourcesIndex].joined(separator: "/"))`"
            + " breaks the subtree-layout pin (want"
            + " `subtrees/\(name)/ios/\(module)/Sources/\(module)/` — feature-named"
            + " leaf, one level under the feature's `ios` folder)")
      }
    }
  }

  // MARK: - Declaration extraction (regex-level, symmetric on both sides)

  /// The brace-balanced body of the first declaration matching the pattern —
  /// a scanner from the matched opening brace, not a greedy regex.
  static func blockBody(
    _ source: String, headerPattern: String, context: String, errors: inout [String]
  ) -> Substring? {
    guard let regex = try? NSRegularExpression(pattern: headerPattern),
      let match = regex.firstMatch(
        in: source, range: NSRange(source.startIndex..., in: source)),
      let range = Range(match.range, in: source)
    else {
      errors.append("\(context): declaration not found (\(headerPattern))")
      return nil
    }
    // The pattern ends with \{ — the matched range's last character is the
    // opening brace the body scan starts from.
    var depth = 0
    let start = source.index(before: range.upperBound)
    var index = start
    while index < source.endIndex {
      let char = source[index]
      if char == "{" {
        depth += 1
      } else if char == "}" {
        depth -= 1
        if depth == 0 { return source[source.index(after: start)..<index] }
      }
      index = source.index(after: index)
    }
    errors.append("\(context): unbalanced braces")
    return nil
  }

  /// The oldest swift-sourcery-templates release a `mocks:` section may pin
  /// (contracts/manifest.md). Raised when the verb starts passing the bundle
  /// a flag an older one does not take.
  static let minimumMocksBundle = "0.7.0"

  /// `MAJOR.MINOR.PATCH` as a sortable triple, or nil for anything else — the
  /// bundle-tag form check reports a malformed tag on its own.
  static func semver(_ tag: String) -> (Int, Int, Int)? {
    let parts = tag.split(separator: ".", omittingEmptySubsequences: false)
      .compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return (parts[0], parts[1], parts[2])
  }

  /// The `mocks:` section shape — `duet mocks`' config. Shape only: lint
  /// stays offline, so the bundle download and the generated files' currency
  /// are the verb's own job (`duet mocks --check`), never lint's. What IS
  /// checked: parse errors, the scalar set, the bundle-tag form, each row's
  /// required keys (`output`, `template`, and `sources:` roots or a
  /// `package:` to derive them from), on-disk existence of the declared
  /// dirs, `key=value` arg form, and row-name uniqueness.
  static func mocksErrors(parsed: ParsedManifest, repo: Repo) -> [String] {
    var errors = parsed.mocksParseErrors
    let fm = FileManager.default
    for key in parsed.mocksScalars.keys.sorted() where key != "bundle" {
      errors.append("[mocks] unknown key '\(key)' (known: bundle, generators)")
    }
    let bundle = parsed.mocksScalars["bundle"]
    if let bundle,
      bundle.range(of: "^[0-9]+\\.[0-9]+\\.[0-9]+$", options: .regularExpression) == nil
    {
      errors.append(
        "[mocks] bundle: expected a swift-sourcery-templates release tag like 0.6.0,"
          + " got \(ManifestParser.pythonRepr(bundle))")
    }
    if bundle == nil, !parsed.mockGenerators.isEmpty {
      errors.append(
        "[mocks] generator rows declared but no bundle: tag — the rows pin the"
          + " swift-sourcery-templates release they generate with")
    }
    // The floor is named here rather than met mid-run: `--check` passes each
    // row's `template:` and `args:` to the bundle's `mock-templates validate`,
    // and a bundle without those flags fails every row on an unknown argument
    // under advice ("regenerate") that does not apply.
    if let bundle, let pinned = semver(bundle), let floor = semver(minimumMocksBundle),
      pinned < floor,
      !parsed.mockGenerators.isEmpty
    {
      errors.append(
        "[mocks] bundle: \(bundle) is below the \(minimumMocksBundle) floor —"
          + " `--check` passes each row's template: and args: to the bundle's"
          + " mock-templates validate, whose flags for them arrive in"
          + " \(minimumMocksBundle)")
    }
    var seen = Set<String>()
    for generator in parsed.mockGenerators {
      let label = "[mocks.\(generator.name)]"
      if !seen.insert(generator.name).inserted {
        errors.append("\(label) duplicate generator row")
      }
      if generator.keys["output"] == nil {
        errors.append("\(label) missing output: — the committed generated file, repo-relative")
      }
      if generator.keys["template"] == nil {
        errors.append("\(label) missing template: — the entry point inside the bundle's templates/")
      }
      if generator.sources.isEmpty, generator.keys["package"] == nil {
        errors.append("\(label) needs sources: roots or a package: to derive them from")
      }
      if let package = generator.keys["package"],
        !fm.fileExists(
          atPath: repo.root.appendingPathComponent(package)
            .appendingPathComponent("Package.swift").path)
      {
        errors.append("\(label) package: \(package) has no Package.swift")
      }
      for source in generator.sources
      where !fm.fileExists(atPath: repo.root.appendingPathComponent(source).path) {
        errors.append("\(label) sources: root missing on disk: \(source)")
      }
      for arg in generator.args where !arg.contains("=") {
        errors.append(
          "\(label) args: entry is not key=value: \(ManifestParser.pythonRepr(arg))")
      }
    }
    return errors
  }

  /// Group-1 captures of every match.
  static func captures(
    _ pattern: String, in text: Substring, anchorsMatchLines: Bool = false
  ) -> [String] {
    let options: NSRegularExpression.Options = anchorsMatchLines ? [.anchorsMatchLines] : []
    guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
      return []
    }
    let string = String(text)
    return regex.matches(in: string, range: NSRange(string.startIndex..., in: string))
      .compactMap { Range($0.range(at: 1), in: string).map { String(string[$0]) } }
  }

  static func swiftCases(
    _ source: String, type: String, path: String, errors: inout [String]
  ) -> Set<String>? {
    guard
      let body = blockBody(
        source, headerPattern: "enum\\s+\(type)\\b[^{]*\\{", context: "\(path) \(type)",
        errors: &errors)
    else { return nil }
    // Cases live at the body's top level; nested braces are not stripped —
    // the same blind spot as the regex this ports, on purpose.
    return Set(captures("^\\s*case\\s+([a-z]\\w*)", in: body, anchorsMatchLines: true))
  }

  static func swiftStateFields(
    _ source: String, type: String, path: String, errors: inout [String]
  ) -> Set<String>? {
    guard
      let body = blockBody(
        source, headerPattern: "struct\\s+\(type)\\b[^{]*\\{", context: "\(path) \(type)",
        errors: &errors)
    else { return nil }
    return Set(captures("^\\s*public\\s+var\\s+(\\w+)\\s*:", in: body, anchorsMatchLines: true))
  }

  /// A sealed interface's case: group 1 is its annotation run — the
  /// annotations, visibility modifiers and comments directly before
  /// `data object|class`, in any order — and group 2 its class name. The run
  /// is anchored to the declaration, so an annotation inside the previous
  /// case's parameter list or body is not part of it.
  private static let kotlinCaseRegex = try! NSRegularExpression(
    pattern: #"((?:\s*(?:@\w+(?:\.\w+)*(?:\((?:[^()]|\([^()]*\))*\))?"#
      + #"|/\*[\s\S]*?\*/|//[^\n]*|(?:public|internal|private|protected)\b))*)"#
      + #"\s*data\s+(?:object|class)\s+(\w+)"#)

  /// `@SerialName("x")` (or `value = "x"`, or the qualified annotation name)
  /// in a case's annotation run.
  private static let serialNameRegex = try! NSRegularExpression(
    pattern: #"@(?:\w+\.)*SerialName\s*\(\s*(?:value\s*=\s*)?"([^"]*)"\s*\)"#)

  /// The Kotlin cases by wire name. A case's own `@SerialName("x")` is what
  /// it encodes as, and the generated Swift coders write the Swift case name,
  /// so `x` is the name compared; a case without one encodes as its class
  /// name, whose PascalCase folds to the Swift camelCase spelling.
  static func kotlinCases(
    _ source: String, type: String, path: String, errors: inout [String]
  ) -> Set<String>? {
    guard
      let body = blockBody(
        source, headerPattern: "sealed\\s+interface\\s+\(type)\\b[^{]*\\{",
        context: "\(path) \(type)", errors: &errors)
    else { return nil }
    let string = String(body)
    let ns = string as NSString
    return Set(
      kotlinCaseRegex.matches(in: string, range: NSRange(location: 0, length: ns.length))
        .map { match in
          let run = ns.substring(with: match.range(at: 1))
          if let serial = serialNameRegex.firstMatch(
            in: run, range: NSRange(location: 0, length: (run as NSString).length))
          {
            return (run as NSString).substring(with: serial.range(at: 1))
          }
          let name = ns.substring(with: match.range(at: 2))
          return name.prefix(1).lowercased() + name.dropFirst()
        })
  }

  static func kotlinStateFields(
    _ source: String, type: String, path: String, errors: inout [String]
  ) -> Set<String>? {
    guard let regex = try? NSRegularExpression(pattern: "data\\s+class\\s+\(type)\\s*\\("),
      let match = regex.firstMatch(
        in: source, range: NSRange(source.startIndex..., in: source)),
      let range = Range(match.range, in: source)
    else {
      errors.append("\(path): data class \(type) not found")
      return nil
    }
    var depth = 0
    let start = source.index(before: range.upperBound)
    var index = start
    while index < source.endIndex {
      let char = source[index]
      if char == "(" {
        depth += 1
      } else if char == ")" {
        depth -= 1
        if depth == 0 {
          let params = source[source.index(after: start)..<index]
          return Set(captures("va[lr]\\s+(\\w+)\\s*:", in: params))
        }
      }
      index = source.index(after: index)
    }
    errors.append("\(path): unbalanced parens in \(type)")
    return nil
  }

  static func compare(
    _ kind: String, feature: String, swift: Set<String>?, kotlin: Set<String>?,
    errors: inout [String]
  ) {
    guard let swift, let kotlin, swift != kotlin else { return }
    let onlySwift = swift.subtracting(kotlin).sorted()
    let onlyKotlin = kotlin.subtracting(swift).sorted()
    errors.append(
      "[\(feature)] \(kind) lockstep violation: "
        + "swift-only=\(renderNameSet(onlySwift)) kotlin-only=\(renderNameSet(onlyKotlin))")
  }

  /// python's rendering of `sorted(set) or '∅'` — the violation shape is
  /// quoted in receipts, so the list form matches (`['a', 'b']` / `∅`).
  static func renderNameSet(_ names: [String]) -> String {
    names.isEmpty ? "∅" : pythonList(names)
  }

  static func pythonList(_ items: [String]) -> String {
    "[" + items.map(ManifestParser.pythonRepr).joined(separator: ", ") + "]"
  }
}
