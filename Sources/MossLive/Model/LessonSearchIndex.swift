import Foundation

/// Search only the metadata already present in the archive. No transcript is
/// fetched (or written to an index on disk) as someone types.
struct LessonSearchQuery {
    private let words: [String]
    var isEmpty: Bool { words.isEmpty }

    init(_ text: String) {
        words = Self.fold(text).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    func matches(_ text: String) -> Bool {
        matchesFolded(Self.fold(text))
    }

    func matchesFolded(_ text: String) -> Bool {
        words.allSatisfy { text.contains($0) }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }
}

struct LessonSearchIndex {
    typealias Lesson = BackendAPI.LessonInfo

    let lessons: [Lesson]
    /// Full membership, including the empty key for unscheduled recordings.
    /// A search must never turn a subject board into a partially populated one.
    let bySubject: [String: [Lesson]]
    private let documents: [String]

    init(_ source: [Lesson] = []) {
        lessons = source.sorted {
            $0.startedAtMs == $1.startedAtMs ? $0.id < $1.id : $0.startedAtMs > $1.startedAtMs
        }
        bySubject = Dictionary(grouping: lessons) { Self.subjectKey($0) }
        documents = lessons.map { lesson in
            let subject = Self.subjectKey(lesson)
            let fields = [
                lesson.displayTitle, lesson.title, lesson.summaryExcerpt, subject.isEmpty ? otherSubjectName : subject,
                lesson.teacher, lesson.room, lesson.startedAt.formatted(date: .abbreviated, time: .omitted),
                lesson.startedAt.formatted(date: .numeric, time: .omitted),
            ]
            return LessonSearchQuery.fold(fields.compactMap { $0 }.joined(separator: "\n"))
        }
    }

    func results(for query: LessonSearchQuery) -> [Lesson] {
        guard !query.isEmpty else { return lessons }
        return zip(lessons, documents).compactMap { lesson, text in
            query.matchesFolded(text) ? lesson : nil
        }
    }

    private static func subjectKey(_ lesson: Lesson) -> String {
        (lesson.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
