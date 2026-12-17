@testable import MossLive
import XCTest

final class FailedNoteImportTests: XCTestCase {
    private let original = BackendAPI(host: "server.invalid", port: 8080, token: "fixture")
    private let item = PendingNoteImports.Item(
        id: "shared-file", url: URL(fileURLWithPath: "/not-read/example.pdf"), filename: "example.pdf"
    )

    func testRetryPinsTheOriginalFileAndLesson() {
        let attempt = FailedNoteImport(item: item, sessionID: "previous-lesson", api: original)
        XCTAssertEqual(attempt.item, item)
        XCTAssertEqual(attempt.destination(using: original), .originalLesson("previous-lesson"))
    }

    func testChangingHostPortOrCredentialsRequiresANewChoice() {
        let attempt = FailedNoteImport(item: item, sessionID: "previous-lesson", api: original)
        for changed in [
            BackendAPI(host: "different.invalid", port: 8080, token: "fixture"),
            BackendAPI(host: "server.invalid", port: 9090, token: "fixture"),
            BackendAPI(host: "server.invalid", port: 8080, token: "different-fixture"),
        ] {
            XCTAssertEqual(attempt.destination(using: changed), .chooseLesson)
        }
    }

    @MainActor
    func testFailureWithoutARecoverableFileHasNoRetryButton() {
        XCTAssertFalse(IncomingNoteImportCoordinator.Status.failure(nil, "fixture").canRetry)
        XCTAssertFalse(IncomingNoteImportCoordinator.Status.idle.canRetry)
        let attempt = FailedNoteImport(item: item, sessionID: "fixture", api: original)
        XCTAssertTrue(IncomingNoteImportCoordinator.Status.failure(attempt, "fixture").canRetry)
    }
}
