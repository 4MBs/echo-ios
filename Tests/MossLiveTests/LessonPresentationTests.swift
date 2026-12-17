@testable import MossLive
import XCTest

final class LessonPresentationTests: XCTestCase {
    func testAITopicIsThePrimaryTitleAndSubjectRemainsVisible() throws {
        let lesson = try makeLesson(
            topic: "Ursachen der Revolution",
            title: "Geschichte · Raum 204",
            subject: "Geschichte"
        )

        XCTAssertEqual(lesson.displayTitle, "Ursachen der Revolution")
        XCTAssertEqual(lesson.displaySubject, "Geschichte")
        XCTAssertEqual(lesson.compactDisplayTitle, "Ursachen der Revolution · Geschichte")
        XCTAssertFalse(lesson.usesDateDisplayTitle)
    }

    func testOldSummaryDerivesAContentTitle() throws {
        let lesson = try makeLesson(
            summaryExcerpt: "Ableitung von Polynomfunktionen. Danach wurde die Kettenregel geübt.",
            title: "Mathematik",
            subject: "Mathematik"
        )

        XCTAssertEqual(lesson.displayTitle, "Ableitung von Polynomfunktionen")
        XCTAssertEqual(lesson.displaySubject, "Mathematik")
    }

    func testWhitespaceTopicFallsBackToTimetableTitle() throws {
        let lesson = try makeLesson(topic: "   ", title: "Mathematik", subject: "MA")

        XCTAssertEqual(lesson.displayTitle, "Mathematik")
        XCTAssertEqual(lesson.displaySubject, "MA")
        XCTAssertEqual(lesson.compactDisplayTitle, "Mathematik · MA")
    }

    func testSubjectIsNotRepeatedWhenItIsAlsoTheFallbackTitle() throws {
        let lesson = try makeLesson(subject: "Physik")

        XCTAssertEqual(lesson.displayTitle, "Physik")
        XCTAssertEqual(lesson.displaySubject, "Physik")
        XCTAssertEqual(lesson.compactDisplayTitle, "Physik")
    }

    func testUnnamedLessonUsesItsDateAsTheFinalFallback() throws {
        let lesson = try makeLesson()

        XCTAssertTrue(lesson.usesDateDisplayTitle)
        XCTAssertNil(lesson.displaySubject)
        XCTAssertEqual(
            lesson.displayTitle,
            lesson.startedAt.formatted(date: .abbreviated, time: .shortened)
        )
    }

    func testSearchFindsVisibleAITitleAndSubject() throws {
        let lesson = try makeLesson(topic: "Ursache und Wirkung", subject: "Physik")

        let index = LessonSearchIndex([lesson])
        XCTAssertEqual(index.results(for: LessonSearchQuery("Wirkung")).count, 1)
        XCTAssertEqual(index.results(for: LessonSearchQuery("Physik")).count, 1)
        XCTAssertTrue(index.results(for: LessonSearchQuery("Zellatmung")).isEmpty)
    }

    func testWordsCanSpanFieldsInEitherOrderAndIgnoreCaseAndAccents() throws {
        let ecology = try makeLesson(topic: "Ökologie", subject: "Biologie", teacher: "Frau Müller", room: "B04")
        let math = try makeLesson(id: "other", topic: "Geometrie", subject: "Mathematik", room: "B04")
        let index = LessonSearchIndex([math, ecology])

        XCTAssertEqual(index.results(for: LessonSearchQuery(" B04  MULLER\nokolo ")).map(\.id), [ecology.id])
        XCTAssertTrue(index.results(for: LessonSearchQuery("Müller Geometrie")).isEmpty)
    }

    func testFilteringNeverChangesTheFullSubjectMembership() throws {
        let old = try makeLesson(id: "old", startedAt: 10, topic: "Zellen", subject: " Biologie ")
        let new = try makeLesson(id: "new", startedAt: 20, topic: "Pilze", subject: "Biologie")
        let index = LessonSearchIndex([old, new])

        XCTAssertEqual(index.results(for: LessonSearchQuery("zellen")).map(\.id), ["old"])
        XCTAssertEqual(index.bySubject["Biologie"]?.map(\.id), ["new", "old"])
    }

    func testNewestFirstAndStableTiesWhenQueryIsCleared() throws {
        let first = try makeLesson(id: "a", startedAt: 20, subject: "Deutsch")
        let second = try makeLesson(id: "b", startedAt: 20, subject: "Deutsch")
        let third = try makeLesson(id: "c", startedAt: 10, subject: "Deutsch")
        let index = LessonSearchIndex([second, third, first])

        for query in ["  \t\n", "Deu"] {
            XCTAssertEqual(index.results(for: LessonSearchQuery(query)).map(\.id), ["a", "b", "c"])
        }
    }

    func testCatchAllAndLocalDateFindUnfiledRecordings() throws {
        let other = try makeLesson(subject: "   ")
        let index = LessonSearchIndex([other])
        let date = other.startedAt.formatted(date: .numeric, time: .omitted)

        XCTAssertEqual(index.results(for: LessonSearchQuery("Sonstige " + date)).map(\.id), [other.id])
        XCTAssertEqual(index.bySubject[""]?.map(\.id), [other.id])
    }

    private func makeLesson(
        id: String = "lesson-1",
        startedAt: Int64 = 1_700_000_000_000,
        topic: String? = nil,
        summaryExcerpt: String? = nil,
        title: String? = nil,
        subject: String? = nil,
        teacher: String? = nil,
        room: String? = nil
    ) throws -> BackendAPI.LessonInfo {
        var object: [String: Any] = [
            "id": id,
            "started_at_ms": startedAt,
            "segment_count": 4,
            "speech_seconds": 120,
            "duration_seconds": 180,
            "has_summary": topic != nil || summaryExcerpt != nil,
            "has_audio": true,
        ]
        if let topic { object["topic"] = topic }
        if let summaryExcerpt { object["summary_excerpt"] = summaryExcerpt }
        if let title { object["title"] = title }
        if let subject { object["subject"] = subject }
        if let teacher { object["teacher"] = teacher }
        if let room { object["room"] = room }

        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(BackendAPI.LessonInfo.self, from: data)
    }
}
