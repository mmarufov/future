// Run from the repository root. See docs/Performance.md for the build command.
import Foundation
import Darwin

private func clockTime() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1e9
}
private func fmt(_ n: Double) -> String { String(format: "%.3f", n) }

private func rss() -> Double {
    var info = mach_task_basic_info_data_t()
    var size = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<natural_t>.size)
    let code = withUnsafeMutablePointer(to: &info) { ptr in
        ptr.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &size)
        }
    }
    precondition(code == KERN_SUCCESS)
    return Double(info.resident_size) / 1048576
}
private func latency(_ label: String, _ seconds: [Double]) {
    let samples = seconds.sorted()
    func percentile(_ fraction: Double) -> String {
        fmt(1000 * samples[Int(ceil(Double(samples.count) * fraction))-1])
    }
    print("\(label) n=\(samples.count) median=\(percentile(0.50)) ms p95=\(percentile(0.95)) ms max=\(percentile(1)) ms")
}

private struct Result: Equatable {
    let seed, exposure, alive, savings, records: Int
}
private final class Results: @unchecked Sendable {
    let lock = NSLock()
    private var entries = [Result]()
    func add(_ item: Result) {
        lock.lock()
        entries.append(item)
        lock.unlock()
    }
    func ordered() -> [Result] { entries.sorted { $0.seed < $1.seed } }
}

@main struct Bench {
    static let seed: UInt64 = 731
    static let splitYear = 40

    static func branchMemory() throws {
        var book = Chronicle(seed: seed, year: splitYear)
        let history = History(seed: seed)
        let point = history.world(book, 0, at: splitYear)
        let before = rss(), bytes = try book.data().count
        print("Origin y=40 population=\(point.population) events=\(point.events.count) resident=\(fmt(before)) MiB archive=\(bytes) B")
        var final = before
        for d in 0...2 {
            book.inspect(0, year: splitYear)
            let branch = book.split(.school(d))!
            book.seek(100)
            let head = history.world(book, branch, at: 100)
            final = rss()
            print("+branch \(d+1) y=100 population=\(head.population) events=\(head.events.count) resident=\(fmt(final)) MiB")
        }
        let data = try book.data()
        let loaded = try Chronicle.load(data)
        precondition(book == loaded)
        print("3 added branches with checkpoints, resident delta per branch=\(fmt((final-before)/3)) MiB, archive=\(data.count) B")
        let live = history.world(book, book.selected, at: 100)
        var fromDisk = [Double]()
        for _ in 0..<7 {
            let start = clockTime()
            let archive = try Chronicle.load(data)
            let scratch = History(seed: archive.seed)
            let restored = scratch.world(archive, archive.selected, at: archive.cursor)
            fromDisk.append(clockTime()-start)
            precondition(live == restored)
        }
        latency("Archive bytes to rebuilt world at y=100", fromDisk)
    }

    static func kernel() {
        var reference = [Result]()
        for workers in [1,2,4,8] {
            let sink = Results()
            let start = clockTime()
            DispatchQueue.concurrentPerform(iterations: workers) { lane in
                for seed in stride(from: lane, to: 8, by: workers) {
                    var world = World(seed: UInt64(seed))
                    var exposure = 0
                    for _ in 1...120 {
                        exposure += world.population
                        world.step()
                    }
                    sink.add(Result(seed: seed, exposure: exposure, alive: world.population, savings: world.wealth, records: world.events.count))
                }
            }
            let time = clockTime()-start
            let results = sink.ordered()
            if workers == 1 { reference = results }
            precondition(reference == results && results.count == 8)
            let exposures = results.reduce(0) { $0 + $1.exposure }
            print("lanes=\(workers) ticks=960 exposures=\(exposures) seconds=\(fmt(time)) years/min=\(Int(960*60/time)) residents/s=\(Int(Double(exposures)/time))")
        }
    }

    static func forks() {
        var book = Chronicle(seed: seed, year: splitYear)
        let history = History(seed: seed)
        let w = history.world(book,0,at: splitYear)
        let people = w.people.values.filter { $0.alive }.map(\.id).sorted()
        var make = [Double](), step = [Double]()
        for i in 0..<64 {
            book.inspect(0,year: splitYear)
            let action = Intervention.detour(people[i],(w.plannedRoute(people[i])! + 1) % 6)
            let start = clockTime()
            let b = book.split(action)!
            let split = clockTime()
            let child = history.world(book,b,at: splitYear+1)
            let end = clockTime()
            make.append(split-start)
            step.append(end-start)
            precondition(child.year == 41 && child.events[w.events.count].kind == .intervention)
        }
        latency("Chronicle.split only", make)
        latency("Split to first altered census", step)
    }

    static func seeks() {
        let book = Chronicle(seed: seed, year: 200)
        let history = History(seed: seed)
        _ = history.world(book,0,at: 200)
        var samples = [Double]()
        for i in 1...200 {
            let y = i * 79 % 200
            let start = clockTime()
            let state = history.world(book,0,at: y)
            samples.append(clockTime()-start)
            precondition(state.year == y)
        }
        latency("Warm single-line random seek",samples)
    }

    static func comparison() {
        var book = Chronicle(seed: seed, year: splitYear)
        let history = History(seed: seed)
        _ = history.world(book,0,at: splitYear)
        let branch = book.split(.school(3))!
        book.seek(100)
        let graph = book
        var samples = [Double](), diverged = 0
        for year in (splitYear+1)...100 {
            let start = clockTime()
            DispatchQueue.concurrentPerform(iterations: 2) { index in
                _ = history.world(graph,index,at: year)
            }
            let a = history.world(graph,0,at: year)
            let b = history.world(graph,branch,at: year)
            let diff = Difference(a,b)
            diverged += diff.changed.count + diff.onlyA.count + diff.onlyB.count
            samples.append(clockTime()-start)
        }
        precondition(diverged > 0)
        latency("Synchronized pair plus difference", samples)
        print("paired years/min=\(Int(3600 / samples.reduce(0,+)))")
    }

    static func endurance() {
        let start = clockTime()
        var w = World(seed: seed)
        var low = w.population, high = low
        for _ in 1...500 {
            w.step()
            precondition(w.stockAtStart + w.harvest == w.stock + w.consumed + w.loss)
            precondition(w.balanceAtStart + w.issued == w.balance + w.spent)
            low = min(low,w.population)
            high = max(high,w.population)
        }
        print("Long run y=500 population=\(w.population) range=\(low)...\(high) events=\(w.events.count) seconds=\(fmt(clockTime()-start))")
    }

    static func main() throws {
        print(ProcessInfo.processInfo.operatingSystemVersionString)
        try branchMemory()
        kernel()
        forks()
        seeks()
        comparison()
        endurance()
    }
}
