import XCTest
@testable import EditorCore

final class PathFilterTests: XCTestCase {
    func testEmptyFilterAcceptsEverything() {
        let filter = PathFilter("  , ")
        XCTAssertTrue(filter.isEmpty)
        XCTAssertTrue(filter.accepts("Sources/App.swift"))
    }

    func testIncludeByFileName() {
        let filter = PathFilter("*.swift, *.md")
        XCTAssertTrue(filter.accepts("Sources/Forecast/Models.swift"))
        XCTAssertTrue(filter.accepts("README.md"))
        XCTAssertFalse(filter.accepts("Package.resolved"))
    }

    func testExcludeDirectoryName() {
        let filter = PathFilter("*.swift, !Tests")
        XCTAssertTrue(filter.accepts("Sources/Forecast/Models.swift"))
        XCTAssertFalse(filter.accepts("Tests/ForecastTests/FormattingTests.swift"))
        XCTAssertFalse(PathFilter("!*Tests*").accepts("Tests/ForecastTests/A.swift"))
    }

    func testPathPatterns() {
        XCTAssertTrue(PathFilter("Sources/**/*.swift").accepts("Sources/Forecast/Models.swift"))
        XCTAssertTrue(PathFilter("Sources/**/*.swift").accepts("Sources/Models.swift"))
        XCTAssertFalse(PathFilter("Sources/**/*.swift").accepts("Tests/Models.swift"))
        XCTAssertTrue(PathFilter("Sources/Forecast").accepts("Sources/Forecast/Models.swift"))
        XCTAssertTrue(PathFilter("./docs/").accepts("docs/guide.md"))
        XCTAssertFalse(PathFilter("!docs/").accepts("docs/guide.md"))
    }

    func testExcludeWinsOverInclude() {
        XCTAssertFalse(PathFilter("*.swift, !Models.swift").accepts("Sources/Models.swift"))
    }
}
