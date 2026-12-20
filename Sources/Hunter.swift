import Foundation
import Darwin

/// The report is a collection of recipes. Never persist a copy of the world per experiment.
struct HuntPlan: Codable, Equatable, Sendable {
    var trials = 384
    var years = 40
    var workers = 3
    var memoryMiB = 2048
    var diskMiB = 8
    var minutes = 30
    var valid: Bool {
        (1...8192).contains(trials) && (1...200).contains(years) &&
        (1...8).contains(workers) && (1...16384).contains(memoryMiB) &&
        (1...64).contains(diskMiB) && (1...720).contains(minutes)
    }
}

enum HuntStop: String, Codable {
    case running = "Searching"
    case cancelled = "Cancelled"
    case finished = "Complete"
    case exhausted = "All candidates tested"
    case memory = "Memory limit"
    case clock = "Time limit"
    case storage = "Storage limit"
    case file = "Could not save"
    case mismatch = "Recipe mismatch"
}

struct HuntReport: Codable, Sendable {
    var version = 1
    var seed: UInt64
    var prefix: [Int:Intervention]
    var fork: Int
    var plan: HuntPlan
    var control: HuntTotals?
    var available = 0
    var results: [HuntFinding] = []
    var seconds = 0.0
    var peakMiB = 0
    var status: HuntStop = .running
    var end: Int { fork + plan.years }
    var goal: Int { available == 0 ? plan.trials : min(plan.trials, available) }
    var valid: Bool {
        version == 1 && plan.valid && (0..<200).contains(fork) && end <= 200 &&
        prefix.count <= 126 && prefix.keys.allSatisfy { $0 > 0 && $0 <= fork } &&
        prefix.values.allSatisfy { $0.isSafe } &&
        (0...1_000_000).contains(available) && seconds >= 0 && peakMiB >= 0 &&
        results.count <= plan.trials && (control?.valid ?? results.isEmpty) &&
        Set(results.map(\.id)).count == results.count &&
        results.allSatisfy {
            (0..<goal).contains($0.id) && $0.trace.count == plan.years && $0.action.isSafe &&
            $0.totals.valid && $0.trace.allSatisfy { (0...1_000_000).contains($0) } &&
            (0...1_000_000).contains($0.bornA) && (0...1_000_000).contains($0.bornB)
        }
    }
    func origin() -> World {
        var w = World(seed: seed)
        while w.year < fork { w.step(prefix[w.year + 1]) }
        return w
    }
    func encode() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
    static func load(_ url: URL) throws -> Self {
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 64 << 20
        else { throw CocoaError(.fileReadTooLarge) }
        let data = try Data(contentsOf: url)
        let result = try JSONDecoder().decode(Self.self, from: data)
        guard result.valid else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }
}

struct HuntTotals: Codable, Equatable, Sendable {
    var residents: Int
    var savings: Int
    var technologies: Int
    var forest: Int
    var valid: Bool {
        (0...1_000_000).contains(residents) && (0...1_000_000_000).contains(savings) &&
        (0...World.techNames.count).contains(technologies) && (0...600).contains(forest)
    }
    init(_ w: World) {
        residents = w.population
        savings = w.wealth
        technologies = w.discoveries.count
        forest = w.districts.reduce(0) { $0 + $1.forest }
    }
}

struct HuntFinding: Codable, Identifiable, Equatable, Sendable {
    var id: Int
    var action: Intervention
    var title: String
    var trace: [Int]
    var totals: HuntTotals
    var bornA: Int
    var bornB: Int
    var careers: Int
    var partners: Int
    var relocations: Int
    var example: String?
    var lives: Int { trace.last ?? 0 }
    var births: Int { bornA + bornB }
    var peak: Int { trace.max() ?? 0 }
    var broad: Bool { action.huntBroad }
}

extension Intervention {
    fileprivate var huntBroad: Bool {
        switch self {
        case .bridge, .school, .workshop, .drought, .education: return true
        default: return false
        }
    }
    private func label(_ w: World, _ id: Int) -> String { w.people[id]?.name ?? "Resident \(id)" }
    fileprivate func huntTitle(_ w: World) -> String {
        switch self {
        case let .detour(p, d): return "\(label(w, p)) visits \(w.districts[d].name)"
        case let .introduce(a, b): return "Introduce \(label(w, a)) and \(label(w, b))"
        case let .grant(p, n): return "Give \(label(w, p)) \(n) " + (n == 1 ? "coin" : "coins")
        case let .book(p): return "Give \(label(w, p)) a book"
        case let .vocation(p, job): return "\(label(w, p)) becomes a \(job.rawValue)"
        case .bridge: return "Build the bridge"
        case let .school(d): return "Build a school in \(w.districts[d].name)"
        case let .workshop(d): return "Open a workshop in \(w.districts[d].name)"
        case let .drought(d): return "Drought in \(w.districts[d].name)"
        case .education: return "Expand access to education"
        }
    }
}

/// A stream for the search order alone. Never feeds back into the world.
private struct HuntOrder {
    var value: UInt64
    mutating func permute<T>(_ items: inout [T]) {
        guard items.count > 1 else { return }
        for i in stride(from: items.count - 1, through: 1, by: -1) {
            value = value &* 6364136223846793005 &+ 1442695040888963407
            items.swapAt(i, Int((value >> 17) % UInt64(i + 1)))
        }
    }
}

/// Store the controlled dimensions per census. Keeping World here would pin every event prefix.
struct HuntCensus {
    let people: [Int:Person]
    init(_ w: World) { people = w.people.filter { $0.value.alive } }

    func different(from w: World) -> Int {
        var count = people.count
        for (id, p) in w.people where p.alive {
            guard let a = people[id] else { count += 1; continue }
            if a.job == p.job, a.home == p.home, a.partner == p.partner, a.culture == p.culture,
               a.knowledge == p.knowledge, a.friends.keys == p.friends.keys {
                count -= 1
            }
        }
        return count
    }
}

enum HuntExperiment {
    /// Generate each intervention at most once and exclude control routes and existing friends.
    static func candidates(_ w: World, firstYear: World) -> [Intervention] {
        var rng = HuntOrder(value: w.seed &+ UInt64(w.year) &* 997)
        var people = w.people.values.filter { $0.alive && $0.age(w.year) >= 18 }.map(\.id).sorted()
        rng.permute(&people)
        var tiny = [Intervention](), broad = [Intervention]()
        for (i, p) in people.enumerated() {
            guard let person = w.people[p] else { continue }
            for d in w.districts where firstYear.people[p]?.route != d.id {
                tiny.append(.detour(p, d.id))
            }
            tiny += [.grant(p, 1), .grant(p, 5)]
            if person.skill < 100 { tiny.append(.book(p)) }
            for j in 1..<people.count {
                let other = people[(i+j) % people.count]
                if person.friends[other] == nil && person.partner != other {
                    tiny.append(.introduce(min(p, other), max(p, other)))
                    break
                }
            }
        }
        var seen = Set<Intervention>()
        tiny = tiny.filter { seen.insert($0).inserted }
        if !w.bridge { broad.append(.bridge) }
        if !w.education { broad.append(.education) }
        for d in w.districts {
            broad += [.school(d.id), .workshop(d.id), .drought(d.id)]
        }
        rng.permute(&tiny)
        rng.permute(&broad)
        // Two strata: include region-wide shocks even in short runs. Keep separate rankings.
        for (i, action) in broad.enumerated() { tiny.insert(action, at: min(3 + i * 6, tiny.count)) }
        return tiny
    }

    static func compare(_ a: World, _ b: World, id: Int, action: Intervention, title: String, trace: [Int]) -> HuntFinding {
        var jobs = 0, homes = 0, partners = 0, onlyA = 0, onlyB = 0
        var witness: Person?
        func consider(_ p: Person) {
            if witness == nil || (p.born, p.id) < (witness!.born, witness!.id) { witness = p }
        }
        for (key, p) in a.people {
            guard let q = b.people[key] else { onlyA += 1; consider(p); continue }
            guard p.alive && q.alive else { continue }
            if p.home != q.home { homes += 1 }
            if p.partner != q.partner { partners += 1 }
            if p.job != q.job { jobs += 1 }
        }
        for (key, p) in b.people where a.people[key] == nil { onlyB += 1; consider(p) }
        let example = witness.map { p in
            "\(p.name) was born in year \(p.born) only in " + (a.people[p.id] == nil ? "the alternative." : "the control.")
        }
        return HuntFinding(id: id, action: action, title: title, trace: trace, totals: HuntTotals(b),
                           bornA: onlyA, bornB: onlyB, careers: jobs, partners: partners, relocations: homes, example: example)
    }

    /// Independent paired rerun from seed, including the entire inherited intervention prefix.
    static func reproduce(_ report: HuntReport, _ finding: HuntFinding) -> Bool {
        guard report.valid else { return false }
        let base = report.origin()
        var a = base, b = base, trace = [Int]()
        while a.year < report.end {
            let first = a.year == report.fork
            a.step()
            if first {
                let choices = candidates(base, firstYear: a)
                guard choices.indices.contains(finding.id), choices[finding.id] == finding.action else { return false }
            }
            b.step(first ? finding.action : nil)
            trace.append(HuntCensus(a).different(from: b))
        }
        return HuntTotals(a) == report.control &&
            compare(a, b, id: finding.id, action: finding.action, title: finding.action.huntTitle(base), trace: trace) == finding
    }
}

enum HuntRank: String, CaseIterable {
    case reach = "Lives"
    case families = "Births"
    case economy = "Savings"
    case delayed = "Delayed"
    case fading = "Fading"
    case resilient = "Resilience"
    case frontier = "Frontier"
    var description: String {
        switch self {
        case .reach: return "Personal changes with the most differing lives at the final census."
        case .families: return "Personal changes with the most births exclusive to either history."
        case .economy: return "Personal changes with the largest absolute gap in total savings."
        case .delayed: return "Personal changes with a zero trace for the first quarter, ranked by final differing lives."
        case .fading: return "Personal changes ranked by peak minus final differing lives."
        case .resilient: return "District and society changes with the fewest differing lives at the end."
        case .frontier: return "Personal changes unbeaten across differing lives, exclusive births and the absolute savings gap."
        }
    }
    func sort(_ report: HuntReport) -> [HuntFinding] {
        let savings = report.control?.savings ?? 0
        func gap(_ r: HuntFinding) -> Int { abs(r.totals.savings - savings) }
        func score(_ r: HuntFinding) -> Int {
            switch self {
            case .reach, .delayed, .frontier: return r.lives
            case .families: return r.births
            case .economy: return gap(r)
            case .fading: return r.peak - r.lives
            case .resilient: return -r.lives
            }
        }
        var ranked = report.results.filter { $0.broad == (self == .resilient) }
        if self == .delayed {
            ranked = ranked.filter { $0.lives > 0 && $0.trace.prefix(max(1, $0.trace.count / 4)).allSatisfy { $0 == 0 } }
        }
        if self == .frontier {
            var front: [HuntFinding] = []
            func dominates(_ a: HuntFinding, _ b: HuntFinding) -> Bool {
                a.lives >= b.lives && a.births >= b.births && gap(a) >= gap(b) &&
                (a.lives > b.lives || a.births > b.births || gap(a) > gap(b))
            }
            for r in ranked where !front.contains(where: { dominates($0, r) }) {
                front.removeAll { dominates(r, $0) }
                front.append(r)
            }
            ranked = front
        }
        return ranked.sorted { a, b in
            let sa = score(a), sb = score(b)
            return sa == sb ? a.id < b.id : sa > sb
        }
    }
}

private final class HuntBatch: @unchecked Sendable {
    private let lock = NSLock()
    private var results: [HuntFinding] = []
    func append(_ r: HuntFinding) {
        lock.lock()
        results.append(r)
        lock.unlock()
    }
    func sorted() -> [HuntFinding] {
        lock.lock()
        defer { lock.unlock() }
        return results.sorted { $0.id < $1.id }
    }
}

/// Single writer for reports. A worker mutates one private history and produces one result.
/// Limits are checked cooperatively between simulation years, including while building the control.
final class HuntJob: @unchecked Sendable {
    private let condition = NSCondition()
    private var pausedAt: TimeInterval?
    private var started = ProcessInfo.processInfo.systemUptime
    private var stopped: HuntStop?
    private var peak = 0
    private let initial: HuntReport
    private let destination: URL
    private let rss: () -> Int

    static func residentMiB() -> Int {
        var info = mach_task_basic_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        if status == KERN_SUCCESS { return Int(info.resident_size >> 20) }
        var usage = rusage()
        return getrusage(RUSAGE_SELF, &usage) == 0 ? Int(usage.ru_maxrss >> 20) : Int.max
    }

    init(_ report: HuntReport, to url: URL, resident: @escaping () -> Int = HuntJob.residentMiB) {
        initial = report
        destination = url
        rss = resident
    }
    func pause() {
        condition.lock()
        if pausedAt == nil { pausedAt = ProcessInfo.processInfo.systemUptime }
        condition.unlock()
    }
    func resume() {
        condition.lock()
        if let at = pausedAt {
            started += ProcessInfo.processInfo.systemUptime - at
            pausedAt = nil
        }
        condition.broadcast()
        condition.unlock()
    }
    func cancel() { stop(.cancelled) }
    private func stop(_ reason: HuntStop) {
        condition.lock()
        stopped = stopped ?? reason
        condition.broadcast()
        condition.unlock()
    }
    private func elapsed() -> Double {
        initial.seconds + (pausedAt ?? ProcessInfo.processInfo.systemUptime) - started
    }
    private func permit() -> Bool {
        condition.lock()
        defer { condition.unlock() }
        while pausedAt != nil && stopped == nil { condition.wait() }
        if stopped != nil { return false }
        peak = max(peak, rss())
        if elapsed() >= Double(initial.plan.minutes * 60) { stopped = .clock }
        if peak >= initial.plan.memoryMiB { stopped = .memory }
        return stopped == nil
    }

    @discardableResult
    func run(from source: World? = nil, update: (HuntReport) -> Void = { _ in }) -> HuntReport {
        var report = initial
        report.status = .running
        guard report.valid else { report.status = .mismatch; return report }
        let budget = report.plan.diskMiB << 20
        var lastSave = -Double.infinity
        func save(final: Bool = false) {
            condition.lock()
            report.seconds = elapsed()
            report.peakMiB = max(report.peakMiB, peak)
            if final {
                report.status = stopped ?? (report.available < report.plan.trials ? .exhausted : .finished)
            }
            condition.unlock()
            if !final && report.seconds - lastSave < 0.5 { return }
            report.results.sort { $0.id < $1.id }
            do {
                let data = try report.encode()
                guard data.count <= budget else {
                    report.status = .storage
                    stop(.storage)
                    return
                }
                try data.write(to: destination, options: .atomic)
                lastSave = report.seconds
            } catch {
                report.status = .file
                stop(.file)
            }
            update(report)
        }

        guard permit() else { save(final: true); return report }
        var world = source ?? World(seed: report.seed)
        while world.year < report.fork {
            guard permit() else { save(final: true); return report }
            world.step(report.prefix[world.year + 1])
        }
        guard world.year == report.fork, world.seed == report.seed else {
            report.status = .mismatch
            return report
        }
        let base = world
        var samples = [HuntCensus](), candidates = [Intervention]()
        while world.year < report.end {
            guard permit() else { save(final: true); return report }
            world.step()
            if samples.isEmpty { candidates = HuntExperiment.candidates(base, firstYear: world) }
            samples.append(HuntCensus(world))
        }
        let choices = candidates, control = world, counts = samples
        let summary = HuntTotals(control)
        if let old = report.control {
            guard old == summary, report.results.allSatisfy({
                choices.indices.contains($0.id) && choices[$0.id] == $0.action
            }) else { report.status = .mismatch; return report }
        }
        report.control = summary
        report.available = choices.count
        let existing = Set(report.results.map(\.id))
        let pending = (0..<report.goal).filter { !existing.contains($0) }
        let width = min(report.plan.workers, max(1, ProcessInfo.processInfo.activeProcessorCount))
        save()
        // A conservative reservation for metadata growth. Encoded bytes are checked again on write.
        var bytes = ((try? report.encode().count) ?? budget) + 128
        for first in stride(from: 0, to: pending.count, by: width) {
            if !permit() { break }
            let batch = HuntBatch()
            DispatchQueue.concurrentPerform(iterations: min(width, pending.count - first)) { offset in
                let i = pending[first + offset]
                let action = choices[i]
                var fork = base, trace = [Int]()
                for (year, census) in counts.enumerated() {
                    guard self.permit() else { return }
                    fork.step(year == 0 ? action : nil)
                    trace.append(census.different(from: fork))
                }
                batch.append(HuntExperiment.compare(control, fork, id: i, action: action,
                                                    title: action.huntTitle(base), trace: trace))
            }
            for row in batch.sorted() {
                bytes += ((try? JSONEncoder().encode(row).count) ?? budget) + 1
                if bytes > budget { stop(.storage); break }
                report.results.append(row)
            }
            save()
        }
        save(final: true)
        return report
    }
}
