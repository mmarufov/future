import SwiftUI
import AppKit

enum Room: Equatable { case valley, branches, lab, help, create, archive, editor, threads(Int), diary(Int) }
enum Page: Equatable, Hashable {
    case journal, residents, valley, person(Int), place(Int), evidence(Int), contrast
}

struct Frame {
    let world: World
    let other: World?
    let series: [Census]
    let otherSeries: [Census]
    let diff: Difference?
    init(history: History, book: Chronicle) {
        let time = book.cursor
        // Start the control lane first. The cache is shared only via immutable snapshots.
        let control = book.comparison.map { id in
            TaskLane { history.world(book, id, at: time) }
        }
        let active = history.world(book, book.selected, at: time)
        world = active
        other = control?.result()
        series = history.series(book, book.selected, through: time)
        otherSeries = book.comparison.map { history.series(book, $0, through: time) } ?? []
        diff = other.map { Difference($0, active) }
    }
}
private final class TaskLane: @unchecked Sendable {
    private let group = DispatchGroup()
    private var state: World?
    init(work: @escaping @Sendable () -> World) {
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            state = work()
            group.leave()
        }
    }
    func result() -> World { group.wait(); return state! }
}

struct ShelfItem: Identifiable {
    var id: UUID
    var saved: Date
    var book: Chronicle
}
struct Shelf {
    let root: URL
    init() {
        let override = ProcessInfo.processInfo.environment["FRACTURE_HOME"]
        let base = override.map { URL(fileURLWithPath: $0) } ??
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fracture")
        root = base.appendingPathComponent("Worlds", isDirectory: true)
    }
    func save(_ book: Chronicle, _ key: UUID) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try book.data().write(to: root.appendingPathComponent(key.uuidString).appendingPathExtension("fracture"), options: .atomic)
    }
    func all() -> [ShelfItem] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls.compactMap { url -> ShelfItem? in
            guard url.pathExtension == "fracture", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                  let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  let book = try? Chronicle.load(Data(contentsOf: url)) else { return nil }
            return ShelfItem(id: id, saved: date, book: book)
        }.sorted { $0.saved > $1.saved }
    }
}

final class Studio: ObservableObject {
    @Published private(set) var book: Chronicle
    @Published private(set) var frame: Frame
    @Published var room: Room = .valley
    @Published var path: [Page] = [.journal]
    @Published var running = false
    @Published var pace = 1
    @Published var camera = AtlasCamera()
    @Published var night = false
    @Published var season = 1
    @Published var autoSeason = false
    @Published var labels = true
    @Published var exclusive = false
    @Published var sound = true
    @Published var wide = false
    @Published var busy = false
    @Published var notice = ""
    @Published var progress: Int?
    @Published var editPerson: Int?
    @Published var editPlace: Int?
    @Published var errorText: String?
    private var toastID = UUID()
    private var nextTick = Date.distantPast
    private var pending: Int?
    private var afterSeek: (() -> Void)?
    private var key: UUID
    private(set) var history: History
    let shelf = Shelf()
    var world: World { frame.world }
    var other: World? { frame.other }
    var branch: Branch { book[book.selected] }
    var control: Branch? { book.comparison.map { book[$0] } }
    var page: Page { path.last ?? .journal }
    var person: Int? { if case .person(let i) = page { return i }; return nil }
    var place: Int? { if case .place(let i) = page { return i }; return nil }
    var savedID: UUID { key }
    var watched: Set<Int> {
        var ids = book.families
        if !ids.isEmpty {
            for p in world.people.values.sorted(by: { $0.born < $1.born }) where p.parents.contains(where: ids.contains) { ids.insert(p.id) }
        }
        return ids.union(book.bookmarks)
    }

    init() {
        let existing = shelf.all().first
        key = existing?.id ?? UUID()
        let start = existing?.book ?? Chronicle(seed: 731)
        let cache = History(seed: start.seed)
        history = cache
        book = start
        frame = Frame(history: cache, book: start)
        if start.comparison != nil { path = [.contrast] }
        save()
    }
    func save() {
        do { try shelf.save(book, key) }
        catch { errorText = "Autosave failed. " + error.localizedDescription }
    }
    func chime(_ name: String = "Tink") {
        if sound { NSSound(named: NSSound.Name(name))?.play() }
    }
    func toast(_ message: String) {
        notice = message
        let token = UUID()
        toastID = token
        DispatchQueue.main.asyncAfter(deadline: .now()+4) { [weak self] in
            if self?.toastID == token { self?.notice = "" }
        }
    }
    func show(_ next: Room) {
        if busy { running = false; afterSeek = { [weak self] in self?.show(next) }; return }
        running = false
        room = next
    }
    func open(_ next: Page, focus: Bool = false) {
        wide = false
        if next != page { path.append(next) }
        running = false
        if focus {
            if case .place(let i) = next { camera.focus(i) }
            if case .person(let i) = next {
                if let p = world.people[i] { camera.locate(p,in:world) }
                else if let a = other, let p = a.people[i] { camera.locate(p,in:a) }
            }
        }
    }
    func tab(_ p: Page) { path = [p]; wide = false }
    func mark(_ id: Int, family: Bool = false) {
        guard !busy else { return }
        if family {
            if !book.families.insert(id).inserted { book.families.remove(id) }
        } else if !book.bookmarks.insert(id).inserted { book.bookmarks.remove(id) }
        save()
        chime()
    }
    func beginEdit(_ who: Int? = nil, _ whereID: Int? = nil) {
        if busy { running = false; afterSeek = { [weak self] in self?.beginEdit(who,whereID) }; return }
        guard book.cursor < horizon else { toast("Rewind to an earlier year to branch."); return }
        guard book.branches.count < 128 else { toast("This archive holds 128 branches. Prune a leaf in Timelines."); return }
        editPerson = who ?? person
        editPlace = whereID ?? (who == nil ? place : nil)
        show(.editor)
    }
    func fork(_ action: Intervention?, named: String) {
        var b = book
        guard b.split(action, name: named.isEmpty ? nil : named) != nil else { return }
        chime("Glass")
        room = .valley
        wide = false
        display(b, page: .contrast)
    }
    func go(_ id: Int, against other: Int? = nil, year: Int? = nil, page: Page? = nil) {
        if busy { running = false; afterSeek = { [weak self] in self?.go(id,against:other,year:year,page:page) }; return }
        var b = book
        b.inspect(id, versus: other, year: year)
        room = .valley
        running = false
        display(b, page: page ?? (other != nil ? .contrast : .journal))
    }
    func prune(_ id: Int) {
        var b = book
        if b.prune(id) { display(b, page: b.comparison == nil ? .journal : .contrast) }
    }
    func load(_ b: Chronicle, id: UUID = UUID()) {
        guard !busy else { return }
        running = false
        key = id
        history = History(seed: b.seed)
        camera = AtlasCamera()
        exclusive = false
        room = .valley
        wide = false
        display(b, page: b.comparison != nil ? .contrast : .journal)
    }
    func replay(_ seed: UInt64, _ prefix: [Int:Intervention], _ fork: Int, _ action: Intervention, _ end: Int) {
        do {
            var trial = try Chronicle.trial(seed:seed,prefix:prefix,fork:fork,action:action,end:end)
            if let bundle = Casebook.report, bundle.seed == seed, bundle.prefix == prefix, bundle.fork == fork, bundle.end == end,
               let match = bundle.results.first(where: { $0.action == action }) {
                trial.branches[trial.branches.count-1].name = "Trial #\(match.id+1)"
            }
            load(trial)
        }
        catch { errorText = error.localizedDescription }
    }
    func exportFile() {
        running = false
        if busy { afterSeek = { [weak self] in self?.exportFile() }; return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Valley-\(book.seed)-\(world.year).fracture"
        if panel.runModal() == .OK, let url = panel.url {
            do { try book.data().write(to: url, options: .atomic); toast("Archive exported") }
            catch { errorText = error.localizedDescription }
        }
    }
    func importFile() {
        running = false
        if busy { afterSeek = { [weak self] in self?.importFile() }; return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= 4_000_000 else { throw ArchiveError.invalid }
                load(try Chronicle.load(Data(contentsOf: url)))
            } catch { errorText = error.localizedDescription }
        }
    }
    func tick(_ now: Date) {
        guard running, !busy, now >= nextTick, room == .valley else { return }
        if book.cursor >= horizon { running = false; return }
        nextTick = now.addingTimeInterval([1.7,0.7,0.2,0.06][pace])
        seek(book.cursor+1, pause: false)
    }
    func seek(_ year: Int, pause: Bool = true) {
        if pause { running = false }
        if busy { pending = year; return }
        var b = book
        b.seek(year)
        if b.cursor != book.cursor { display(b, page: nil) }
    }
    private func display(_ b: Chronicle, page target: Page?) {
        guard !busy else { return }
        busy = true
        progress = b.cursor
        let cache = history
        DispatchQueue.global(qos: .userInitiated).async {
            let value = Frame(history: cache, book: b)
            DispatchQueue.main.async { [self] in
                let advancing = world.year+1 == b.cursor && target == nil
                if b.comparison == nil { exclusive = false }
                frame = value
                book = b
                if let t = target { tab(t) }
                else {
                    path.removeAll { item in
                        if case .evidence(let i) = item { return !value.world.events.indices.contains(i) }
                        return false
                    }
                }
                if autoSeason { season = (world.year / 2) % 4 }
                busy = false
                progress = nil
                if let year = pending {
                    pending = nil
                    if year != b.cursor { seek(year); return }
                }
                if advancing && (!b.bookmarks.isEmpty || !b.families.isEmpty) {
                    let watchedIDs = watched
                    if let news = world.events.reversed().prefix(while: { $0.year == b.cursor }).first(where: {
                        [.birth,.death,.union,.discovery,.career,.move].contains($0.kind) && !$0.people.allSatisfy { !watchedIDs.contains($0) }
                    }) { toast(news.title); chime() }
                }
                if book.cursor == horizon { running = false }
                save()
                if let action = afterSeek { afterSeek = nil; action() }
            }
        }
    }
}
