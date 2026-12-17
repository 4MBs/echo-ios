import SwiftUI

/// The archive and the import picker describe the same recording the same way.
struct LessonSearchRow: View {
    let lesson: BackendAPI.LessonInfo
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(lesson.displayTitle)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            if let context {
                Text(context)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var context: String? {
        var parts: [String] = []
        if let subject = lesson.displaySubject, subject != lesson.displayTitle { parts.append(subject) }
        if !lesson.usesDateDisplayTitle {
            parts.append(lesson.startedAt.formatted(date: .abbreviated, time: .shortened))
        }
        if let room = lesson.room?.trimmingCharacters(in: .whitespacesAndNewlines), !room.isEmpty {
            parts.append("Raum \(room)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
