import XCTest

// Run the production Swift synthesizer and the same XCTest cases without an iOS simulator.
let renderOnly = CommandLine.arguments.contains("--render-only")
let suite: XCTestSuite
if renderOnly {
    suite = XCTestSuite(name: "Grove rendering performance")
    suite.addTest(GroveAudioTests(selector: #selector(GroveAudioTests.testProductionLoopsHaveSafeAudiblePCMAndContinuousJoins)))
} else {
    suite = XCTestSuite(forTestCaseClass: GroveAudioTests.self)
}
suite.run()
guard let result = suite.testRun, result.executionCount == (renderOnly ? 1 : 7) else {
    fatalError("Audio test discovery did not run all requested tests")
}
exit(result.hasSucceeded ? 0 : 1)
