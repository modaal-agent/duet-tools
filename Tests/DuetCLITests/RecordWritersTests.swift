// Copyright (c) 2026 Modaal.dev
// Licensed under the MIT License. See LICENSE file for details.

import XCTest

@testable import DuetCLI

/// The writer of each row in an unscoped `record`: the Swift package root of
/// a row whose scenario is Swift-authored, the Gradle lane task of a row
/// whose scenario is Kotlin-authored, and the two refusals that keep one
/// writer per fixture file. The refusals return before any subprocess is
/// launched, so `Lanes.record` runs in-process on a copy of a mini tree.
final class RecordWritersTests: XCTestCase {

  private func row(
    _ name: String, swift: String = "", kotlin: String = "", scenario: String?
  ) -> Feature {
    var feature = Feature(
      name: name, swiftSource: swift, kotlinSource: kotlin,
      stateType: "\(name.capitalized)State", actionType: "\(name.capitalized)Action",
      payloadType: "\(name.capitalized)EffectPayload", scenario: scenario, fixtures: [name])
    feature.gradleRootDepth = 0
    return feature
  }

  private func manifest(_ features: [Feature], chains: [String] = []) -> Manifest {
    Manifest(
      features: features, chains: chains, lintOK: true, lintErrors: [],
      swiftPackageDirs: Set(features.compactMap(\.swiftPackageRelative)).sorted()
        .map { URL(fileURLWithPath: "/repo/\($0)") },
      androidDir: URL(fileURLWithPath: "/repo"), replayRunnerRelative: nil,
      mocksBundle: nil, mockGenerators: [], featuresBlockEmpty: false,
      repoRoot: URL(fileURLWithPath: "/repo"))
  }

  /// A row of each kind in one manifest: a Swift-only row, a twin of a Swift
  /// core and a JVM core written by Swift, a twin of a Swift core and a
  /// multiplatform core written by Kotlin, a JVM-only row and a
  /// multiplatform-only row.
  private var everyKind: [Feature] {
    [
      row(
        "notes", swift: "subtrees/notes/ios/NotesFeature/Sources/NotesFeature/NotesFeature.swift",
        scenario: "subtrees/notes/ios/NotesFeature/Tests/NotesFeatureTests/NotesScenarioTests.swift"),
      row(
        "greeter",
        swift: "subtrees/greeter/ios/GreeterFeature/Sources/GreeterFeature/GreeterFeature.swift",
        kotlin: "subtrees/greeter/android/logic/src/main/kotlin/com/x/greeter/GreeterFeature.kt",
        scenario:
          "subtrees/greeter/ios/GreeterFeature/Tests/GreeterFeatureTests/GreeterScenarioTests.swift"),
      row(
        "logbook",
        swift: "subtrees/logbook/ios/LogbookFeature/Sources/LogbookFeature/LogbookFeature.swift",
        kotlin: "subtrees/logbook/core/src/commonMain/kotlin/com/x/logbook/LogbookFeature.kt",
        scenario: "subtrees/logbook/core/src/jvmTest/kotlin/com/x/logbook/LogbookScenarioTest.kt"),
      row(
        "tally", kotlin: "subtrees/tally/android/logic/src/main/kotlin/com/x/tally/TallyFeature.kt",
        scenario: "subtrees/tally/android/logic/src/test/kotlin/com/x/tally/TallyScenarioTest.kt"),
      row(
        "counter", kotlin: "subtrees/counter/core/src/commonMain/kotlin/com/x/counter/CounterFeature.kt",
        scenario: "subtrees/counter/core/src/jvmTest/kotlin/com/x/counter/CounterScenarioTest.kt"),
    ]
  }

  func testEachRowRecordsThroughTheLanguageOfItsScenario() {
    let manifest = manifest(everyKind)
    XCTAssertEqual(
      manifest.swiftWriterRoots.map(\.path),
      ["/repo/subtrees/greeter/ios/GreeterFeature", "/repo/subtrees/notes/ios/NotesFeature"])
    XCTAssertEqual(
      manifest.kotlinWriterTasks,
      [
        ":subtrees:counter:core:jvmTest", ":subtrees:logbook:core:jvmTest",
        ":subtrees:tally:android:logic:test",
      ])
    XCTAssertEqual(
      manifest.kotlinWriterSwiftRoots.map(\.path), ["/repo/subtrees/logbook/ios/LogbookFeature"])
    XCTAssertEqual(manifest.sharedRootDualWriters.map(\.name), [])
  }

  func testARowWithAPendingSwiftPortRecordsThroughKotlin() {
    let pending = row(
      "tally", swift: "pending",
      kotlin: "subtrees/tally/android/logic/src/main/kotlin/com/x/tally/TallyFeature.kt",
      scenario: nil)
    XCTAssertTrue(pending.kotlinWrites)
    XCTAssertFalse(pending.swiftWrites)
  }

  func testAKotlinScenarioInAPackageASwiftScenarioSharesIsADualWriter() {
    // An aggregator package: both rows' Swift sources are in `src-ios`.
    let manifest = manifest([
      row(
        "greeter", swift: "src-ios/Sources/GreeterFeature/GreeterFeature.swift",
        kotlin: "subtrees/greeter/core/src/commonMain/kotlin/com/x/greeter/GreeterFeature.kt",
        scenario: "subtrees/greeter/core/src/jvmTest/kotlin/com/x/greeter/GreeterScenarioTest.kt"),
      row(
        "profile", swift: "src-ios/Sources/ProfileFeature/ProfileFeature.swift",
        scenario: "src-ios/Tests/ProfileFeatureTests/ProfileScenarioTests.swift"),
    ])
    XCTAssertEqual(manifest.sharedRootDualWriters.map(\.name), ["greeter"])
    XCTAssertEqual(manifest.swiftWriterRoots.map(\.path), ["/repo/src-ios"])
    XCTAssertEqual(manifest.kotlinWriterSwiftRoots, [])
  }

  // MARK: - The refusals, in-process

  private func recordUnscoped(_ repo: Repo) throws -> Int32 {
    var options = Options()
    options.command = "record"
    options.json = true
    return try Lanes.record(repo: repo, options: options)
  }

  /// mini-twins with `greeter`'s scenario pointed at its Kotlin twin's
  /// scenario, and a Swift test in `GreeterFeature` that records the chain.
  func testAChainRecordedOnlyFromAKotlinWrittenRowsPackageIsRefused() throws {
    let repo = try makeMiniTree("mini-twins")
    try rewriteMiniTree(
      repo, "parity/manifest.yaml",
      "scenario: src-ios/Subtrees/Greeter/GreeterFeature/Tests/GreeterFeatureTests/GreeterScenarioTests.swift",
      "scenario: src-android/subtrees/greeter/logic/src/test/kotlin/com/mini/greeter/GreeterScenarioTest.kt")
    let host = repo.root.appendingPathComponent(
      "src-ios/Subtrees/Greeter/GreeterFeature/Tests/GreeterFeatureTests/GreeterHandoffChainTests.swift")
    try Data("let chain = \"greeter.handoff\"\n".utf8).write(to: host)
    let manifest = try Manifest.load(repo: repo)
    XCTAssertEqual(
      Lanes.unscopedRecordRefusals(repo: repo, manifest: manifest),
      [
        "chain 'greeter.handoff' records only from the Swift package of a feature whose"
          + " fixtures its Kotlin scenario writes, which an unscoped pass does not run: record it"
          + " scoped, `duet record --chain greeter.handoff`."
      ])
    let before = try FileManager.default.contentsOfDirectory(atPath: repo.fixturesDir.path).sorted()
    XCTAssertEqual(try recordUnscoped(repo), 1)
    XCTAssertEqual(
      try FileManager.default.contentsOfDirectory(atPath: repo.fixturesDir.path).sorted(), before)
    // Recorded from the Swift-scenario row's package too, the chain has a writer.
    try FileManager.default.copyItem(
      at: host,
      to: repo.root.appendingPathComponent(
        "src-ios/Subtrees/Profile/ProfileFeature/Tests/ProfileFeatureTests/ProfileHandoffChainTests.swift"))
    XCTAssertEqual(Lanes.unscopedRecordRefusals(repo: repo, manifest: manifest), [])
  }

  func testTheTwinsTreeWithItsSwiftScenarioHasNoRefusal() throws {
    let repo = try makeMiniTree("mini-twins")
    XCTAssertEqual(
      Lanes.unscopedRecordRefusals(repo: repo, manifest: try Manifest.load(repo: repo)), [])
  }
}
