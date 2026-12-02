// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// `duet doctor` — the declaration-vs-disk cross-check, two rows:
///
/// **[declarations]** — `.modaal/project.json` is the repo's declaration
/// layer: which app targets exist, on which platform, emitted from which
/// template, paired across platforms how. Nothing else validates it (the
/// byte gates read `parity/manifest.yaml`, never the declarations), so a
/// target claiming a template whose shape the repo does not have — or a
/// template name nothing models — stays green everywhere. Doctor reads the
/// declarations and answers: "this repo says X; here is what X implies;
/// here is what is on disk." This is the CLI's only `.modaal` consumer —
/// gate derivation stays manifest-only. A repo without the file keeps no
/// declaration layer, so the row has nothing to check there and reports
/// nothing; the [workers] row runs either way.
///
/// The two template-shape rows ask only where the manifest has evidence to
/// answer with: a manifest deriving BOTH lanes is either a per-feature
/// migration in progress (rows cross one at a time, so a Swift-templated
/// target sits beside a Kotlin lane for the whole window) or a twins repo
/// (each app runs its own core, one twin per side), and a manifest with no
/// features derives neither lane. Both states are silent. A target the
/// `migration` marker's `targets` names is silent too, single-lane or not:
/// the Android target grafted onto a migrating repo declares the Kotlin
/// shape before the first `kotlin:` row exists, and the app being migrated
/// keeps its own template until its shell swaps.
///
/// At `layout` 2 an app may name its `template` in the `apps` registry, and
/// its targets carry the same one. A registry whose apps differ in shape —
/// a Swift app beside an app with a Kotlin lane — has one manifest serving
/// both, so the shape rows are checked per app against its parts on disk
/// instead: a `duet-kmp` app has `apps/<id>/core`, the other templates' apps
/// have none unless they carry `migration`, and a `duet-kotlin-android` or
/// `duet-twins` app has `apps/<id>/android`. Which features an app contains
/// is the tree's own layout check, not this row.
///
/// A template outside the `duet-` namespace belongs to another toolchain: an
/// app or a target emitted from one gets no finding for its name and no
/// shape row. A `duet-` name this toolchain does not model is a finding.
///
/// A file with `schema: modaal.project/2.<minor>` lists `apps` at both
/// layouts (one app at `layout` 1), each app with its `targets`. A target
/// carries no template of its own: it has its app's, a variant's base app's.
/// An app carrying `migration` holds its targets out of the manifest's shape
/// rows and the platform rows, as the marker's targets are held in a file
/// without `schema`: the target its graft added has the destination's shape. The
/// layout-1 iOS spec is under the app's `settings.ios.xcodegenRoot`, else
/// `src-ios/App`.
///
/// **[workers]** — the worker-isolation lint: a `Working` conformer
/// (directly, via a refining protocol, or via a superclass) declared
/// `@unchecked Sendable` in non-test sources. The compiler cannot catch
/// this — under complete concurrency checking a `@MainActor` class is
/// already implicitly `Sendable`, so the redundant `@unchecked` stamp
/// compiles with no diagnostic while silencing the checking on every
/// worker that is NOT isolated. Test sources are out of scope: a test
/// double conforming to a `@MainActor` protocol infers isolation whatever
/// `Sendable` conformance it declares.
///
/// The lint reads text, not types, so its name resolution is textual:
/// declarations are matched by bare name across the whole scan (which is
/// what carries a conformance from the file declaring the seam protocol to
/// the file declaring the worker), and `extension Outer.Inner` attributes
/// to `Inner`. Two unrelated types sharing a name therefore share their
/// inheritance clauses; the finding names the file and line the `Working`
/// conformance came from, and says so outright when the name is declared
/// in more than one place.
///
/// Exit 0 with a scan summary when the rows are clean; exit 1 listing
/// findings otherwise. Doctor never rewrites anything.
enum Doctor {

  // MARK: - [declarations] — .modaal/project.json vs the manifest's shape

  /// The template names this toolchain models, with the repo shape each
  /// implies. Grows with the family's catalog; an unmodeled name in a
  /// declaration is a finding (the mis-declaration case: gates ran green
  /// for two specs with a nonexistent name in this field).
  static let knownTemplates: Set<String> = [
    "duet-kmp", "duet-kotlin-android", "duet-swift-ios", "duet-swift-scene", "duet-twins",
  ]

  /// Templates whose repo shape carries a Kotlin lane. The Swift ones are
  /// single-core Swift: pure SwiftPM, no Kotlin twin. `duet-kotlin-android`
  /// is single-core Kotlin: a JVM core and an Android app. `duet-twins`
  /// carries both: a Swift twin the iPhone app runs and a Kotlin twin the
  /// Android app runs.
  static let kotlinShapedTemplates: Set<String> = ["duet-kmp", "duet-kotlin-android", "duet-twins"]

  /// Templates with an Android target arm.
  static let androidCapableTemplates: Set<String> = ["duet-kmp", "duet-kotlin-android", "duet-twins"]

  /// Templates with an Apple (iOS or watchOS) target arm.
  static let appleCapableTemplates: Set<String> = [
    "duet-kmp", "duet-swift-ios", "duet-swift-scene", "duet-twins",
  ]

  /// Templates whose app has a Kotlin core at `apps/<id>/core` (`layout` 2).
  /// The other templates' apps have none, except while the app carries a
  /// `migration` marker: a crossing app has its core from its graft on.
  static let coreTemplates: Set<String> = ["duet-kmp"]

  /// Templates whose app has an Android host at `apps/<id>/android` that is
  /// not optional (`layout` 2). A `duet-kmp` app has one only when it targets
  /// Android, which its targets declare.
  static let hostTemplates: Set<String> = ["duet-kotlin-android", "duet-twins"]

  /// The `duet.flavor` values this toolchain models, in the order findings
  /// list them.
  static let knownFlavors = ["swift", "kmp", "kotlin", "twins"]

  /// What the declarations are checked against. `fileExists` takes a
  /// repo-relative path — injected so the checks stay pure.
  struct Geometry {
    /// The manifest derives a Kotlin lane — some feature declares a `kotlin:`
    /// path (`Manifest.androidDir`).
    var kotlinShaped: Bool
    /// The manifest derives a Swift lane — some feature declares a `swift:`
    /// path (`Manifest.swiftPackageDirs`). With both flags the repo is
    /// mid-migration, holds twins, or (`layout` 2) holds apps of both
    /// shapes; with neither it has no features yet.
    var swiftShaped: Bool
    var fileExists: (String) -> Bool
    /// A file's text by its path relative to the repo root; nil when the
    /// file is absent or not UTF-8. The rows that read a spec's target names
    /// or the Gradle settings file's includes give no finding on nil.
    var readFile: (String) -> String? = { _ in nil }
  }

  /// Findings for the declaration layer. `projectJSON` is the raw file
  /// content, nil when the file is absent — a repo that keeps no
  /// declaration layer, which produces no finding. Deny-nothing like every
  /// reader of this file: keys and targets the check has no name for
  /// produce no finding — only named keys with the wrong shape, and
  /// declarations whose implications the disk contradicts, are findings.
  static func declarationFindings(projectJSON: Data?, geometry: Geometry) -> [String] {
    let file = ".modaal/project.json"
    guard let projectJSON else { return [] }
    guard let root = try? JSONSerialization.jsonObject(with: projectJSON),
      let metadata = root as? [String: Any]
    else {
      return ["[declarations] \(file): not a JSON object"]
    }
    if let value = metadata["schema"] {
      guard let schema = value as? String, let major = schemaMajor(schema) else {
        return ["[declarations] \(file): `schema` is not '\(schemaPrefix)<major>.<minor>'"]
      }
      guard major == recordMajor else {
        return [
          "[declarations] \(file): `schema` is '\(schema)' — this toolchain models "
            + "\(schemaPrefix)\(recordMajor).x and files without `schema`"
        ]
      }
      return recordFindings(metadata, geometry: geometry)
    }

    var findings: [String] = []

    if let duet = metadata["duet"], !(duet is [String: Any]) {
      findings.append("[declarations] \(file): `duet` is not an object")
    }
    if let duet = metadata["duet"] as? [String: Any] {
      if let flavor = duet["flavor"] as? String, !knownFlavors.contains(flavor) {
        let modeled = knownFlavors.map { "'\($0)'" }
        findings.append(
          "[declarations] \(file): `duet.flavor` is '\(flavor)' — this toolchain models "
            + modeled.dropLast().joined(separator: ", ") + " and " + modeled[modeled.count - 1])
      }
      if let template = duet["template"] as? String, !knownTemplates.contains(template) {
        findings.append(
          "[declarations] \(file): `duet.template` names no template this toolchain models: '\(template)'")
      }
    }

    // The mid-migration marker's own targets: the app being migrated and the
    // target grafted onto it. Read-only, and deny-nothing like the rest of
    // this check — the marker's schema belongs to the tool that writes it.
    var migrationTargets: Set<String> = []
    if let migration = metadata["migration"] as? [String: Any],
      let markerTargets = migration["targets"] as? [String: Any]
    {
      for value in markerTargets.values {
        if let target = value as? String { migrationTargets.insert(target) }
      }
    }

    // `layout: 2`: an `apps` registry whose entries each have their own
    // Kotlin package or are a variant of another app; each templated target
    // names its app, and an app's iOS spec is apps/<id>/ios/xcodegen.yml (a
    // variant's, its base app's). A file without `layout` is layout 1.
    var layout = 1
    if let value = metadata["layout"] {
      if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
        number.doubleValue == Double(number.intValue)
      {
        layout = number.intValue
      } else {
        findings.append("[declarations] \(file): `layout` is not an integer")
      }
    }
    var apps: [String: [String: Any]] = [:]
    if layout == 2 {
      if let registry = metadata["apps"] as? [String: Any], !registry.isEmpty {
        for id in registry.keys.sorted() {
          guard let entry = registry[id] as? [String: Any] else {
            findings.append("[declarations] \(file): app '\(id)' is not an object")
            continue
          }
          apps[id] = entry
          findings += appTemplateFindings(id: id, entry: entry)
          let hasPackage = entry["kotlinPackage"] is String
          let base = entry["variantOf"] as? String
          if hasPackage == (base != nil) {
            findings.append(
              "[declarations] \(file): app '\(id)' needs exactly one of `kotlinPackage` and `variantOf`")
          }
        }
        for id in apps.keys.sorted() {
          if let base = apps[id]?["variantOf"] as? String {
            if apps[base] == nil {
              findings.append("[declarations] \(file): app '\(id)': `variantOf` names no app: '\(base)'")
            } else if apps[base]?["variantOf"] != nil {
              findings.append("[declarations] \(file): app '\(id)': a variant of a variant ('\(base)')")
            }
          }
        }
      } else {
        findings.append("[declarations] \(file): `layout` is 2 and `apps` is not a non-empty object")
      }
    } else if layout != 1 {
      findings.append("[declarations] \(file): `layout` is \(layout) — this toolchain models 1 and 2")
    }
    guard let targetsAny = metadata["targets"] else { return findings }
    guard let targets = targetsAny as? [String: Any] else {
      findings.append("[declarations] \(file): `targets` is not an object")
      return findings
    }

    let xcodegenRoot = metadata["xcodegen_root"] as? String ?? "src-ios/App"
    var templateByPair: [String: [String: [String]]] = [:]

    // A `layout` 2 registry whose apps differ in shape — some with a Kotlin
    // lane, some Swift-only — has a manifest whose lanes serve different
    // apps, so the manifest's shape answers for no one target: the shape rows
    // are checked per app instead, against the app's parts on disk (below).
    var shapes: Set<Bool> = []
    if layout == 2 {
      for case let entry as [String: Any] in targets.values {
        if let template = entry["template"] as? String, knownTemplates.contains(template) {
          shapes.insert(kotlinShapedTemplates.contains(template))
        }
      }
    }
    let mixedShapes = shapes.count > 1

    var templateByApp: [String: [String: [String]]] = [:]

    for name in targets.keys.sorted() {
      guard let entry = targets[name] as? [String: Any] else {
        findings.append("[declarations] \(file): target '\(name)' is not an object")
        continue
      }
      let platform = (entry["platform"] as? String)?
        .trimmingCharacters(in: .whitespaces) ?? ""
      if platform.isEmpty {
        findings.append("[declarations] \(file): target '\(name)' declares no `platform`")
      }
      let template = entry["template"] as? String
      if entry["template"] != nil, template == nil {
        findings.append("[declarations] \(file): target '\(name)': `template` is not a string")
      }
      if let pair = entry["pair"] {
        guard let pair = pair as? String, !pair.isEmpty else {
          findings.append(
            "[declarations] \(file): target '\(name)': `pair` is not a non-empty string")
          continue
        }
        guard let template else {
          findings.append(
            "[declarations] \(file): target '\(name)' declares `pair` without `template` — "
              + "`pair` is the cross-platform group id of template-emitted targets")
          continue
        }
        templateByPair[pair, default: [:]][template, default: []].append(name)
      }
      guard let template else { continue }  // unmarked target: not this row's jurisdiction
      var appID: String?
      if layout == 2 {
        if entry["pair"] != nil {
          findings.append(
            "[declarations] \(file): target '\(name)': `pair` is a layout-1 key (at `layout` 2 a target names its `app`)")
        }
        guard let app = entry["app"] as? String else {
          findings.append(
            "[declarations] \(file): target '\(name)' declares no `app` — at `layout` 2 each"
              + " templated target names its app in the `apps` registry")
          continue
        }
        guard apps[app] != nil else {
          findings.append(
            "[declarations] \(file): target '\(name)' names no app of the `apps` registry: '\(app)'")
          continue
        }
        appID = app
        let base = (apps[app]?["variantOf"] as? String) ?? app
        templateByApp[base, default: [:]][template, default: []].append(name)
        if let declared = (apps[app]?["template"] as? String) ?? (apps[base]?["template"] as? String),
          declared != template
        {
          findings.append(
            "[declarations] \(file): target '\(name)' declares '\(template)' and its app '\(app)'"
              + " declares '\(declared)' — an app's targets carry its template")
        }
      }

      guard knownTemplates.contains(template) else {
        if isDuetTemplateName(template) {
          findings.append(
            "[declarations] \(file): target '\(name)' names no template this toolchain models: "
              + "'\(template)' (models: \(knownTemplates.sorted().joined(separator: ", ")))")
        }
        continue  // another toolchain's target: no shape row
      }
      // The shape rows fire on evidence of the OTHER lane and only where the
      // manifest derives exactly one (see the type's doc comment): both lanes
      // is a migration window or a twins repo, neither is a repo with no
      // features, a marker-named target is the migration's own, and a
      // registry of mixed shapes is checked per app.
      let singleLane = geometry.kotlinShaped != geometry.swiftShaped
      let base = appID.map { (apps[$0]?["variantOf"] as? String) ?? $0 }
      findings += modeledTargetFindings(
        name: name, template: template, platform: platform,
        spec: base.map { "apps/\($0)/ios/xcodegen.yml" } ?? "\(xcodegenRoot)/xcodegen.yml",
        answerable: singleLane && !migrationTargets.contains(name) && !mixedShapes,
        geometry: geometry)
    }

    // A registry of mixed shapes: each app's parts on disk against its
    // template — the app's `template`, else the one its targets agree on. A
    // variant has no parts of its own and is checked as its base app.
    if mixedShapes {
      for id in apps.keys.sorted() where apps[id]?["variantOf"] == nil {
        let entry = apps[id] ?? [:]
        let agreed = templateByApp[id].flatMap { $0.count == 1 ? $0.keys.first : nil }
        guard let template = (entry["template"] as? String) ?? agreed else { continue }
        findings += appPartFindings(
          id: id, template: template, crossing: entry["migration"] != nil, geometry: geometry)
      }
    }

    for app in templateByApp.keys.sorted() {
      let byTemplate = templateByApp[app] ?? [:]
      guard byTemplate.count > 1 else { continue }
      let members = byTemplate.keys.sorted()
        .flatMap { template in (byTemplate[template] ?? []).map { "\($0) → '\(template)'" } }
        .joined(separator: ", ")
      findings.append(
        "[declarations] app '\(app)': targets disagree on `template` (\(members)) — "
          + "an app's targets are emitted from one template")
    }
    for pair in templateByPair.keys.sorted() {
      let byTemplate = templateByPair[pair] ?? [:]
      guard byTemplate.count > 1 else { continue }
      let members = byTemplate.keys.sorted()
        .flatMap { template in (byTemplate[template] ?? []).map { "\($0) → '\(template)'" } }
        .joined(separator: ", ")
      findings.append(
        "[declarations] pair '\(pair)': members disagree on `template` (\(members)) — "
          + "both members of a pair are emitted from one template")
    }
    return findings
  }

  // MARK: - [declarations] target keys at `schema` 2

  /// A JSON `true`: a boolean, not the number 1.
  static func isTrue(_ value: Any?) -> Bool {
    guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
    return number.boolValue
  }

  /// The shapes of a target row's `main`, `module` and `flavor`: `main` is
  /// `true` when present, `module` a non-empty string, and `flavor` a
  /// non-empty string on an Android target only.
  static func targetKeyFindings(name: String, entry: [String: Any], platform: String) -> [String] {
    let file = ".modaal/project.json"
    var findings: [String] = []
    if let value = entry["main"], !isTrue(value) {
      findings.append("[declarations] \(file): target '\(name)': `main` is not `true`")
    }
    if let value = entry["module"], ((value as? String)?.isEmpty ?? true) {
      findings.append("[declarations] \(file): target '\(name)': `module` is not a non-empty string")
    }
    if let value = entry["flavor"] {
      if (value as? String)?.isEmpty ?? true {
        findings.append("[declarations] \(file): target '\(name)': `flavor` is not a non-empty string")
      } else if !platform.isEmpty, platform.lowercased() != "android" {
        findings.append(
          "[declarations] \(file): target '\(name)': `flavor` on a platform '\(platform)' target "
            + "— a flavor names an Android product flavor")
      }
    }
    return findings
  }

  /// The target names an `xcodegen.yml` declares: the keys one level under
  /// its top-level `targets:`. Nil when the spec has no block-style
  /// `targets:` with at least one key, so a spec this reader cannot follow
  /// gives no finding.
  static func specTargetNames(_ text: String) -> Set<String>? {
    var names: Set<String> = []
    var inTargets = false
    var keyIndent: Int?
    for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
      let line = String(raw)
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
      let indent = line.prefix { $0 == " " }.count
      if indent == 0 {
        inTargets = line.range(of: #"^targets:\s*(#.*)?$"#, options: .regularExpression) != nil
        continue
      }
      guard inTargets else { continue }
      if keyIndent == nil { keyIndent = indent }
      guard indent == keyIndent, let colon = trimmed.firstIndex(of: ":") else { continue }
      var key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
      if key.count >= 2, let first = key.first, first == "\"" || first == "'", key.last == first {
        key = String(key.dropFirst().dropLast())
      }
      if !key.isEmpty { names.insert(key) }
    }
    return names.isEmpty ? nil : names
  }

  /// A Gradle project path with its leading colon: `app` and `:app` are one.
  static func gradlePath(_ module: String) -> String {
    let trimmed = module.trimmingCharacters(in: .whitespaces)
    return trimmed.hasPrefix(":") ? trimmed : ":" + trimmed
  }

  /// The project paths a Gradle settings file includes: each argument of
  /// `include(":a")`, `include(":a", ":b")` and `include ':a'`, line comments
  /// removed. Empty when the file includes nothing this reader follows.
  static func gradleIncludes(_ text: String) -> Set<String> {
    let stripped = text.split(separator: "\n", omittingEmptySubsequences: false)
      .map { line -> Substring in
        if let slash = line.range(of: "//") { return line[..<slash.lowerBound] }
        return line
      }
      .joined(separator: "\n")
    let ns = stripped as NSString
    let whole = NSRange(location: 0, length: ns.length)
    var arguments: [String] = []
    for pattern in [#"\binclude\s*\(([^)]*)\)"#, #"\binclude[ \t]+((?:["'][^"'\n]+["'][ \t]*,?[ \t]*)+)"#] {
      let regex = try! NSRegularExpression(pattern: pattern)
      for match in regex.matches(in: stripped, range: whole) {
        arguments.append(ns.substring(with: match.range(at: 1)))
      }
    }
    let quoted = try! NSRegularExpression(pattern: #"["']([^"']+)["']"#)
    var paths: Set<String> = []
    for argument in arguments {
      let range = NSRange(location: 0, length: (argument as NSString).length)
      for match in quoted.matches(in: argument, range: range) {
        paths.insert(gradlePath((argument as NSString).substring(with: match.range(at: 1))))
      }
    }
    return paths
  }

  /// The Gradle settings file at the record's Gradle root and its includes:
  /// the repository root at `layout` 2, `src-kmp/` else `src-android/` at
  /// `layout` 1. Nil when no settings file is readable or it includes
  /// nothing this reader follows.
  static func gradleSettings(layout: Int, geometry: Geometry) -> (file: String, includes: Set<String>)? {
    let roots = layout == 2 ? [""] : ["src-kmp/", "src-android/"]
    for root in roots {
      for name in ["settings.gradle.kts", "settings.gradle"] {
        let file = root + name
        guard let text = geometry.readFile(file) else { continue }
        let includes = gradleIncludes(text)
        return includes.isEmpty ? nil : (file, includes)
      }
    }
    return nil
  }

  // MARK: - [declarations] shared rows

  /// The `schema` value's prefix, and the major version this toolchain models.
  static let schemaPrefix = "modaal.project/"
  static let recordMajor = 2

  /// The major version of a `schema` value `modaal.project/<major>.<minor>`,
  /// nil when the value has another form.
  static func schemaMajor(_ schema: String) -> Int? {
    guard schema.hasPrefix(schemaPrefix) else { return nil }
    let parts = schema.dropFirst(schemaPrefix.count).split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 2, let major = Int(parts[0]), Int(parts[1]) != nil, major >= 0 else { return nil }
    return major
  }

  /// A template name in this toolchain's namespace. A name outside it is
  /// another toolchain's, and its app and targets get no row here.
  static func isDuetTemplateName(_ template: String) -> Bool { template.hasPrefix("duet-") }

  /// An app entry's `template`: a string, and a modeled one when it is in
  /// this toolchain's namespace.
  static func appTemplateFindings(id: String, entry: [String: Any]) -> [String] {
    let file = ".modaal/project.json"
    guard let value = entry["template"] else { return [] }
    guard let template = value as? String else {
      return ["[declarations] \(file): app '\(id)': `template` is not a string"]
    }
    guard !knownTemplates.contains(template), isDuetTemplateName(template) else { return [] }
    return [
      "[declarations] \(file): app '\(id)' names no template this toolchain models: "
        + "'\(template)' (models: \(knownTemplates.sorted().joined(separator: ", ")))"
    ]
  }

  /// The rows of one target emitted from a modeled template: the manifest's
  /// shape (when `answerable`), the platform's target arm (when `arms`), and
  /// the iOS spec at `spec`.
  static func modeledTargetFindings(
    name: String, template: String, platform: String, spec: String, answerable: Bool,
    arms: Bool = true, geometry: Geometry
  ) -> [String] {
    var findings: [String] = []
    let kotlinTemplate = kotlinShapedTemplates.contains(template)
    if kotlinTemplate, !geometry.kotlinShaped, answerable {
      findings.append(
        "[declarations] target '\(name)' declares '\(template)' but the parity manifest "
          + "derives no Kotlin lane")
    }
    if !kotlinTemplate, geometry.kotlinShaped, answerable {
      findings.append(
        "[declarations] target '\(name)' declares '\(template)' but the parity manifest "
          + "derives a Kotlin lane — that template's shape has none")
    }
    if arms, platform.lowercased() == "android", !androidCapableTemplates.contains(template) {
      findings.append(
        "[declarations] target '\(name)': platform 'Android' with template '\(template)' — "
          + "that template has no Android target shape")
    }
    let apple = ["ios", "watchos"].contains(platform.lowercased())
    if arms, apple, !appleCapableTemplates.contains(template) {
      findings.append(
        "[declarations] target '\(name)': platform '\(platform)' with template '\(template)' — "
          + "that template has no Apple target shape")
    }
    if platform.lowercased() == "ios", appleCapableTemplates.contains(template), !geometry.fileExists(spec) {
      findings.append("[declarations] target '\(name)' declares an iOS target but \(spec) is absent")
    }
    return findings
  }

  /// One app's parts on disk against its template (`layout` 2, a registry of
  /// mixed shapes). A template this toolchain does not model has no row.
  static func appPartFindings(id: String, template: String, crossing: Bool, geometry: Geometry)
    -> [String]
  {
    guard knownTemplates.contains(template) else { return [] }
    var findings: [String] = []
    let core = "apps/\(id)/core/build.gradle.kts"
    if coreTemplates.contains(template) {
      if !geometry.fileExists(core) {
        findings.append("[declarations] app '\(id)' declares '\(template)' but \(core) is absent")
      }
    } else if !crossing, geometry.fileExists(core) {
      findings.append(
        "[declarations] app '\(id)' declares '\(template)' but \(core) exists — that template's"
          + " app has no Kotlin core, and an app crossing to one carries `migration`")
    }
    let host = "apps/\(id)/android/build.gradle.kts"
    if hostTemplates.contains(template), !geometry.fileExists(host) {
      findings.append("[declarations] app '\(id)' declares '\(template)' but \(host) is absent")
    }
    return findings
  }

  // MARK: - [declarations] at `schema` 2

  /// The declaration rows of a file at `schema: modaal.project/2.<minor>`:
  /// `layout` 1 or 2, an `apps` object (one app at `layout` 1), each app with
  /// its `targets`. A target has its app's template, a variant's base app's.
  static func recordFindings(_ metadata: [String: Any], geometry: Geometry) -> [String] {
    let file = ".modaal/project.json"
    var findings: [String] = []

    guard let number = metadata["layout"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
      number.doubleValue == Double(number.intValue)
    else {
      return ["[declarations] \(file): `layout` is not an integer"]
    }
    let layout = number.intValue
    guard layout == 1 || layout == 2 else {
      return ["[declarations] \(file): `layout` is \(layout) — this toolchain models 1 and 2"]
    }
    guard let registry = metadata["apps"] as? [String: Any], !registry.isEmpty else {
      return ["[declarations] \(file): `apps` is not a non-empty object"]
    }
    if layout == 1, registry.count != 1 {
      findings.append(
        "[declarations] \(file): `layout` is 1 and `apps` holds \(registry.count) apps — "
          + "a layout-1 project holds one")
    }

    var apps: [String: [String: Any]] = [:]
    for id in registry.keys.sorted() {
      guard let entry = registry[id] as? [String: Any] else {
        findings.append("[declarations] \(file): app '\(id)' is not an object")
        continue
      }
      apps[id] = entry
      if layout == 2 {
        let name = (entry["name"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        if name.isEmpty {
          findings.append("[declarations] \(file): app '\(id)' declares no `name`")
        }
      }
      findings += appTemplateFindings(id: id, entry: entry)
      if entry["variantOf"] != nil, entry["template"] != nil {
        findings.append(
          "[declarations] \(file): app '\(id)' is a variant and declares `template` — "
            + "a variant has its base app's")
      }
      if let value = entry["targets"], !(value is [String: Any]) {
        findings.append("[declarations] \(file): app '\(id)': `targets` is not an object")
      }
      if let value = entry["migration"], !(value is [String: Any]) {
        findings.append("[declarations] \(file): app '\(id)': `migration` is not an object")
      }
    }
    for id in apps.keys.sorted() {
      guard let value = apps[id]?["variantOf"] else { continue }
      guard let base = value as? String else {
        findings.append("[declarations] \(file): app '\(id)': `variantOf` is not a string")
        continue
      }
      if apps[base] == nil {
        findings.append("[declarations] \(file): app '\(id)': `variantOf` names no app: '\(base)'")
      } else if apps[base]?["variantOf"] != nil {
        findings.append("[declarations] \(file): app '\(id)': a variant of a variant ('\(base)')")
      }
    }

    func baseID(_ id: String) -> String {
      guard let base = apps[id]?["variantOf"] as? String, apps[base] != nil else { return id }
      return base
    }
    func template(_ id: String) -> String? { apps[baseID(id)]?["template"] as? String }

    // Apps that differ in shape share one manifest: their shape rows are each
    // app's parts on disk, as at `layout` 2 in a file without `schema`.
    let shapes = Set(
      apps.keys.compactMap { template($0) }.filter { knownTemplates.contains($0) }
        .map { kotlinShapedTemplates.contains($0) })
    let mixedShapes = shapes.count > 1
    let singleLane = geometry.kotlinShaped != geometry.swiftShaped

    // The Gradle settings file's includes, read once: the repository root at
    // `layout` 2, `src-kmp/` (else `src-android/`) at `layout` 1.
    let settings = gradleSettings(layout: layout, geometry: geometry)
    var specTargets: [String: Set<String>?] = [:]

    var owners: [String: String] = [:]
    for id in apps.keys.sorted() {
      guard let targets = apps[id]?["targets"] as? [String: Any] else { continue }
      let base = baseID(id)
      let crossing = apps[base]?["migration"] != nil
      let spec: String
      if layout == 2 {
        spec = "apps/\(base)/ios/xcodegen.yml"
      } else {
        let settings = apps[base]?["settings"] as? [String: Any]
        let root = (settings?["ios"] as? [String: Any])?["xcodegenRoot"] as? String
        spec = "\(root ?? "src-ios/App")/xcodegen.yml"
      }
      // Another toolchain's app gets the key rows below and no row that
      // reads its files, as it gets no shape, platform or iOS spec row.
      let modeled = template(id).map { knownTemplates.contains($0) } ?? false
      var mains: [String: [String]] = [:]
      for name in targets.keys.sorted() {
        if let owner = owners[name] {
          findings.append(
            "[declarations] \(file): target '\(name)' is listed under apps '\(owner)' and '\(id)'")
          continue
        }
        owners[name] = id
        guard let entry = targets[name] as? [String: Any] else {
          findings.append("[declarations] \(file): target '\(name)' is not an object")
          continue
        }
        let platform = (entry["platform"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        if platform.isEmpty {
          findings.append("[declarations] \(file): target '\(name)' declares no `platform`")
        }
        findings += targetKeyFindings(name: name, entry: entry, platform: platform)
        if isTrue(entry["main"]), !platform.isEmpty {
          mains[platform, default: []].append(name)
          if modeled, ["ios", "watchos"].contains(platform.lowercased()) {
            if specTargets[spec] == nil {
              specTargets[spec] = geometry.readFile(spec).flatMap(specTargetNames)
            }
            if let declared = specTargets[spec] ?? nil, !declared.contains(name) {
              findings.append(
                "[declarations] target '\(name)' carries `main` but \(spec) declares no target '\(name)'")
            }
          }
        }
        if modeled, platform.lowercased() == "android", let module = entry["module"] as? String,
          let settings, !module.isEmpty
        {
          let path = gradlePath(module)
          if !settings.includes.contains(path) {
            findings.append(
              "[declarations] target '\(name)': `module` '\(path)' is not included by \(settings.file)")
          }
        }
        guard let template = template(id), knownTemplates.contains(template) else { continue }
        // A crossing app's targets are its migration's own: the target it
        // grafted has the destination's shape before the app's template moves.
        findings += modeledTargetFindings(
          name: name, template: template, platform: platform, spec: spec,
          answerable: singleLane && !crossing && !mixedShapes, arms: !crossing, geometry: geometry)
      }
      for platform in mains.keys.sorted() {
        guard let rows = mains[platform], rows.count > 1 else { continue }
        findings.append(
          "[declarations] \(file): app '\(id)': targets "
            + rows.map { "'\($0)'" }.joined(separator: ", ")
            + " each carry `main` for platform '\(platform)' — an app has one main target per platform")
      }
    }

    if mixedShapes, layout == 2 {
      for id in apps.keys.sorted() where apps[id]?["variantOf"] == nil {
        guard let template = template(id) else { continue }
        findings += appPartFindings(
          id: id, template: template, crossing: apps[id]?["migration"] != nil, geometry: geometry)
      }
    }
    return findings
  }

  // MARK: - [workers] — Working conformers stamped @unchecked Sendable

  /// One parsed declaration header: everything between the introducer
  /// keyword and the body's `{`, with the generic parameter list and any
  /// `where` clause stripped.
  struct Declaration {
    /// The declared type's own name: the last component of a dotted path,
    /// so `extension Outer.Inner` is `Inner` — the type the conformance is
    /// actually being added to.
    var name: String
    var line: Int
    /// Top-level entries of the inheritance clause, each reduced to its
    /// last dotted identifier with generic arguments and leading attributes
    /// stripped (`DuetShells.Working` → `Working`, `Store<S>` → `Store`,
    /// `@retroactive @unchecked Sendable` → `Sendable`).
    var conformances: [String]
    var declaresUncheckedSendable: Bool
    /// `extension` bodies add conformances to a type declared elsewhere, so
    /// they are not counted when reporting how many types share a name.
    var isExtension: Bool
  }

  private static let declarationRegex = try! NSRegularExpression(
    pattern: #"\b(class|struct|actor|enum|protocol|extension)\s+"#
      + #"([A-Za-z_][A-Za-z0-9_]*(?:\s*\.\s*[A-Za-z_][A-Za-z0-9_]*)*)"#)

  /// Parses declaration headers out of one source file. Textual on purpose
  /// — the lint runs on repos whose sources need not compile on this host.
  /// Line comments are stripped first (newlines kept, so reported lines are
  /// real); block comments and string literals are not modeled, matching
  /// the family's other source sweeps.
  static func declarations(inSource source: String) -> [Declaration] {
    let stripped = source.split(separator: "\n", omittingEmptySubsequences: false)
      .map { line -> Substring in
        if let slash = line.range(of: "//") { return line[..<slash.lowerBound] }
        return line
      }
      .joined(separator: "\n")

    var results: [Declaration] = []
    let ns = stripped as NSString
    for match in declarationRegex.matches(
      in: stripped, range: NSRange(location: 0, length: ns.length))
    {
      let introducer = ns.substring(with: match.range(at: 1))
      let name = lastComponent(ns.substring(with: match.range(at: 2)))
      let headerStart = match.range.location + match.range.length
      // Header runs to the body's `{` (or a `;`/end for bodiless protocols
      // in principle — every real declaration this lint targets has a body).
      var headerEnd = headerStart
      while headerEnd < ns.length {
        let ch = ns.character(at: headerEnd)
        if ch == UInt16(UnicodeScalar("{").value) { break }
        headerEnd += 1
      }
      var header = ns.substring(with: NSRange(location: headerStart, length: headerEnd - headerStart))
      header = strippingGenericParameters(header)
      if let whereRange = header.range(of: #"\bwhere\b"#, options: .regularExpression) {
        header = String(header[..<whereRange.lowerBound])
      }
      guard let colon = header.firstIndex(of: ":") else { continue }
      let clause = String(header[header.index(after: colon)...])

      var conformances: [String] = []
      var unchecked = false
      for part in splitTopLevelCommas(clause) {
        let entry = part.replacingOccurrences(
          of: #"\s+"#, with: " ", options: .regularExpression
        ).trimmingCharacters(in: .whitespaces)
        // Attributes lead the entry in any order: `@unchecked Sendable` and
        // `@retroactive @unchecked Sendable` are the same conformance.
        let (attributes, type) = splittingLeadingAttributes(entry)
        let identifier = lastComponent(type.split(separator: "<").first.map(String.init) ?? type)
        guard !identifier.isEmpty else { continue }
        if identifier == "Sendable" && attributes.contains("unchecked") { unchecked = true }
        conformances.append(identifier)
      }
      let line = ns.substring(to: match.range.location)
        .reduce(into: 1) { if $1 == "\n" { $0 += 1 } }
      results.append(
        Declaration(
          name: name, line: line, conformances: conformances,
          declaresUncheckedSendable: unchecked, isExtension: introducer == "extension"))
    }
    return results
  }

  /// The last dotted component of a type reference, whitespace trimmed:
  /// `DuetShells.Working` → `Working`, `Outer . Inner` → `Inner`.
  private static func lastComponent(_ reference: String) -> String {
    let last = reference.split(separator: ".").last.map(String.init) ?? reference
    return last.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Splits `@retroactive @unchecked Sendable` into (`["retroactive",
  /// "unchecked"]`, `"Sendable"`). Attribute arguments are consumed with the
  /// attribute (`@available(*, deprecated) Foo`), so what remains is the
  /// type reference.
  private static func splittingLeadingAttributes(
    _ entry: String
  ) -> (attributes: Set<String>, type: String) {
    var attributes: Set<String> = []
    var rest = Substring(entry)
    while rest.hasPrefix("@") {
      let afterAt = rest.dropFirst()
      let name = afterAt.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
      guard !name.isEmpty else { break }
      attributes.insert(String(name))
      rest = afterAt.dropFirst(name.count).drop { $0 == " " }
      if rest.hasPrefix("(") {
        var depth = 0
        var index = rest.startIndex
        while index < rest.endIndex {
          if rest[index] == "(" { depth += 1 }
          if rest[index] == ")" {
            depth -= 1
            if depth == 0 { index = rest.index(after: index); break }
          }
          index = rest.index(after: index)
        }
        rest = rest[index...].drop { $0 == " " }
      }
    }
    return (attributes, String(rest).trimmingCharacters(in: .whitespaces))
  }

  private static func strippingGenericParameters(_ header: String) -> String {
    var out = ""
    var depth = 0
    for ch in header {
      if ch == "<" { depth += 1; continue }
      if ch == ">" { if depth > 0 { depth -= 1 }; continue }
      if depth == 0 { out.append(ch) }
    }
    return out
  }

  private static func splitTopLevelCommas(_ text: String) -> [String] {
    var parts: [String] = []
    var current = ""
    var depth = 0
    for ch in text {
      switch ch {
      case "<", "(", "[": depth += 1; current.append(ch)
      case ">", ")", "]": depth = max(0, depth - 1); current.append(ch)
      case "," where depth == 0:
        parts.append(current)
        current = ""
      default: current.append(ch)
      }
    }
    if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      parts.append(current)
    }
    return parts
  }

  /// The lint over a set of already-read sources. `Working`-implication is
  /// closed transitively over the scanned declarations: a protocol refining
  /// `Working`, a class subclassing a worker, or an extension adding the
  /// conformance all mark the name — that is how the reference repos'
  /// workers actually conform (seam protocols like `LocationWorking`).
  static func workerFindings(files: [(path: String, source: String)]) -> [String] {
    var declarationsByFile: [(path: String, decls: [Declaration])] = []
    var conformances: [String: Set<String>] = [:]
    for (path, source) in files {
      let decls = declarations(inSource: source)
      declarationsByFile.append((path, decls))
      for decl in decls {
        conformances[decl.name, default: []].formUnion(decl.conformances)
      }
    }

    var workingImplying: Set<String> = ["Working"]
    var changed = true
    while changed {
      changed = false
      for (name, bases) in conformances
      where !workingImplying.contains(name) && !bases.isDisjoint(with: workingImplying) {
        workingImplying.insert(name)
        changed = true
      }
    }

    // Where each name's Working conformance was declared, and how many
    // types carry the name — both go into the finding, so a reader never
    // has to re-derive the chain or guess at a name collision.
    var conformanceSites: [String: [(base: String, path: String, line: Int)]] = [:]
    var typeSites: [String: [String]] = [:]
    for (path, decls) in declarationsByFile {
      for decl in decls {
        if !decl.isExtension { typeSites[decl.name, default: []].append("\(path):\(decl.line)") }
        guard let base = decl.conformances.first(where: { workingImplying.contains($0) })
        else { continue }
        conformanceSites[decl.name, default: []].append((base, path, decl.line))
      }
    }
    for name in conformanceSites.keys {
      conformanceSites[name]?.sort { ($0.path, $0.line) < ($1.path, $1.line) }
    }
    for name in typeSites.keys { typeSites[name]?.sort() }

    var findings: [String] = []
    for (path, decls) in declarationsByFile {
      for decl in decls
      where decl.declaresUncheckedSendable && workingImplying.contains(decl.name)
        && decl.name != "Working"
      {
        let sites = conformanceSites[decl.name] ?? []
        let here = sites.first { $0.path == path && $0.line == decl.line }
        var via = ""
        if let here {
          via = " (via '\(here.base)')"
        } else if let elsewhere = sites.first {
          via = " (via '\(elsewhere.base)', declared at \(elsewhere.path):\(elsewhere.line))"
        }
        var collision = ""
        let declarations = typeSites[decl.name] ?? []
        if declarations.count > 1 {
          collision =
            " '\(decl.name)' is declared in \(declarations.count) places "
            + "(\(declarations.joined(separator: ", "))); this lint matches declarations by "
            + "bare name, so confirm the conformance above is this one's."
        }
        findings.append(
          "[workers] \(path):\(decl.line): '\(decl.name)' conforms to Working\(via) and is "
            + "declared '@unchecked Sendable' — the stamp silences the isolation checking the "
            + "worker rule relies on (see docs/workers.md in the duet framework); isolate the "
            + "worker (@MainActor, or prove Sendable) instead.\(collision)")
      }
    }
    return findings.sorted()
  }

  /// Directories never scanned: build products, package checkouts, tool
  /// state. A directory component ending in `Tests` marks test sources —
  /// out of the lint's scope wherever the target puts them (`Tests/`,
  /// `Sources/<Name>Tests/`).
  static let skippedDirs: Set<String> = [
    ".build", ".swiftpm", ".index-build", ".gradle", ".git", "build",
    "DerivedData", "checkouts", "Pods", "node_modules", ".runs", ".duet-family",
  ]

  static func isScannedDirectory(_ name: String) -> Bool {
    !skippedDirs.contains(name) && !name.hasSuffix("Tests")
  }

  // MARK: - I/O wrapper

  static func run(repo: Repo, options: Options) throws -> Int32 {
    let manifest = try Manifest.load(repo: repo)
    let projectJSONURL = repo.root.appendingPathComponent(".modaal/project.json")
    let projectJSON = try? Data(contentsOf: projectJSONURL)
    let geometry = Geometry(
      kotlinShaped: manifest.androidDir != nil,
      swiftShaped: !manifest.swiftPackageDirs.isEmpty,
      fileExists: { relative in
        FileManager.default.fileExists(
          atPath: repo.root.appendingPathComponent(relative).path)
      },
      readFile: { relative in
        try? String(contentsOf: repo.root.appendingPathComponent(relative), encoding: .utf8)
      })
    let declarationRows = declarationFindings(projectJSON: projectJSON, geometry: geometry)

    var sources: [(path: String, source: String)] = []
    if let enumerator = FileManager.default.enumerator(
      at: repo.root, includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles])
    {
      for case let url as URL in enumerator {
        let name = url.lastPathComponent
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
          if !isScannedDirectory(name) { enumerator.skipDescendants() }
          continue
        }
        guard name.hasSuffix(".swift") else { continue }
        guard let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        sources.append((Lanes.relativePath(url, in: repo), source))
      }
    }
    sources.sort { $0.path < $1.path }
    let workerRows = workerFindings(files: sources)

    let findings = declarationRows + workerRows
    let targetsChecked = targetCount(projectJSON: projectJSON)

    if options.json {
      Lanes.emitJSON([
        "status": findings.isEmpty ? "passed" : "failed",
        "findings": findings,
        "declarations": projectJSON == nil ? "absent" : "present",
        "targetsChecked": targetsChecked,
        "swiftSourcesScanned": sources.count,
      ])
      return findings.isEmpty ? 0 : 1
    }
    if findings.isEmpty {
      let declarations =
        projectJSON == nil
        ? "no .modaal/project.json, no target declarations to check"
        : "\(targetsChecked) target declaration(s)"
      print(
        "duet doctor: PASS — \(declarations), "
          + "\(sources.count) Swift source file(s) scanned")
      return 0
    }
    print("duet doctor: FAIL")
    for finding in findings { print("  ✗ \(finding)") }
    print("duet doctor: \(findings.count) finding(s)")
    return 1
  }

  /// The target declarations: the top-level `targets`, or at `schema` 2 the
  /// targets listed under the apps.
  static func targetCount(projectJSON: Data?) -> Int {
    guard let projectJSON,
      let root = try? JSONSerialization.jsonObject(with: projectJSON),
      let metadata = root as? [String: Any]
    else { return 0 }
    if metadata["schema"] != nil {
      let apps = (metadata["apps"] as? [String: Any]) ?? [:]
      return apps.values.reduce(0) { count, entry in
        count + (((entry as? [String: Any])?["targets"] as? [String: Any])?.count ?? 0)
      }
    }
    return (metadata["targets"] as? [String: Any])?.count ?? 0
  }
}
