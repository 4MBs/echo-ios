import SwiftUI

/// "Stunden": the archive as a grid of folders, one per subject.
///
/// The folders come from the timetable rather than from the archive, so a
/// subject has its place before its first recording does and an empty archive
/// still looks like your own school week. "Sonstige" is the catch-all for
/// everything recorded while no lesson was running — the holidays, an evening,
/// a free period — which is the one folder that cannot come from WebUntis.
///
/// A folder opens the subject's board of recordings (`SubjectView`); a lesson
/// opens its summary and transcript.
struct LessonsView: View {
    @Environment(AppModel.self) private var model

    @State private var archive = LessonSearchIndex()
    @State private var catalogue: [BackendAPI.SubjectInfo] = []
    @State private var loading = true
    @State private var loadError: Error?
    @State private var sort: FolderSort = .name
    @State private var searchText = ""
    /// The subject whose folder was tapped while it had nothing in it.
    @State private var emptySubject: String?

    private var api: BackendAPI { model.api }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Stunden")
                .searchable(text: $searchText, prompt: "Fach oder Stunde suchen")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        sortMenu
                    }
                }
                .emptySubjectNotice($emptySubject) { subject in
                    "In \(subject) ist noch nichts aufgenommen. "
                        + "Nimm eine Stunde in diesem Fach auf, dann erscheint sie hier."
                }
        }
        .task { await load() }
    }

    /// How the grid is laid out. `.name` is the default because a folder you
    /// are looking for is one you already know the name of.
    enum FolderSort: String, CaseIterable, Identifiable {
        case name, recent, count

        var id: String { rawValue }

        var title: String {
            switch self {
            case .name: "Name"
            case .recent: "Zuletzt aufgenommen"
            case .count: "Anzahl Aufnahmen"
            }
        }
    }

    // MARK: - Folders

    /// The grid's folders: every subject of the school year, plus any subject
    /// only the archive still remembers, plus Sonstige.
    private var folders: [SubjectFolder] {
        let names = Set(catalogue.map(\.name)).union(archive.bySubject.keys.filter { !$0.isEmpty })
        var out = names.map { name in
            SubjectFolder(name: name, lessons: archive.bySubject[name] ?? [], isOther: false)
        }
        out.sort(by: sort.areInOrder)
        out.append(SubjectFolder(name: otherSubjectName, lessons: archive.bySubject[""] ?? [], isOther: true))
        return out
    }

    // MARK: - Body

    @ViewBuilder
    private var content: some View {
        if loading {
            ProgressView("Lade Stunden…")
                .groupedScreen()
        } else if archive.lessons.isEmpty, let loadError {
            ErrorState(loadError) { await load() }
                .groupedScreen()
        } else if archive.lessons.isEmpty, catalogue.isEmpty {
            ContentUnavailableView {
                Label("Noch keine Stunden", systemImage: "folder")
            } description: {
                Text(
                    "Nimm eine Stunde auf, dann erscheint sie hier. "
                        + "Mit verbundenem Stundenplan steht für jedes Fach schon ein Ordner bereit."
                )
            }
            .groupedScreen()
        } else {
            let query = LessonSearchQuery(searchText)
            if query.isEmpty {
                grid
            } else {
                searchResults(for: query)
            }
        }
    }

    @ViewBuilder
    private func searchResults(for query: LessonSearchQuery) -> some View {
        let subjects = folders.filter { query.matches($0.name) }
        let recordings = archive.results(for: query)
        if subjects.isEmpty, recordings.isEmpty {
            ContentUnavailableView.search(text: searchText)
                .groupedScreen()
        } else {
            List {
                if !subjects.isEmpty {
                    Section("Fächer") {
                        ForEach(subjects) { folder in
                            folderAction(folder) {
                                Label {
                                    VStack(alignment: .leading) {
                                        Text(folder.name).foregroundStyle(.primary)
                                        Text(lessonCountText(folder.lessons.count))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: "folder").foregroundStyle(subjectStyle(for: folder.name).color)
                                }
                            }
                            .accessibilityIdentifier("search.folder." + folder.id)
                        }
                    }
                }
                if !recordings.isEmpty {
                    Section("Aufnahmen") {
                        ForEach(recordings) { lesson in
                            NavigationLink {
                                LessonDetailView(api: api, info: lesson)
                            } label: {
                                LessonSearchRow(lesson: lesson)
                            }
                            .accessibilityIdentifier("search.lesson." + lesson.id)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await load() }
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 20)],
                spacing: 22
            ) {
                ForEach(folders) { folder in
                    folderCard(folder)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .animation(.snappy, value: sort)
        }
        .groupedScreen()
        .refreshable { await load() }
    }

    /// A link when the folder has something in it, a button that says so when it
    /// does not. An empty folder is drawn because the subject exists, but
    /// opening it would land on a screen with one sentence on it.
    private func folderCard(_ folder: SubjectFolder) -> some View {
        folderAction(folder) { tile(folder) }
            .buttonStyle(PressableCardStyle())
            .accessibilityIdentifier(Self.folderIdentifier)
    }

    @ViewBuilder
    private func folderAction(_ folder: SubjectFolder, @ViewBuilder label: () -> some View) -> some View {
        if folder.lessons.isEmpty {
            Button { emptySubject = folder.name } label: { label() }
                .accessibilityHint("Noch keine Aufnahmen")
        } else {
            NavigationLink {
                SubjectView(api: api, folder: folder, catalogue: catalogue) { await load() }
            } label: {
                label()
            }
        }
    }

    /// Shared by every folder in the grid rather than naming each one: the test
    /// that reads it is measuring that they are all the same size, which needs
    /// to match all of them at once.
    static let folderIdentifier = "subject-folder"

    private func tile(_ folder: SubjectFolder) -> some View {
        SubjectFolderTile(
            name: folder.name,
            count: folder.lessons.count,
            style: subjectStyle(for: folder.name)
        )
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sortierung", selection: $sort) {
                ForEach(FolderSort.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
        } label: {
            Label("Sortieren", systemImage: "arrow.up.arrow.down.circle")
        }
    }

    // MARK: - Loading

    private func load() async {
        if archive.lessons.isEmpty,
           let cached = OfflineCache.load([BackendAPI.LessonInfo].self, key: OfflineCache.Key.lessons) {
            archive = LessonSearchIndex(cached)
        }
        if catalogue.isEmpty,
           let cached = OfflineCache.load(
               [BackendAPI.SubjectInfo].self,
               key: OfflineCache.Key.timetableSubjects
           ) {
            catalogue = cached
        }
        loading = archive.lessons.isEmpty && catalogue.isEmpty
        loadError = nil

        async let recorded = api.listLessons()
        async let subjects = api.timetableSubjects()

        do {
            let fresh = try await recorded
            let usable = fresh.filter { $0.segmentCount > 0 }
            archive = LessonSearchIndex(usable)
            OfflineCache.save(usable, as: OfflineCache.Key.lessons)
        } catch {
            // The archive is a list of what was recorded on this iPad. Keeping
            // it readable without the server is the whole point of storing it.
            if archive.lessons.isEmpty { loadError = error }
        }
        // The catalogue is the nicety, not the archive: a server with no
        // timetable connected — or one too old to know the endpoint — simply
        // leaves the grid to the subjects that were actually recorded. It has
        // to be awaited on every path, or the fetch is cancelled on the way out.
        if let fresh = try? await subjects, !fresh.isEmpty {
            catalogue = fresh
            OfflineCache.save(fresh, as: OfflineCache.Key.timetableSubjects)
        }
        loading = false
    }
}

// MARK: - The folder model

/// One folder in the Stunden grid: a subject, and what is filed under it.
struct SubjectFolder: Identifiable {
    let name: String
    let lessons: [BackendAPI.LessonInfo]
    /// The catch-all. It is not a subject, so it is appended after the sort
    /// rather than taking part in one and never competes alphabetically.
    let isOther: Bool

    /// Prefixed out of the way so a real subject actually called "Sonstige"
    /// could still have its own folder beside the catch-all.
    var id: String { isOther ? "\u{1}sonstige" : name }

    var latest: Date? { lessons.map(\.startedAt).max() }
}

extension LessonsView.FolderSort {
    /// Empty folders always trail the ones with something in them: sorting by
    /// what you last recorded should not put fourteen untouched subjects on top.
    func areInOrder(_ lhs: SubjectFolder, _ rhs: SubjectFolder) -> Bool {
        switch self {
        case .name:
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        case .recent:
            switch (lhs.latest, rhs.latest) {
            case let (left?, right?) where left != right: return left > right
            case (_?, _?): return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            case (nil, _?): return false
            case (_?, nil): return true
            case (nil, nil): return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        case .count:
            if lhs.lessons.count != rhs.lessons.count {
                return lhs.lessons.count > rhs.lessons.count
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}

extension [BackendAPI.LessonInfo] {
    var sortedNewestFirst: [BackendAPI.LessonInfo] {
        sorted { $0.startedAt > $1.startedAt }
    }
}

// The subject a folder opens — the board of its recordings — lives in
// SubjectView.swift.
