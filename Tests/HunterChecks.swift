import Foundation

@main
struct HunterChecks {
    static func main() throws {
        let directory = URL(fileURLWithPath: ".context/tmp/hunt-tests-\(UUID().uuidString)")
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var ok = false
        defer { if ok { try? fm.removeItem(at: directory) } }
        func file(_ n: String) -> URL { directory.appendingPathComponent(n + ".json") }

        let seed: UInt64 = 731
        let plan = HuntPlan(trials: 24, years: 12, workers: 1)
        let request = HuntReport(seed: seed, prefix: [2:.grant(1, 1), 5:.school(0)], fork: 8, plan: plan)
        let source = request.origin()
        var next = source
        next.step()
        let candidates = HuntExperiment.candidates(source, firstYear: next)
        precondition(candidates.count > plan.trials && Set(candidates).count == candidates.count)
        for action in candidates {
            if case let .detour(p,d) = action {
                precondition(source.plannedRoute(p) != d && source.people[p]?.alive == true)
            }
        }
        let control = HuntJob(request, to: file("single")).run(from: source)
        precondition(control.status == .finished && control.results.count == plan.trials)
        precondition(control.results.contains { $0.broad } && control.results.contains { !$0.broad })
        precondition(source == request.origin())
        let saved = try HuntReport.load(file("single"))
        precondition(saved.results == control.results && saved.prefix == request.prefix)
        precondition(saved.results.allSatisfy { HuntExperiment.reproduce(saved, $0) })
        var changed = saved.results[0]
        changed.trace[0] += 1
        precondition(!HuntExperiment.reproduce(saved, changed))
        var parallel = request
        parallel.plan.workers = 4
        let result = HuntJob(parallel, to: file("parallel")).run()
        precondition(result.control == saved.control && result.results == saved.results)
        print("PASS 24 paired reruns with inherited changes, 1 vs 4 workers, altered measurement rejected")

        let trace = HuntCensus(source)
        precondition(trace.different(from: source) == 0)
        let resident = source.people.values.first { $0.alive }!.id
        var b = source
        b.people[resident]!.wealth += 1
        b.people[resident]!.skill += 1
        b.people[resident]!.route = (b.people[resident]!.route + 1) % 6
        precondition(trace.different(from: b) == 0)
        b.people[resident]!.home = (b.people[resident]!.home + 1) % 6
        precondition(trace.different(from: b) == 1)
        b.people[resident] = nil
        precondition(trace.different(from: b) == 1)
        precondition(HuntCensus(b).different(from: source) == 1)
        let reach = HuntRank.reach.sort(saved)
        let broad = HuntRank.resilient.sort(saved)
        precondition(reach.count + broad.count == saved.results.count)
        precondition(reach.first!.lives == reach.map(\.lives).max())
        precondition(broad.first!.lives == broad.map(\.lives).min())
        let a = saved.control!.savings
        let expected = reach.filter { x in
            !reach.contains { y in
                let d = [y.lives - x.lives, y.births - x.births, abs(y.totals.savings-a) - abs(x.totals.savings-a)]
                return d.min()! >= 0 && d.max()! > 0
            }
        }
        precondition(HuntRank.frontier.sort(saved) == expected)
        print("PASS living census, scope separation, Pareto membership and ties")

        let pausable = HuntJob(request, to: file("paused"))
        let start = ProcessInfo.processInfo.systemUptime
        pausable.pause()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { pausable.resume() }
        let resumed = pausable.run()
        precondition(ProcessInfo.processInfo.systemUptime - start >= 0.045 && resumed.results == control.results)
        let interrupted = HuntJob(request, to: file("interrupted"))
        let partial = interrupted.run { _ in interrupted.cancel() }
        precondition(partial.status == .cancelled && partial.results.isEmpty)
        let recovery = HuntJob(try HuntReport.load(file("interrupted")), to: file("interrupted")).run()
        precondition(recovery.results == saved.results)
        var inFlight = saved
        inFlight.results.remove(at: 1)
        inFlight.status = .running
        let filled = HuntJob(inFlight, to: file("recovered")).run()
        precondition(filled.results == saved.results)
        var expired = request
        expired.seconds = Double(request.plan.minutes * 60)
        precondition(HuntJob(expired, to: file("clock")).run().status == .clock)
        var tiny = request
        tiny.plan.memoryMiB = 1
        precondition(HuntJob(tiny, to: file("memory")).run().status == .memory)
        precondition(HuntJob(request, to: file("no-folder/missing")).run().status == .file)
        var bad = request
        bad.prefix[1] = .school(500)
        precondition(!bad.valid)
        bad = request
        bad.fork = 199
        precondition(!bad.valid)
        let data = try saved.encode()
        try data.prefix(data.count/2).write(to: file("truncated"))
        precondition((try? HuntReport.load(file("truncated"))) == nil)
        print("PASS pause, resume, cancellation, gap recovery, clock, resident memory, write failure, malformed archives")
        var tooLarge = saved
        tooLarge.plan.diskMiB = 1
        tooLarge.results[0].title = String(repeating: "X", count: 1 << 20)
        precondition(HuntJob(tooLarge, to: file("over-cap")).run().status == .storage)
        precondition(!fm.fileExists(atPath: file("over-cap").path))

        // Exercise the exact archive converter and cache that the app uses for Replay.
        let bundled = try HuntReport.load(URL(fileURLWithPath: "Resources/Morning.json"))
        precondition(bundled.status == .finished && bundled.results.count == 1024)
        let featured = [710, 514, 903, 102, 851, 58]
        for r in [bundled, saved] {
            let trials = r.seed == bundled.seed && r.prefix.isEmpty ? featured : [1,4]
            for trial in trials {
                let row = r.results.first { $0.id == trial - 1 }!
                let recipe = try Chronicle.trial(seed: r.seed, prefix: r.prefix, fork: r.fork,
                                                 action: row.action, end: r.end)
                let archive = try Chronicle.load(recipe.data())
                let engine = History(seed: r.seed)
                let a = engine.world(archive, archive.comparison!, at: r.end)
                let b = engine.world(archive, archive.selected, at: r.end)
                precondition(HuntTotals(a) == r.control)
                var counts = [Int]()
                for year in r.fork+1...r.end {
                    let x = engine.world(archive, archive.comparison!, at: year)
                    let y = engine.world(archive, archive.selected, at: year)
                    counts.append(HuntCensus(x).different(from: y))
                }
                precondition(HuntExperiment.compare(a, b, id: row.id, action: row.action,
                                                     title: row.title, trace: counts) == row)
            }
        }
        let delayed = HuntRank.delayed.sort(bundled)
        precondition(delayed.allSatisfy { $0.lives > 0 && $0.trace.prefix(10).max() == 0 })
        precondition(delayed.contains { $0.id == 101 })
        print("PASS report byte cap and app replay of six featured discoveries plus two nested trials")
        ok = true
    }
}
