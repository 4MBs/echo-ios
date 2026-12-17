import Foundation

/// A retry is permission to repeat the *same* upload. A new recording, or a
/// different server/account using the same lesson ID, is not that destination.
struct FailedNoteImport: Equatable {
    enum Destination: Equatable {
        case originalLesson(String)
        case chooseLesson
    }

    let item: PendingNoteImports.Item
    private let sessionID: String
    private let host: String
    private let port: Int
    /// Compared only in memory. Never persisted, included in a message or logged.
    private let token: String

    init(item: PendingNoteImports.Item, sessionID: String, api: BackendAPI) {
        self.item = item
        self.sessionID = sessionID
        host = api.host
        port = api.port
        token = api.token
    }

    func destination(using current: BackendAPI) -> Destination {
        guard host == current.host, port == current.port, token == current.token else {
            return .chooseLesson
        }
        return .originalLesson(sessionID)
    }
}
