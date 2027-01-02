#if os(Linux)
import XCTest
@testable import VervellumKit

final class LinuxAppTests: XCTestCase {
    func testFixedArityOptionsRejectTrailingWordsWithoutExecutingThem() {
        for flag in ["--help", "-h", "--version", "--install-shortcut",
                     "--gapplication-service"] {
            XCTAssertEqual(VervellumLinuxApp.unexpectedFixedArityArgument([flag, "unexpected"]),
                           "unexpected", flag)
            XCTAssertNil(VervellumLinuxApp.unexpectedFixedArityArgument([flag]), flag)
        }
    }

    func testQuestionFlagsKeepMultiwordQuestions() {
        XCTAssertNil(VervellumLinuxApp.unexpectedFixedArityArgument(
            ["--ask", "a", "multiword", "question"]))
        XCTAssertNil(VervellumLinuxApp.unexpectedFixedArityArgument(
            ["--deep-rounds", "a", "multiword", "question"]))
        XCTAssertNil(VervellumLinuxApp.unexpectedFixedArityArgument([]))
        XCTAssertNil(VervellumLinuxApp.unexpectedFixedArityArgument(["positional"]))
    }
}
#endif
