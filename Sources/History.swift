import Foundation
import CryptoKit

let horizon = 200

struct Branch: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    var name: String
    let parent: Int?
    let fork: Int       // last common census, action affects fork + 1
    let action: Intervention?
    var head: Int
}

struct Chronicle: Codable, Equatable, Sendable {
    let seed: UInt64
    var branches: [Branch]
    var next = 1
    var selected = 0
    var comparison: Int?
    var cursor: Int
    var bookmarks = Set<Int>()
    var families = Set<Int>()

    init(seed: UInt64, year: Int = 12) {
        self.seed = seed
        cursor = year
        branches = [Branch(id: 0, name: "Origin", parent: nil, fork: 0, action: nil, head: year)]
    }
    subscript(id: Int) -> Branch {
        branches.first { $0.id == id }!
    }
    func lineage(_ id: Int) -> [Branch] {
        var result: [Branch] = []
        var node = self[id]
        while let p = node.parent { result.append(node); node = self[p] }
        return result.reversed()
    }
    func ancestor(_ id: Int, at year: Int) -> Int {
        var node = self[id]
        while let parent = node.parent, node.fork >= year { node = self[parent] }
        return node.id
    }
    func commands(_ id: Int, through year: Int) -> [Int:Intervention] {
        var actions: [Int:Intervention] = [:]
        for node in lineage(id) where node.fork < year {
            if let action = node.action { actions[node.fork + 1] = action }
        }
        return actions
    }
    mutating func seek(_ year: Int) {
        cursor = min(horizon, max(0, year))
        for i in branches.indices where branches[i].id == selected || branches[i].id == comparison {
            branches[i].head = max(cursor, branches[i].head)
        }
    }
    mutating func inspect(_ id: Int, versus other: Int? = nil, year: Int? = nil) {
        selected = id
        comparison = other == id ? nil : other
        seek(year ?? self[id].head)
    }
    @discardableResult mutating func split(_ action: Intervention?, name: String? = nil) -> Int? {
        guard cursor < horizon, branches.count < 128 else { return nil }
        let parent = ancestor(selected, at: cursor)
        let names = ["Vesper", "Aster", "Solace", "Iris", "Cinder", "Sylvan", "Tide", "Indigo", "Rune", "Dawn"]
        let title = name ?? (next <= names.count ? names[next-1] : "Branch \(next)")
        let branch = Branch(id: next, name: title, parent: parent, fork: cursor, action: action, head: cursor + 1)
        branches.append(branch)
        next += 1
        inspect(branch.id, versus: parent, year: branch.head)
        return branch.id
    }
    mutating func prune(_ id: Int) -> Bool {
        guard id != 0, let index = branches.firstIndex(where: { $0.id == id }),
              !branches.contains(where: { $0.parent == id }) else { return false }
        if comparison == id { comparison = nil }
        if selected == id { inspect(branches[index].parent!) }
        branches.remove(at: index)
        return true
    }

    static func trial(seed: UInt64, prefix: [Int:Intervention], fork: Int, action: Intervention, end: Int) throws -> Chronicle {
        guard (0..<horizon).contains(fork), (fork+1...horizon).contains(end),
              prefix.count <= 126, prefix.keys.allSatisfy({$0 > 0 && $0 <= fork}) else { throw ArchiveError.invalid }
        var book = Chronicle(seed: seed, year: 0)
        for year in prefix.keys.sorted() {
            book.seek(year-1)
            book.split(prefix[year])
        }
        book.seek(fork)
        book.split(action, name: "Specimen \(book.next)")
        book.seek(end)
        try book.validate()
        return book
    }

    func validate() throws {
        guard !branches.isEmpty, branches.count <= 128, (0...horizon).contains(cursor),
              (1...1_000_000).contains(next), comparison != selected,
              branches[0].id == 0, branches[0].parent == nil, branches[0].action == nil, branches[0].fork == 0
        else { throw ArchiveError.invalid }
        var known = [Int:Branch]()
        for b in branches {
            guard b.id >= 0, b.id < next, known[b.id] == nil, (0...horizon).contains(b.head),
                  b.name.count <= 64, !b.name.isEmpty else { throw ArchiveError.invalid }
            if b.id != 0 {
                guard let p = b.parent, let parent = known[p], b.fork >= 0, b.fork < b.head,
                      b.fork <= parent.head, p == 0 || b.fork > parent.fork else { throw ArchiveError.invalid }
                if let action = b.action, !action.isSafe { throw ArchiveError.invalid }
            }
            known[b.id] = b
        }
        guard let current = known[selected], cursor <= current.head else { throw ArchiveError.invalid }
        if let c = comparison, (known[c]?.head ?? -1) < cursor { throw ArchiveError.invalid }
    }
    private struct Envelope: Codable {
        let schema: Int
        let payload: Data
        let hash: Data
    }
    func data() throws -> Data {
        try validate()
        let payload = try JSONEncoder().encode(self)
        return try JSONEncoder().encode(Envelope(schema: 1, payload: payload, hash: Data(SHA256.hash(data: payload))))
    }
    static func load(_ data: Data) throws -> Chronicle {
        guard data.count <= 4_000_000 else { throw ArchiveError.invalid }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.schema == 1, envelope.hash == Data(SHA256.hash(data: envelope.payload)) else { throw ArchiveError.invalid }
        let book = try JSONDecoder().decode(Self.self, from: envelope.payload)
        try book.validate()
        return book
    }
}

enum ArchiveError: LocalizedError {
    case invalid
    var errorDescription: String? { "The archive is damaged or belongs to a different simulation version." }
}
extension Intervention {
    var actor: Int? {
        switch self {
        case .book(let i), .grant(let i,_), .vocation(let i,_), .detour(let i,_), .introduce(let i,_): return i
        default: return nil
        }
    }
    var isSafe: Bool {
        switch self {
        case .detour(_, let d), .school(let d), .workshop(let d), .drought(let d): return (0..<6).contains(d)
        case .grant(_, let n): return (1...100).contains(n)
        case .introduce(let a, let b): return a != b
        case .vocation(_, let j): return j != .child
        default: return true
        }
    }
    func label(in world: World) -> String {
        let p = world.people[actor ?? -1]?.name ?? "a traveler"
        func place(_ i: Int) -> String { world.districts.indices.contains(i) ? world.districts[i].name : "the valley" }
        switch self {
        case .detour(_,let d): return "Send \(p) to \(place(d))"
        case .introduce(_,let b): return "Introduce \(p) to \(world.people[b]?.name ?? "a neighbor")"
        case .book: return "Give \(p) a book"
        case .grant(_,let n): return "Give \(p) \(n) coins"
        case .vocation(_,let job): return "Make \(p) a \(job.rawValue)"
        case .bridge: return "Bridge \(place(1)) and \(place(4))"
        case .school(let d): return "Build a school in \(place(d))"
        case .workshop(let d): return "Open a workshop in \(place(d))"
        case .drought(let d): return "Bring drought to \(place(d))"
        case .education: return "Expand access to education"
        }
    }
}

struct Census: Sendable, Equatable {
    let year, population, wealth, technology, food: Int
    init(_ w: World) {
        year = w.year
        population = w.population
        wealth = w.wealth
        technology = w.discoveries.count
        food = w.districts.reduce(0) { $0 + $1.food }
    }
}

// One instance belongs to one chronicle. Both comparison lanes can compute at
// once. The lock protects the index only, never an agent decision or full tick.
final class History: @unchecked Sendable {
    private struct Key: Hashable { let id: Int; let year: Int }
    private let seed: UInt64
    private let lock = NSLock()
    private var cache = [Key:World]()
    private var order = [Key]()
    private var totals = [Key:Census]()
    private var tips = [Int:World]()
    private var tipOrder = [Int]()
    private let capacity: Int
    init(seed: UInt64, capacity: Int = 30) {
        self.seed = seed
        self.capacity = max(2, capacity)
        let start = World(seed: seed)
        store(start, at: Key(id: 0, year: 0), checkpoint: true)
    }
    private func store(_ world: World, at key: Key, checkpoint: Bool) {
        let stats = Census(world)
        lock.lock()
        defer { lock.unlock() }
        totals[key] = stats
        if checkpoint {
            order.removeAll { $0 == key }
            order.append(key)
            cache[key] = world
            if order.count > capacity { cache.removeValue(forKey: order.remove(at: 1)) }
        }
    }
    private func nearest(_ ranges: [(Int,Int)]) -> World {
        lock.lock()
        defer { lock.unlock() }
        var best = cache[Key(id: 0,year: 0)]!
        for (id,end) in ranges.reversed() {
            if let tip = tips[id], tip.year <= end && tip.year >= best.year { best = tip }
            for k in order where k.id == id && k.year <= end && k.year > best.year { best = cache[k]! }
            if best.year == end { break }
        }
        return best
    }
    func world(_ book: Chronicle, _ id: Int, at year: Int) -> World {
        precondition(book.seed == seed && (0...horizon).contains(year))
        let path = [book[0]] + book.lineage(id).filter { $0.fork < year }
        let ranges = path.indices.map { (path[$0].id, $0+1 < path.count ? path[$0+1].fork : year) }
        var result = nearest(ranges)
        for (i,node) in path.enumerated() {
            while result.year < ranges[i].1 {
                result.step(result.year == node.fork ? node.action : nil)
                let k = Key(id: node.id, year: result.year)
                store(result, at: k, checkpoint: result.year % 8 == 0 || (result.year == ranges[i].1 && i+1 < path.count))
            }
        }
        lock.lock()
        let owner = path.last!.id
        tipOrder.removeAll { $0 == owner }
        tips[owner] = result
        tipOrder.append(owner)
        if tipOrder.count > 4 { tips.removeValue(forKey: tipOrder.removeFirst()) }
        lock.unlock()
        return result
    }
    func series(_ book: Chronicle, _ id: Int, through year: Int) -> [Census] {
        let path = [book[0]] + book.lineage(id)
        lock.lock()
        defer { lock.unlock() }
        var i = 0
        return (0...year).compactMap { y in
            if i+1 < path.count && path[i+1].fork < y { i += 1 }
            return totals[Key(id: path[i].id, year: y)]
        }
    }
}

extension Person {
    // Do not compare branch-local offsets into the record log.
    func differs(from b: Person) -> Bool {
        died != b.died || home != b.home || route != b.route || job != b.job ||
        wealth != b.wealth || skill != b.skill || culture != b.culture ||
        partner != b.partner || friends != b.friends || knowledge != b.knowledge
    }
}
struct Difference {
    let onlyA, onlyB, changed: [Int]
    let residentsA, residentsB: [Int]
    init(_ a: World, _ b: World) {
        let left = Set(a.people.keys), right = Set(b.people.keys)
        onlyA = left.subtracting(right).sorted()
        onlyB = right.subtracting(left).sorted()
        changed = left.intersection(right).filter { a.people[$0]!.differs(from: b.people[$0]!) }.sorted()
        func residents(_ w: World) -> [Int] {
            var counts = Array(repeating: 0, count: w.districts.count)
            for p in w.people.values where p.alive { counts[p.home] += 1 }
            return counts
        }
        residentsA = residents(a)
        residentsB = residents(b)
    }
}
