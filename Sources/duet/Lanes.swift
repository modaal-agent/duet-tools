// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import Foundation

/// Subprocess plumbing + the `duet verify` and `duet record` commands.
enum Lanes {
  struct ProcessResult {
    let exitCode: Int32
    let logURL: URL
    let seconds: Double
  }

  /// Where the CLI writes its lane logs and other scratch files: `$TMPDIR` when
  /// the variable is set and not empty, else the user's temporary directory.
  /// Foundation's temporary directory on macOS is the per-user folder whatever
  /// `$TMPDIR` says, and a sandbox that allows writes only under `$TMPDIR`
  /// refuses a file there.
  static func scratchDirectory(
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> URL {
    if let tmpdir = environment["TMPDIR"], !tmpdir.isEmpty {
      return URL(fileURLWithPath: tmpdir, isDirectory: true)
    }
    return FileManager.default.temporaryDirectory
  }

  /// Creates `url` empty, or empties it, and opens it for writing. The file is
  /// created with a plain write: Foundation stages an atomic write, and
  /// `FileManager.createFile`, in the user's temporary directory whatever the
  /// target's directory is, and a sandbox that allows writes only under
  /// `$TMPDIR` refuses that staging file.
  static func openScratchFile(_ url: URL) throws -> FileHandle {
    try Data().write(to: url)
    return try FileHandle(forWritingTo: url)
  }

  /// Launches a process with output captured to a log file. `wait: false` returns
  /// immediately (caller pairs it with `finish`).
  static func launch(
    _ arguments: [String], cwd: URL, extraEnv: [String: String] = [:], logName: String
  ) throws -> (Process, URL, Date) {
    let logURL = scratchDirectory()
      .appendingPathComponent("duet-\(logName)-\(ProcessInfo.processInfo.processIdentifier).log")
    let handle = try openScratchFile(logURL)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = arguments
    process.currentDirectoryURL = cwd
    var environment = ProcessInfo.processInfo.environment
    for (key, value) in extraEnv { environment[key] = value }
    process.environment = environment
    process.standardOutput = handle
    process.standardError = handle
    // Lane children must never read the interactive terminal: the Gradle daemon
    // client forwards stdin, and a TTY read from a background process group stops
    // the whole client JVM (SIGTTIN) AFTER "BUILD SUCCESSFUL" — a dual-lane
    // `verify` from a real terminal then hangs in waitUntilExit forever. /dev/null
    // gives every lane instant EOF, which is also what CI provides.
    process.standardInput = FileHandle.nullDevice
    let start = Date()
    try process.run()
    return (process, logURL, start)
  }

  static func finish(_ triple: (Process, URL, Date)) -> ProcessResult {
    let (process, logURL, start) = triple
    process.waitUntilExit()
    return ProcessResult(
      exitCode: process.terminationStatus, logURL: logURL,
      seconds: Date().timeIntervalSince(start))
  }

  /// The Gradle lane needs a JAVA_HOME to *configure* even the JVM-only test
  /// task, so a caller that has none gets one resolved here.
  ///
  /// The probe asks `/usr/libexec/java_home` for `21+` rather than `21`. A bare
  /// major selects that major exactly, and 21 is the floor this lane
  /// configures on, not the JVM a repo's own modules ask for — a multiplatform
  /// repo declaring `jvmToolchain(25)` needs the daemon on 25, because the
  /// daemon is what starts the compile workers, KSP's included, and a
  /// processor jar built for a newer class-file major fails to load on an
  /// older one with `UnsupportedClassVersionError`. `21+` selects the newest
  /// installed JDK at or above the floor. A repo that wants a specific JVM
  /// states it in `gradle/gradle-daemon-jvm.properties`, which Gradle reads
  /// ahead of this value.
  ///
  /// The Android SDK location is repo/machine config, not toolchain config —
  /// Gradle reads `<android>/local.properties` (sdk.dir) or the caller's
  /// ANDROID_HOME itself; the CLI adds neither.
  static func gradleEnvironment() -> [String: String] {
    var env: [String: String] = [:]
    let current = ProcessInfo.processInfo.environment
    if current["JAVA_HOME"] == nil {
      let probe = Process()
      probe.executableURL = URL(fileURLWithPath: "/usr/libexec/java_home")
      probe.arguments = ["-v", "21+"]
      let pipe = Pipe()
      probe.standardOutput = pipe
      probe.standardError = FileHandle.nullDevice
      if (try? probe.run()) != nil {
        probe.waitUntilExit()
        if probe.terminationStatus == 0,
          let data = try? pipe.fileHandleForReading.readToEnd(),
          let home = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
          !home.isEmpty
        {
          env["JAVA_HOME"] = home
        }
      }
    }
    return env
  }

  // MARK: - Reports

  static func clearReports(_ repo: Repo) {
    try? FileManager.default.removeItem(at: repo.runsDir)
  }

  /// All fixture reports written by the runners this run, `[platform: [report]]`.
  static func readReports(_ repo: Repo) -> [[String: Any]] {
    var reports: [[String: Any]] = []
    for platform in (try? FileManager.default.contentsOfDirectory(atPath: repo.runsDir.path)) ?? [] {
      let dir = repo.runsDir.appendingPathComponent(platform)
      for file in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
      where file.hasSuffix(".json") {
        if let data = try? Data(contentsOf: dir.appendingPathComponent(file)),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
          reports.append(object)
        }
      }
    }
    return reports.sorted {
      (($0["fixture"] as? String) ?? "") < (($1["fixture"] as? String) ?? "")
    }
  }

  /// Failures carry their own runner-rendered block (`rendered`) — the CLI prints it
  /// verbatim and only tags the platform on the header line. One formatter per
  /// platform (the runners'), zero here.
  static func renderedText(failure: [String: Any], of report: [String: Any]) -> String {
    let platform = report["platform"] as? String ?? "?"
    guard let text = failure["rendered"] as? String, !text.isEmpty else {
      let fixture = report["fixture"] as? String ?? "?"
      let kind = failure["kind"] as? String ?? "?"
      return "✗ '\(fixture)' — \(kind) (report has no rendered block — older runner?)   [\(platform)]"
    }
    guard let newline = text.firstIndex(of: "\n") else {
      return "\(text)   [\(platform)]"
    }
    return text.replacingCharacters(in: newline..<newline, with: "   [\(platform)]")
  }

  static func failedReports(_ reports: [[String: Any]]) -> [[String: Any]] {
    reports.filter { ($0["status"] as? String) == "failed" }
  }

  /// Failure lines mined from a red lane's log — the no-fixture-report path's
  /// pointer to WHAT failed, not just where the log is. A fixed tail can scroll
  /// past the one line that names the failing test (it did, in the first adopter
  /// CI run under this shape: "97 tests, 1 failure" with the row's name
  /// unrecoverable from the output). Matched per line, one shape per toolchain
  /// the lanes run:
  ///   XCTest row:      Test Case '-[Suite test]' failed (0.019 seconds).
  ///   XCTest detail /
  ///   swiftc error:    /path/File.swift:42: error: …
  ///   swift-testing:   ✘ Test "x" recorded an issue …
  ///   Swift trap:      Fatal error: …
  ///   Gradle test row: com.example.FooTest > bar FAILED
  ///   Gradle task /
  ///   build:           > Task :x:test FAILED · FAILURE: Build failed · BUILD FAILED in …
  ///   kotlinc:         e: file:///…/Foo.kt:12:3 …
  /// Suite-level "failed at" lines are deliberately not matched — the case line
  /// names the row; the suite line is noise. Capped: this is a pointer into the
  /// log, not a replacement for it.
  static func failureLines(inLogAt url: URL, cap: Int = 40) -> [String] {
    guard let log = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    let markers = ["' failed (", ": error:", "✘", "Fatal error", " FAILED", "FAILURE:"]
    var found: [String] = []
    var elided = 0
    for line in log.split(separator: "\n") {
      let text = String(line)
      guard markers.contains(where: { text.contains($0) }) || text.hasPrefix("e: ") else {
        continue
      }
      if found.count < cap { found.append(text) } else { elided += 1 }
    }
    if elided > 0 { found.append("… +\(elided) more failure line(s) — see the log") }
    return found
  }

  // MARK: - Commands

  /// The lane flags against the lanes the RUN derives — the manifest's when
  /// unscoped, the named feature's when scoped. A flag naming a lane this run
  /// has none of is a meta-error, not a silent green: with both lanes skipped
  /// the coverage gate expects nothing and the run reports PASS having
  /// replayed nothing.
  static func laneFlagMismatch(
    swiftOnly: Bool, kotlinOnly: Bool, swiftLane: Bool, kotlinLane: Bool, scope: String?
  ) -> String? {
    let subject = scope.map { "feature '\($0)' declares no" } ?? "the manifest declares no"
    let flag = scope.map { " --feature \($0)" } ?? ""
    if kotlinOnly, !kotlinLane {
      return "--kotlin-only\(flag): \(subject) `kotlin:` path — there is no Kotlin lane to run"
    }
    if swiftOnly, !swiftLane {
      return "--swift-only\(flag): \(subject) `swift:` path — there is no Swift lane to run"
    }
    return nil
  }

  /// `duet verify [--feature X] [--swift-only|--kotlin-only] [--json]`
  static func run(repo: Repo, options: Options) throws -> Int32 {
    let start = Date()
    // Loading the manifest IS the meta-check (lockstep-lint --json) — a stale
    // manifest makes lane results unreliable, so a lint failure stops here.
    let manifest = try Manifest.load(repo: repo)
    if !manifest.lintOK {
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": manifest.lintErrors])
      } else {
        print("lockstep-lint: FAIL")
        for error in manifest.lintErrors { print("  ✗ \(error)") }
        print("duet verify: FAIL (meta-checks) — not running platform lanes")
      }
      return 1
    }
    // The host-lane rule, toolchain-owned (HostLane.swift): what a gated unit
    // RESOLVES, on both build systems — a lane result over a leaky graph is
    // sitting on toolchain surface the gate does not test, so this stops the
    // run exactly like a lint failure.
    let hostLaneErrors = HostLane.check(repo: repo, manifest: manifest)
    if !hostLaneErrors.isEmpty {
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": hostLaneErrors])
      } else {
        print("host-lane check: FAIL")
        for error in hostLaneErrors { print("  ✗ \(error)") }
        print("duet verify: FAIL (meta-checks) — not running platform lanes")
      }
      return 1
    }
    // The spec↔fixture cross-reference (graduated spec-fixture-lint): the
    // prose one-pagers must track the corpus. Applies only to repos carrying
    // parity/feature-specs/ — the adopter's opt-in to the prose discipline.
    if let specErrors = SpecFixtureLint.check(repo: repo, manifest: manifest),
      !specErrors.isEmpty
    {
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": specErrors])
      } else {
        print("spec-fixture check: FAIL")
        for error in specErrors { print("  ✗ \(error)") }
        print("duet verify: FAIL (meta-checks) — not running platform lanes")
      }
      return 1
    }
    // The lane-task shape lint — advisory, never a failure: a repo's
    // own automation naming fewer lane tasks than the manifest derives is how
    // a migration silently stops running migrated modules' suites.
    let laneTaskWarnings = LaneTaskLint.warnings(repo: repo, manifest: manifest)
    if !options.json {
      print("duet verify: meta-checks ok")
      for warning in laneTaskWarnings { print("  ⚠ lane-task shape: \(warning)") }
    }
    let feature = try options.resolveFeature(in: manifest)
    let flagMismatch = laneFlagMismatch(
      swiftOnly: options.swiftOnly, kotlinOnly: options.kotlinOnly,
      swiftLane: feature.map { !$0.swiftSource.isEmpty } ?? !manifest.swiftPackageDirs.isEmpty,
      kotlinLane: feature.map(\.hasKotlinLane) ?? (manifest.androidDir != nil),
      scope: feature?.name)
    if let flagMismatch {
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": [flagMismatch]])
      } else {
        print("duet verify: FAIL — \(flagMismatch)")
      }
      return 1
    }
    clearReports(repo)

    var swiftResults: [(package: String, result: ProcessResult)] = []
    var kotlinResult: ProcessResult?
    var swiftLaunches: [(package: String, launch: (Process, URL, Date))] = []
    var kotlinLaunch: (Process, URL, Date)?

    if !options.kotlinOnly {
      // One host lane per package root, all in parallel (subtree re-cuts
      // spread the features across packages); a scoped run needs only the
      // feature's own root. Reports land in the shared parity/.runs dir, so the
      // coverage gate below is package-agnostic.
      let roots: [URL]
      if let feature = feature {
        if feature.swiftSource.isEmpty {
          // Mid-migration coexistence: a migrated feature declares no `swift:`
          // twin — its only host lane is the Kotlin one, so a scoped run skips
          // the Swift lane instead of failing to derive a root for it.
          roots = []
        } else if let own = manifest.swiftPackageDir(of: feature) {
          roots = [own]
        } else {
          print("duet verify: cannot derive the Swift package root for '\(feature.name)'")
          return 1
        }
      } else {
        roots = manifest.swiftPackageDirs
      }
      for root in roots {
        var arguments = ["swift", "test"]
        if let target = feature?.swiftTestTarget {
          arguments += ["--filter", target]
        }
        let package = relativePath(root, in: repo)
        swiftLaunches.append(
          (package, try launch(arguments, cwd: root, logName: "swift-\(root.lastPathComponent)")))
      }
    }
    // A Swift-only manifest derives no Kotlin lane (androidDir nil), and a
    // scoped run whose feature has no Kotlin twin derives no task — the
    // mirror of the empty-roots skip above (`Manifest.gradleTasks(scope:)`).
    let kotlinTasks = verifyGradleTasks(repo: repo, manifest: manifest, scope: feature)
    if !options.swiftOnly, let androidDir = manifest.androidDir, !kotlinTasks.isEmpty {
      let tasks = kotlinTasks
      // --rerun: an up-to-date Gradle test task would silently skip the replays and
      // write no reports — a "PASS" that verified nothing (caught by the coverage
      // check below, but rerunning is the correct behavior for a verification tool).
      // It is a TASK option (binds to the task named right before it), not a build
      // flag — a mixed tree names one lane task per module shape, and each needs
      // its own --rerun or the earlier one stays UP-TO-DATE and writes no reports
      // into the parity/.runs directory this run just wiped.
      kotlinLaunch = try launch(
        ["./gradlew"] + tasks.flatMap { [$0, "--rerun"] } + ["--console=plain"],
        cwd: androidDir,
        extraEnv: gradleEnvironment(), logName: "kotlin")
    }
    // Lanes stream to their log files, not the console — say so before waiting,
    // else a stalled lane is an undiagnosable blank screen. (A zero-feature
    // manifest launches nothing — no dangling logs line.)
    if !options.json {
      var running: [String] = []
      for entry in swiftLaunches { running.append("swift[\(entry.package)] \(entry.launch.1.path)") }
      if let launch = kotlinLaunch { running.append("kotlin \(launch.1.path)") }
      if !running.isEmpty {
        print("duet verify: lanes running — logs: \(running.joined(separator: " · "))")
      }
    }
    for entry in swiftLaunches { swiftResults.append((entry.package, finish(entry.launch))) }
    if let launch = kotlinLaunch { kotlinResult = finish(launch) }

    let reports = readReports(repo)
    let failed = failedReports(reports)
    let elapsed = Date().timeIntervalSince(start)

    // Coverage gate: every expected fixture must have reported on every requested
    // platform — a lane that "passed" without replaying is a failure, not a pass.
    // Unscoped runs expect the chain fixtures too.
    var expectedFixtures = (feature.map { [$0] } ?? manifest.features)
      .flatMap { $0.fixtures }
    if feature == nil { expectedFixtures += manifest.chains }
    var missing: [String] = []
    for fixture in expectedFixtures {
      for platform in ["swift", "kotlin"] {
        // A single-source repo has one lane: no `swift:` twins (KMP flavor)
        // means the swift half of the gate doesn't apply; no `kotlin:` paths
        // (Swift-only flavor) means the kotlin half doesn't — flag or no flag.
        if platform == "swift" && (options.kotlinOnly || manifest.swiftPackageDirs.isEmpty) {
          continue
        }
        if platform == "kotlin" && (options.swiftOnly || manifest.androidDir == nil) {
          continue
        }
        // Mid-migration coexistence: a fixture owned by a feature with only one
        // declared side reports from that side's lane only (no `swift:` twin →
        // Kotlin lane; no Kotlin lane — empty or `pending` — → Swift lane).
        if platform == "swift",
          let owner = manifest.feature(forFixture: fixture), owner.swiftSource.isEmpty
        {
          continue
        }
        if platform == "kotlin",
          let owner = manifest.feature(forFixture: fixture), !owner.hasKotlinLane
        {
          continue
        }
        // Chain rows follow their participants (0.4.0): a chain expects a
        // Swift-lane row only while EVERY participant feature still has a
        // `swift:` twin — the aggregator's chain scenario cannot compile a
        // retired twin's reducer, so its authoring retires with the twin and
        // the committed fixture is frozen bytes (Kotlin replay + the protocol
        // lane keep gating it) until the chain corpus itself ports. The
        // participant set is the fixture's own `initialStates` keys — the
        // same derivation the spec↔fixture meta-check uses.
        if platform == "swift", manifest.chains.contains(fixture),
          chainParticipants(of: fixture, in: repo).contains(where: { participant in
            manifest.features.first { $0.name == participant }?.swiftSource.isEmpty == true
          })
        {
          continue
        }
        // The kotlin mirror of the participant rule: a chain expects a
        // kotlin-lane row only while every participant has a Kotlin lane.
        if platform == "kotlin", manifest.chains.contains(fixture),
          chainParticipants(of: fixture, in: repo).contains(where: { participant in
            manifest.features.first { $0.name == participant }?.hasKotlinLane == false
          })
        {
          continue
        }
        if !reports.contains(where: {
          ($0["fixture"] as? String) == fixture && ($0["platform"] as? String) == platform
        }) {
          missing.append("\(fixture) [\(platform)]")
        }
      }
    }

    let laneFailed =
      swiftResults.contains { $0.result.exitCode != 0 }
      || (kotlinResult.map { $0.exitCode != 0 } ?? false)
      || !missing.isEmpty

    // What this run makes NO claim about — silence reads as coverage,
    // so the gate names its own boundary: build units outside the manifest and
    // the protocol lane. Scoped runs state their scope instead.
    let coverage: Inventory.Coverage? = feature == nil
      ? Inventory.coverage(repo: repo, manifest: manifest) : nil

    if options.json {
      var lanes: [String: Any] = [:]
      if !swiftResults.isEmpty {
        // One entry per package root (an array since the multi-package layout).
        lanes["swift"] = swiftResults.map { entry in
          var lane: [String: Any] = [
            "package": entry.package, "exit": Int(entry.result.exitCode),
            "seconds": entry.result.seconds, "log": entry.result.logURL.path,
          ]
          if entry.result.exitCode != 0 {
            lane["failureLines"] = failureLines(inLogAt: entry.result.logURL)
          }
          return lane
        }
      }
      if let result = kotlinResult {
        var lane: [String: Any] = [
          "exit": Int(result.exitCode), "seconds": result.seconds, "log": result.logURL.path,
        ]
        if result.exitCode != 0 {
          lane["failureLines"] = failureLines(inLogAt: result.logURL)
        }
        lanes["kotlin"] = lane
      }
      var payload: [String: Any] = [
        "status": laneFailed ? "failed" : "passed",
        "elapsedSeconds": elapsed,
        "lanes": lanes,
        "missingReports": missing,
        "reports": reports,
        "warnings": laneTaskWarnings,
      ]
      if let coverage {
        payload["notCovered"] = [
          "gradleModules": coverage.gradleModulesOutsideManifest,
          "swiftPackages": coverage.swiftPackagesOutsideManifest,
          "lanes": ["the protocol lane (duet protocol-run)"],
        ] as [String: Any]
      }
      emitJSON(payload)
      return laneFailed ? 1 : 0
    }

    if swiftResults.isEmpty {
      print("  - swift  lane skipped")
    } else {
      for entry in swiftResults {
        let mark = entry.result.exitCode == 0 ? "✓" : "✗"
        print(
          "  \(mark) swift  \(entry.package) (\(String(format: "%.1f", entry.result.seconds))s)")
      }
    }
    if let result = kotlinResult {
      let mark = result.exitCode == 0 ? "✓" : "✗"
      print("  \(mark) kotlin lane (\(String(format: "%.1f", result.seconds))s)")
    } else {
      print("  - kotlin lane skipped")
    }

    let passedCount = reports.count - failed.count
    print("duet verify: \(passedCount)/\(reports.count) fixture report(s) passed")
    if feature == nil, manifest.featuresBlockEmpty {
      print(
        "note: no features declared — nothing to replay;"
          + " the lanes engage with the first manifest entry")
    }
    if !missing.isEmpty {
      print("✗ missing fixture report(s) — lane ran but did not replay these:")
      for entry in missing { print("    \(entry)") }
      // The two platforms miss for different reasons — name the fix, not just the
      // gap (the Swift scenario replays its leaves itself; Kotlin needs the
      // per-leaf @Test convention).
      if missing.contains(where: { $0.hasSuffix("[kotlin]") }) {
        print("  fix [kotlin]: every Branch leaf needs its own replay method — add")
        print("      `@Test fun <leaf>Leaf() = replay(\"<feature>.<leaf>\")` to the feature's")
        print("      <Feature>GoldenTest.kt (chains: the chain fixture tests, e.g. ChainFixtureTest.kt)")
      }
      if missing.contains(where: { $0.hasSuffix("[swift]") }) {
        print("  fix [swift]: the scenario did not replay this leaf — check the Branch exists")
        print("      in the scenario, then `duet record --feature <feature>` and re-run")
      }
    }
    for report in failed {
      for failure in report["failures"] as? [[String: Any]] ?? [] {
        print(renderedText(failure: failure, of: report))
      }
    }
    // A red lane with zero failed fixture reports = infrastructure failure (compile
    // error, crashed suite, a red non-fixture test) — no report explains it, so
    // mine the log: the failure lines first (they name the row), then the tail
    // for surrounding context.
    if laneFailed && failed.isEmpty {
      let redResults = swiftResults.map(\.result) + [kotlinResult].compactMap { $0 }
      for result in redResults where result.exitCode != 0 {
        let mined = failureLines(inLogAt: result.logURL)
        if !mined.isEmpty {
          print("--- failure lines (\(result.logURL.path)) ---")
          for line in mined { print(line) }
        }
        let log = (try? String(contentsOf: result.logURL, encoding: .utf8)) ?? ""
        print("--- log tail (\(result.logURL.path)) ---")
        print(log.split(separator: "\n").suffix(30).joined(separator: "\n"))
      }
    }
    if let coverage {
      var outside: [String] = []
      if !coverage.gradleModulesOutsideManifest.isEmpty {
        outside.append(
          "gradle modules \(coverage.gradleModulesOutsideManifest.joined(separator: " "))")
      }
      if !coverage.swiftPackagesOutsideManifest.isEmpty {
        outside.append(
          "swift package(s) \(coverage.swiftPackagesOutsideManifest.joined(separator: " "))")
      }
      outside.append("the protocol lane (run `duet protocol-run`)")
      print("not covered by verify — run these in your workflow: \(outside.joined(separator: " · "))")
    } else {
      print("coverage: scoped run — the landing gate is unscoped `duet verify`")
    }
    print(
      laneFailed
        ? "duet verify: FAIL in \(String(format: "%.1f", elapsed))s"
        : "duet verify: PASS in \(String(format: "%.1f", elapsed))s")
    return laneFailed ? 1 : 0
  }

  /// `duet record [--feature X] [--platform swift|kotlin] [--check] [--json]` —
  /// scoped fixture regeneration via the scenario runners, then a review summary.
  /// Recording is a *source-generation* step: the diff is meant to be reviewed like
  /// code (bless-by-git). `--platform kotlin` records through the Kotlin runner
  /// (`-PregenFixtures=1`); the shared writer makes the two platforms' outputs
  /// byte-identical for equivalent scenarios. `--check` is the CI regen gate:
  /// exit 1 if any fixture was stale relative to its scenario.
  /// (No lint gate here on purpose — record is how a lint-red tree gets repaired.)
  static func record(repo: Repo, options: Options) throws -> Int32 {
    let manifest = try Manifest.load(repo: repo)
    let feature = try options.resolveFeature(in: manifest)
    if feature != nil, options.chain != nil {
      let message = "scope with --feature or --chain, not both"
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": [message]])
      } else {
        print("duet record: FAIL — \(message)")
      }
      return 1
    }
    if let chain = options.chain, !manifest.chains.contains(chain) {
      let message = "unknown chain '\(chain)' (not in parity/manifest.yaml chains)"
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": [message]])
      } else {
        print("duet record: FAIL — \(message)")
      }
      return 1
    }
    // A scoped record records through the feature's `scenario:`, the writer
    // of its fixtures, so `--platform` must name that scenario's language.
    // Checked before anything is regenerated or deleted: the Kotlin path
    // pre-deletes the feature's fixtures below, and a Kotlin test task whose
    // scenario only verifies writes none of them back.
    if let refusal = platformScenarioMismatch(platform: options.platform, feature: feature) {
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": [refusal]])
      } else {
        print("duet record: REFUSED — \(refusal)")
      }
      return 1
    }
    // The dual-writer guard. An unscoped record runs each row's writer: the
    // Swift package roots of the rows whose scenario is Swift-authored, and
    // the Gradle lane tasks of the rows whose scenario is Kotlin-authored. A
    // twin row whose Kotlin scenario writes keeps its Swift package out of
    // the REGEN run — unless a Swift-writer row shares that package, whose
    // run would also run the twin's own Swift scenario: refuse, naming the
    // two ways out. A chain recorded only from such a package has no writer
    // in the unscoped run: refuse, naming the scoped record.
    if feature == nil, options.chain == nil {
      let refusals = unscopedRecordRefusals(repo: repo, manifest: manifest)
      if !refusals.isEmpty {
        if options.json {
          emitJSON(["status": "failed", "phase": "meta", "errors": refusals])
        } else {
          for refusal in refusals { print("duet record: REFUSED — \(refusal)") }
        }
        return 1
      }
    }
    // The zero-feature starting state records nothing: the writers engage
    // with the first manifest entry. Scoped runs stay strict (resolveFeature
    // above throws on an unknown name), and a DAMAGED features block never
    // takes this path — `featuresBlockEmpty` is false for it, so it falls
    // through to the lane derivation and fails there as before.
    if feature == nil, options.chain == nil, manifest.featuresBlockEmpty, manifest.chains.isEmpty {
      if options.json {
        emitJSON(
          options.check
            ? ["status": "passed", "stale": [], "metadataOnly": []]
            : ["status": "passed", "regenerated": [], "metadataOnly": []])
      } else {
        let verdict =
          options.check
          ? "duet record --check: no features declared — nothing to drift"
          : "duet record: no features declared — nothing to record"
        print(verdict + "; the writers engage with the first manifest entry")
      }
      return 0
    }
    // A single-source (KMP-flavor) repo records through its only lane — the
    // Kotlin runner — without the caller having to say so; likewise a scoped
    // record of a feature whose scenario is Kotlin-authored (a migrated feature
    // has no `swift:` twin at all; a dual-writer feature mid-port still
    // declares one, but the manifest's ONE scenario is the writer of record and
    // it runs in the Gradle lane).
    let platform =
      options.platform
      ?? ((manifest.swiftPackageDirs.isEmpty || feature?.swiftSource.isEmpty == true
        || feature?.hasKotlinScenario == true)
        ? "kotlin" : nil)
    // A Kotlin record with no Kotlin lane task to run is refused here, before
    // the pre-delete below: a scope with no `kotlin:` path derives no task,
    // and recording it through the unscoped task set would regenerate every
    // OTHER feature's fixtures under a --feature flag.
    if options.chain == nil, platform == "kotlin",
      manifest.androidDir == nil || manifest.gradleTasks(scope: feature).isEmpty
    {
      let message = noKotlinRunnerRefusal(explicitPlatform: options.platform != nil, feature: feature)
      if options.json {
        emitJSON(["status": "failed", "phase": "meta", "errors": [message]])
      } else {
        print("duet record: FAIL — \(message)")
      }
      return 1
    }
    // Snapshot fixture bytes so the summary lists what THIS run rewrote (git diff
    // would also show unrelated uncommitted fixture changes).
    let before = fixtureDigests(repo)
    // The ceremony killer rides record, so adopting it adds no pipeline step: the
    // Swift lane regenerates the committed sum coders BEFORE recording, so the
    // fixtures compile against current coders; in --check mode stale coders fail
    // fast, before any lane runs. Kotlin-platform record skips this — the coder
    // files are the Swift flavor's.
    if platform != "kotlin" {
      let regen = try CanonicalSumVerb.regenerate(
        repo: repo, manifest: manifest, check: options.check)
      if !regen.stale.isEmpty {
        if options.json {
          emitJSON(["status": "failed", "phase": "canonical-sum", "stale": regen.stale])
        } else {
          print("duet record --check: FAIL — stale generated coder file(s):")
          for path in regen.stale { print("  \(path)") }
          print("regenerate and commit: duet record (regen is folded in)")
        }
        return 1
      }
      if !regen.written.isEmpty, !options.json {
        print("duet record: regenerated \(regen.written.count) sum-coder file(s):")
        for path in regen.written { print("  \(path)") }
      }
    }
    // Stale artifacts from an earlier record pass must not re-materialize.
    RecordArtifacts.clear(repo)
    if options.check {
      try? FileManager.default.removeItem(
        at: repo.runsDir.appendingPathComponent("record-check"))
    }
    // Scoped Kotlin record pre-deletes the feature's declared fixtures: the
    // Kotlin FixtureRunner regenerates MISSING files only, and the lane task
    // also runs the feature's golden replays — so against a behavioral change
    // the committed files fail their own replay before the writer ever runs,
    // and the writer would skip them anyway. Deleting first turns both into
    // the regeneration path (bless-by-git makes the delete safe). `--check`
    // asks whether the committed files are stale, so it must replay them —
    // never pre-delete there. The Swift writer overwrites under REGEN and the
    // scoped Swift record filters to the scenario class, so the Swift path
    // needs none of this.
    var preDeleted: [String] = []
    if let feature = feature, platform == "kotlin", !options.check {
      for fixture in feature.fixtures {
        let file = "\(fixture).fixture.json"
        let url = repo.fixturesDir.appendingPathComponent(file)
        guard FileManager.default.fileExists(atPath: url.path) else { continue }
        try? FileManager.default.removeItem(at: url)
        preDeleted.append(file)
      }
      if !preDeleted.isEmpty, !options.json {
        print(
          "duet record: pre-deleted \(preDeleted.count) committed fixture(s) so the"
            + " Kotlin writer regenerates them (it skips existing files)")
      }
    }
    // Every exit between the pre-delete and the lanes' results — a refusal
    // below, or a launch that throws — puts the pre-deleted files back, so a
    // run that recorded nothing leaves parity/fixtures as it found it. Once
    // the lanes have run, the outcome paths below account for the pre-deleted
    // files themselves.
    var lanesRan = false
    defer {
      if !lanesRan { restorePreDeleted(preDeleted, from: before, in: repo) }
    }
    var results: [ProcessResult] = []
    if let chain = options.chain {
      // `record --chain <name>`: the manifest declares chains as
      // fixture names only — no per-chain module entry — so the recording
      // scope is DISCOVERED: the test sources that mention the fixture by
      // name (quoted), grouped into runnable scopes. That covers a chain
      // whose participants share no aggregator module, the case a --feature
      // scope cannot reach and the two-writers rule forbids reaching
      // unscoped.
      let hosts = chainHosts(of: chain, repo: repo, manifest: manifest)
      if hosts.gradleTaskStems.isEmpty && hosts.swiftRootStems.isEmpty {
        let message =
          "no test source under the manifest's roots mentions \"\(chain)\" — the chain"
          + " has no discoverable recording path; add its scenario (and replay test) first"
        if options.json {
          emitJSON(["status": "failed", "phase": "meta", "errors": [message]])
        } else {
          print("duet record: FAIL — \(message)")
        }
        return 1
      }
      var launches: [(Process, URL, Date)] = []
      if !hosts.gradleTaskStems.isEmpty, let androidDir = manifest.androidDir {
        var arguments = ["./gradlew"]
        for (task, stems) in hosts.gradleTaskStems.sorted(by: { $0.key < $1.key }) {
          arguments.append(task)
          // --tests binds to the task named right before it, like --rerun.
          for stem in stems.sorted() { arguments += ["--tests", "*.\(stem)"] }
          arguments.append("--rerun")
        }
        arguments += ["-PregenFixtures=1", "--console=plain"]
        launches.append(
          try launch(
            arguments, cwd: androidDir, extraEnv: gradleEnvironment(),
            logName: "record-chain"))
      }
      for (root, stems) in hosts.swiftRootStems.sorted(by: { $0.key.path < $1.key.path }) {
        var arguments = ["swift", "test"]
        for stem in stems.sorted() { arguments += ["--filter", stem] }
        launches.append(
          try launch(
            arguments, cwd: root, extraEnv: ["REGEN_FIXTURES": "1"],
            logName: "record-chain-\(root.lastPathComponent)"))
      }
      results = launches.map(finish)
    } else if platform == "kotlin" {
      // The refusal ahead of the pre-delete guarantees a Kotlin root and at
      // least one lane task here.
      let tasks = manifest.gradleTasks(scope: feature)
      guard let androidDir = manifest.androidDir, !tasks.isEmpty else { return 1 }
      // Per-task --rerun: same note as verify — it binds to the task named
      // right before it, and a mixed tree names one lane task per module shape.
      results.append(
        finish(
          try launch(
            ["./gradlew"] + tasks.flatMap { [$0, "--rerun"] }
              + ["-PregenFixtures=1", "--console=plain"],
            cwd: androidDir, extraEnv: gradleEnvironment(), logName: "record")))
    } else if let feature = feature {
      guard let own = manifest.swiftPackageDir(of: feature) else {
        print("duet record: cannot derive the Swift package root for '\(feature.name)'")
        return 1
      }
      var arguments = ["swift", "test"]
      if let scenario = feature.scenario {
        let className = URL(fileURLWithPath: scenario)
          .deletingPathExtension().lastPathComponent
        arguments += ["--filter", className]
      }
      results.append(
        finish(
          try launch(
            arguments, cwd: own, extraEnv: ["REGEN_FIXTURES": "1"], logName: "record")))
    } else {
      // Unscoped: each row's writer records its fixtures, in parallel — each
      // feature's writer touches only its own fixture files, chains record
      // from the packages that host them, so concurrent lanes never contend
      // on an output. The Swift leg runs the package roots of the rows whose
      // scenario is Swift-authored; a twin row whose Kotlin scenario writes
      // keeps its Swift package out of it (the guard above).
      var launches = try manifest.swiftWriterRoots.map { root in
        try launch(
          ["swift", "test"], cwd: root, extraEnv: ["REGEN_FIXTURES": "1"],
          logName: "record-\(root.lastPathComponent)")
      }
      // The Kotlin leg: one Gradle launch records the lane tasks of the rows
      // whose scenario is Kotlin-authored — a migrated feature, a twin row
      // whose Kotlin side wrote first, a Kotlin-only row — in parallel with
      // the Swift roots (per-feature writers never contend on an output).
      let kotlinTasks = manifest.kotlinWriterTasks
      // A non-empty task list implies a derivable Kotlin root (the tasks come
      // from `kotlin:` paths) — the binding is for the optional, not a branch.
      if !kotlinTasks.isEmpty, let androidDir = manifest.androidDir {
        launches.append(
          try launch(
            ["./gradlew"] + kotlinTasks.flatMap { [$0, "--rerun"] }
              + ["-PregenFixtures=1", "--console=plain"],
            cwd: androidDir, extraEnv: gradleEnvironment(),
            logName: "record-kotlin"))
      }
      results = launches.map(finish)
    }
    lanesRan = true
    if results.contains(where: { $0.exitCode != 0 }) {
      // A red lane may have written a partial rewrite already (the Swift
      // runners write directly) — a failing --check leaves the fixture tree
      // byte-identical, on this path too.
      if options.check, !options.write { restoreFixtures(repo, to: before) }
      // A failed record must not leave the tree with fewer fixtures than it
      // found: put back what the pre-delete removed and the run did not
      // rewrite (partial rewrites stay, as on every non-check failure).
      restorePreDeleted(preDeleted, from: before, in: repo)
      var logs: [String] = []
      for result in results where result.exitCode != 0 {
        let log = (try? String(contentsOf: result.logURL, encoding: .utf8)) ?? ""
        logs.append(log)
        if !options.json {
          print(log.split(separator: "\n").suffix(30).joined(separator: "\n"))
        }
      }
      if options.json {
        emitJSON(["status": "failed", "log": logs.joined(separator: "\n")])
      } else {
        print("duet record: FAIL — fixtures not (fully) regenerated")
      }
      return 1
    }
    // The Kotlin runner records to compact artifacts (it ships no on-disk writer);
    // materialize them through the one pretty writer. The Swift runner writes files
    // directly through the same writer — its pass leaves no artifacts.
    _ = try RecordArtifacts.materialize(repo)
    let after = fixtureDigests(repo)
    let changed = after
      .filter { name, digest in before[name]?.whole != digest.whole }
      .keys.sorted()
    // The drift gate's split (the wave oracle): a scenario-language port
    // rewrites fixture METADATA (scenario.source, step label/line) by design —
    // the sole admissible diff — while a behavioral rewrite is a port defect.
    // `--check` gates the replay protocol's field set only and reports the
    // metadata half as admissible churn.
    let behavioralChanged = changed.filter { before[$0]?.behavioral != after[$0]?.behavioral }
    let metadataOnly = changed.filter { !behavioralChanged.contains($0) }
    if options.check {
      // A failing --check must not materialize its rewrite: the
      // recorded output moves to parity/.runs/record-check/ and the committed
      // tree is restored byte-identically, so a drift control needs a source
      // restore only, never a fixture-tree one. --write keeps the rewrite in
      // the tree (the inspect-in-place repair path).
      var rewriteDir: String?
      if !behavioralChanged.isEmpty, !options.write {
        rewriteDir = saveRecordCheckRewrite(repo, changed: changed)
        restoreFixtures(repo, to: before)
      }
      if options.json {
        var payload: [String: Any] = [
          "status": behavioralChanged.isEmpty ? "passed" : "failed",
          "stale": behavioralChanged, "metadataOnly": metadataOnly,
        ]
        if let rewriteDir {
          payload["fixtureTree"] = "untouched"
          payload["rewriteDir"] = rewriteDir
        }
        emitJSON(payload)
      } else if changed.isEmpty {
        print("duet record --check: fixtures are up to date with their scenarios")
      } else if behavioralChanged.isEmpty {
        print(
          "duet record --check: metadata-only churn in \(metadataOnly.count) fixture(s) "
            + "(admissible — behavioral fields unchanged):")
        for file in metadataOnly { print("  parity/fixtures/\(file)") }
        print("commit the refreshed metadata with the change that moved the scenario")
      } else {
        print(
          "duet record --check: FAIL — behavioral drift in \(behavioralChanged.count) fixture(s):")
        for file in behavioralChanged { print("  parity/fixtures/\(file)") }
        if !metadataOnly.isEmpty {
          print("  (+ \(metadataOnly.count) metadata-only rewrite(s) — admissible)")
        }
        if let rewriteDir {
          print("parity/fixtures is untouched — the would-be rewrite is under \(rewriteDir)/")
          print("materialize it with `duet record` (fixtures are build products — never hand-edit)")
        } else {
          print("commit the regenerated fixtures (fixtures are build products — never hand-edit)")
        }
      }
      return behavioralChanged.isEmpty ? 0 : 1
    }
    // A pre-deleted fixture the run did not regenerate is a REMOVAL, invisible
    // to the changed-vs-before diff (the file is simply absent from `after`) —
    // report it, or "no fixture changes" would read over a vanished file.
    let removed = preDeleted.filter { after[$0] == nil }
    if options.json {
      var payload: [String: Any] = [
        "status": "passed", "regenerated": changed, "metadataOnly": metadataOnly,
      ]
      if !removed.isEmpty { payload["removed"] = removed }
      emitJSON(payload)
    } else {
      if changed.isEmpty, removed.isEmpty {
        print("duet record: no fixture changes (recorded output identical)")
      } else {
        if !changed.isEmpty {
          print("duet record: rewrote \(changed.count) fixture(s):")
          for file in changed {
            let tag = metadataOnly.contains(file) ? "   (metadata-only)" : ""
            print("  parity/fixtures/\(file)\(tag)")
          }
        }
        if !removed.isEmpty {
          print(
            "duet record: \(removed.count) fixture(s) deleted and NOT regenerated —"
              + " the scenario no longer records them:")
          for file in removed { print("  parity/fixtures/\(file)") }
          print("retire them from parity/manifest.yaml, or restore via git if this is a defect")
        }
        print("review the diff (git diff -- parity/fixtures), then run `duet verify` for both lanes")
      }
    }
    return 0
  }

  /// The language a scenario source is written in, from its extension: `.kt`
  /// is Kotlin, `.swift` is Swift, anything else is unknown (nil).
  static func scenarioLanguage(_ path: String) -> String? {
    if path.hasSuffix(".kt") { return "kotlin" }
    if path.hasSuffix(".swift") { return "swift" }
    return nil
  }

  /// The refusal for `record --feature X --platform P` when P is not the
  /// language of X's `scenario:` — nil when the run is unscoped, names no
  /// platform, or the scenario's language is unknown. The scenario is the
  /// writer of the feature's fixtures; recording through the other platform
  /// runs a scenario that is not the writer, and on the Kotlin path deletes
  /// the committed fixtures first.
  static func platformScenarioMismatch(platform: String?, feature: Feature?) -> String? {
    guard let platform, let feature, let scenario = feature.scenario,
      let language = scenarioLanguage(scenario), platform != language
    else { return nil }
    let languageName = language == "kotlin" ? "Kotlin" : "Swift"
    var message =
      "--platform \(platform) --feature \(feature.name): the feature's scenario is"
      + " \(languageName) (\(scenario)), and the scenario is the writer of its fixtures."
      + " Record through it: `duet record --feature \(feature.name) --platform \(language)`."
    if platform == "kotlin", feature.hasKotlinLane {
      message +=
        " The Kotlin twin replays the recordings in"
        + " `duet verify --feature \(feature.name) --kotlin-only`."
    }
    if platform == "swift", !feature.swiftSource.isEmpty, feature.swiftSource != "pending" {
      message +=
        " The Swift twin replays the recordings in"
        + " `duet verify --feature \(feature.name) --swift-only`."
    }
    return message
  }

  /// Why an unscoped `record` cannot run each row's writer once: a twin row
  /// whose Kotlin scenario writes, in a Swift package a Swift-scenario row
  /// shares (that package's REGEN run would run the twin's own Swift
  /// scenario too), and a chain whose only recorder is in the Swift package
  /// of a row whose fixtures Kotlin writes (the unscoped run skips it).
  static func unscopedRecordRefusals(repo: Repo, manifest: Manifest) -> [String] {
    var refusals: [String] = []
    let shared = manifest.sharedRootDualWriters.map(\.name)
    if !shared.isEmpty {
      refusals.append(
        "dual-writer feature(s) in the manifest: \(shared.joined(separator: ", "))"
          + " — a `swift:` twin plus a Kotlin `scenario:` in a Swift package that a"
          + " Swift-scenario row shares is two writers for the same fixtures, and an"
          + " unscoped pass re-records them through the Swift twin's scenario too."
          + " Point `scenario:` at the Swift twin's scenario so one writer remains,"
          + " or record scoped: `duet record --feature <name>` (the writer follows"
          + " the manifest's scenario) or `duet record --chain <name>`.")
    }
    let skipped = Set(manifest.kotlinWriterSwiftRoots.map(\.standardizedFileURL.path))
    let runRoots = Set(manifest.swiftWriterRoots.map(\.standardizedFileURL.path))
    let kotlinTasks = Set(manifest.kotlinWriterTasks)
    for chain in skipped.isEmpty ? [] : manifest.chains {
      let hosts = chainHosts(of: chain, repo: repo, manifest: manifest)
      let swiftHosts = Set(hosts.swiftRootStems.keys.map(\.standardizedFileURL.path))
      guard !swiftHosts.isEmpty, swiftHosts.isSubset(of: skipped),
        swiftHosts.isDisjoint(with: runRoots),
        Set(hosts.gradleTaskStems.keys).isDisjoint(with: kotlinTasks)
      else { continue }
      refusals.append(
        "chain '\(chain)' records only from the Swift package of a feature whose"
          + " fixtures its Kotlin scenario writes, which an unscoped pass does not"
          + " run: record it scoped, `duet record --chain \(chain)`.")
    }
    return refusals
  }

  /// The refusal for a Kotlin record that has no Kotlin lane task to run. It
  /// names `--platform kotlin` only when the caller passed it, and says why
  /// the scope has no task: no `kotlin:` path, or `kotlin: pending`.
  static func noKotlinRunnerRefusal(explicitPlatform: Bool, feature: Feature?) -> String {
    guard let feature else {
      return (explicitPlatform ? "--platform kotlin: " : "")
        + "the manifest declares no `kotlin:` paths — there is no Kotlin runner to record through"
    }
    let flag = explicitPlatform ? "--platform kotlin " : ""
    let scope = "\(flag)--feature \(feature.name)"
    if feature.kotlinSource == "pending" {
      let writer =
        feature.hasKotlinScenario
        ? "its scenario is Kotlin (\(feature.scenario ?? "")), and " : ""
      return "\(scope): \(writer)the feature declares `kotlin: pending` — there is no"
        + " Kotlin module to record it through until the port lands. Nothing was deleted."
    }
    return "\(scope): that feature declares no `kotlin:` path — there is no Kotlin"
      + " runner to record it through. Nothing was deleted."
  }

  /// Writes back each pre-deleted fixture the run did not regenerate, from
  /// the snapshot taken before the delete.
  private static func restorePreDeleted(
    _ files: [String], from before: [String: FixtureDigest], in repo: Repo
  ) {
    for file in files {
      let url = repo.fixturesDir.appendingPathComponent(file)
      if !FileManager.default.fileExists(atPath: url.path), let original = before[file] {
        try? original.whole.write(to: url)
      }
    }
  }

  /// Repo-root-relative rendering of an absolute path (for lane labels).
  static func relativePath(_ url: URL, in repo: Repo) -> String {
    let rootPath = repo.root.standardizedFileURL.path
    let path = url.standardizedFileURL.path
    return path.hasPrefix(rootPath + "/") ? String(path.dropFirst(rootPath.count + 1)) : path
  }

  /// Per-fixture snapshots, split for the drift gate: the whole file, and the
  /// BEHAVIORAL subset — the replay protocol's field set (leaves:
  /// `initialState` + each step's `action`/`expectedState`/`expectedEffects`;
  /// chains: `initialStates` + the step's `node` as well). Everything else
  /// (`scenario.source`, step `label`/`line`, `description`) is authoring
  /// metadata: a scenario-language port rewrites it by design, so
  /// `record --check` gates only the behavioral half.
  ///
  /// Full BYTES, deliberately not `Data.hashValue`: Foundation's Data hash
  /// considers only the first ~80 bytes plus the length (NSData `-hash`
  /// bridging, verified empirically), so a same-length change past the header
  /// hashes EQUAL — the earlier hash-based gate could read green over real
  /// drift. A corpus of fixtures is small; hold the bytes and compare them.
  struct FixtureDigest {
    let whole: Data
    let behavioral: Data
  }

  /// The features a chain fixture spans — its `initialStates` keys (one store
  /// per participant), the same derivation the spec↔fixture meta-check uses.
  /// Unreadable fixture → empty set, which keeps the strict default (the
  /// swift-lane row stays expected).
  static func chainParticipants(of chain: String, in repo: Repo) -> Set<String> {
    guard
      let data = try? Data(
        contentsOf: repo.fixturesDir.appendingPathComponent("\(chain).fixture.json")),
      let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let initialStates = document["initialStates"] as? [String: Any]
    else { return [] }
    return Set(initialStates.keys)
  }

  /// The Kotlin lane's Gradle tasks for a `verify` run: the scope's tasks
  /// (`Manifest.gradleTasks(scope:)`), plus — on an unscoped run — the tasks
  /// hosting each chain's replay. An unscoped run's coverage gate expects a
  /// report for every chain fixture, and a chain's replay test lives wherever
  /// its participants' aggregator is, which need not be a module any feature
  /// declares. Discovery is the same one `record --chain` uses: the test
  /// sources that mention the fixture by name.
  static func verifyGradleTasks(repo: Repo, manifest: Manifest, scope feature: Feature?)
    -> [String]
  {
    var tasks = manifest.gradleTasks(scope: feature)
    guard feature == nil else { return tasks }
    for chain in manifest.chains {
      for task in chainHosts(of: chain, repo: repo, manifest: manifest)
        .gradleTaskStems.keys.sorted() where !tasks.contains(task)
      {
        tasks.append(task)
      }
    }
    return tasks
  }

  /// The runnable scopes hosting a chain's tests: Gradle lane task → test-class
  /// stems, Swift package root → test-class stems.
  struct ChainHosts {
    var gradleTaskStems: [String: Set<String>] = [:]
    var swiftRootStems: [URL: Set<String>] = [:]
  }

  /// The directories a walk of the Gradle root skips: build products, tool
  /// state and dependency checkouts (`Inventory.skippedWalkDirs`), and the
  /// Kotlin compiler's `.kotlin`. A Gradle build at the repository root holds
  /// `.build/`, where SwiftPM and `mocks` check out the family's sources,
  /// Kotlin test sources included.
  static let gradleWalkSkippedDirs: Set<String> = Inventory.skippedWalkDirs.union([".kotlin"])

  /// Test sources that mention the chain fixture by name (quoted — the replay
  /// convention passes the fixture name as a string literal), grouped into
  /// runnable scopes. Only test source sets are searched: they are the only
  /// files a lane task can run, and deriving the task needs the source set
  /// anyway (`commonTest` runs on the JVM as `jvmTest`).
  private static func chainHosts(of chain: String, repo: Repo, manifest: Manifest)
    -> ChainHosts
  {
    var hosts = ChainHosts()
    let needle = "\"\(chain)\""
    if let androidDir = manifest.androidDir,
      let enumerator = FileManager.default.enumerator(
        at: androidDir, includingPropertiesForKeys: nil)
    {
      for case let url as URL in enumerator {
        let name = url.lastPathComponent
        if gradleWalkSkippedDirs.contains(name) {
          enumerator.skipDescendants()
          continue
        }
        guard name.hasSuffix(".kt") else { continue }
        let androidPath = androidDir.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(androidPath + "/") else { continue }
        let parts = path.dropFirst(androidPath.count + 1).split(separator: "/")
          .map(String.init)
        guard let srcIndex = parts.firstIndex(of: "src"), srcIndex > 0,
          srcIndex + 1 < parts.count
        else { continue }
        let taskName: String
        switch parts[srcIndex + 1] {
        case "test": taskName = "test"
        case "jvmTest", "commonTest": taskName = "jvmTest"
        default: continue
        }
        guard let content = try? String(contentsOf: url, encoding: .utf8),
          content.contains(needle)
        else { continue }
        let module = parts[..<srcIndex].joined(separator: ":")
        let task = ":\(module):\(taskName)"
        let stem = URL(fileURLWithPath: name).deletingPathExtension().lastPathComponent
        hosts.gradleTaskStems[task, default: []].insert(stem)
      }
    }
    for root in manifest.swiftPackageDirs {
      let testsDir = root.appendingPathComponent("Tests")
      guard
        let enumerator = FileManager.default.enumerator(
          at: testsDir, includingPropertiesForKeys: nil)
      else { continue }
      for case let url as URL in enumerator where url.lastPathComponent.hasSuffix(".swift") {
        guard let content = try? String(contentsOf: url, encoding: .utf8),
          content.contains(needle)
        else { continue }
        let stem = url.deletingPathExtension().lastPathComponent
        hosts.swiftRootStems[root, default: []].insert(stem)
      }
    }
    return hosts
  }

  /// Restores parity/fixtures to a byte snapshot: files whose bytes differ are
  /// rewritten from it, files it does not know are deleted, files it holds that
  /// vanished are re-created.
  private static func restoreFixtures(_ repo: Repo, to before: [String: FixtureDigest]) {
    let current = fixtureDigests(repo)
    for (name, digest) in current where before[name]?.whole != digest.whole {
      let url = repo.fixturesDir.appendingPathComponent(name)
      if let original = before[name] {
        try? original.whole.write(to: url)
      } else {
        try? FileManager.default.removeItem(at: url)
      }
    }
    for (name, digest) in before where current[name] == nil {
      try? digest.whole.write(to: repo.fixturesDir.appendingPathComponent(name))
    }
  }

  /// Copies the freshly recorded fixture files (before restore) into
  /// parity/.runs/record-check/ — the inspectable would-be rewrite.
  private static func saveRecordCheckRewrite(_ repo: Repo, changed: [String]) -> String {
    let dir = repo.runsDir.appendingPathComponent("record-check")
    try? FileManager.default.removeItem(at: dir)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for name in changed {
      try? FileManager.default.copyItem(
        at: repo.fixturesDir.appendingPathComponent(name),
        to: dir.appendingPathComponent(name))
    }
    return "parity/.runs/record-check"
  }

  private static func fixtureDigests(_ repo: Repo) -> [String: FixtureDigest] {
    var digests: [String: FixtureDigest] = [:]
    for file in
      (try? FileManager.default.contentsOfDirectory(atPath: repo.fixturesDir.path)) ?? []
    where file.hasSuffix(".json") {
      let data =
        (try? Data(contentsOf: repo.fixturesDir.appendingPathComponent(file))) ?? Data()
      digests[file] = FixtureDigest(whole: data, behavioral: behavioralSubset(of: data))
    }
    return digests
  }

  /// Canonical serialization of the behavioral field subset. An unparseable
  /// document keeps whole-file identity — there is no metadata to except.
  static func behavioralSubset(of data: Data) -> Data {
    guard let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return data
    }
    var subset: [String: Any] = [:]
    for key in ["initialState", "initialStates"] {
      if let value = document[key] { subset[key] = value }
    }
    if let steps = document["steps"] as? [[String: Any]] {
      let kept: Set<String> = ["node", "action", "expectedState", "expectedEffects"]
      subset["steps"] = steps.map { step in step.filter { kept.contains($0.key) } }
    }
    guard
      let canonical = try? JSONSerialization.data(withJSONObject: subset, options: [.sortedKeys])
    else { return data }
    return canonical
  }

  static func emitJSON(_ object: [String: Any]) {
    var stamped = object
    // Receipts record which toolchain produced them without hand-assembly:
    // every --json report carries the version (the MCP tool results inherit
    // it via structuredContent).
    if stamped["toolchain"] == nil { stamped["toolchain"] = duetToolsVersion }
    if let data = try? JSONSerialization.data(
      withJSONObject: stamped, options: [.prettyPrinted, .sortedKeys]),
      let text = String(data: data, encoding: .utf8)
    {
      print(text)
    }
  }
}
