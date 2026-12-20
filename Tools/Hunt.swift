import Foundation

@main
struct HuntCLI {
    static let instructions = """
    Run a paired search from the command line.
      ./hunt.sh --seed 731 --fork 20 --years 40 --trials 1024 --workers 4 \
        --memory 2048 --storage 8 --minutes 30 --out .context/tmp/Hunt.json
      ./hunt.sh --resume .context/tmp/Hunt.json
      ./hunt.sh --verify .context/tmp/Hunt.json
      ./hunt.sh --verify .context/tmp/Hunt.json --trial 4
    Memory and report limits use MiB. Press Control-C once to save partial results.
    All trial numbers are one-based, as in the app. Default output is .context/tmp/Hunt.json.
    """

    static func fail(_ text: String) -> Never {
        FileHandle.standardError.write(Data(("ERROR  " + text + "\n").utf8))
        exit(1)
    }
    static func main() {
        do { try execute() } catch { fail(error.localizedDescription) }
    }

    static func execute() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--help") { print(instructions); return }
        var params = [String:String]()
        let known = ["seed", "fork", "years", "trials", "workers", "memory", "storage", "minutes", "out", "verify", "resume", "trial"]
        guard args.count % 2 == 0 else { fail(instructions) }
        for i in stride(from: 0, to: args.count, by: 2) {
            let key = String(args[i].dropFirst(2))
            guard args[i].hasPrefix("--"), known.contains(key), params[key] == nil else { fail(instructions) }
            params[key] = args[i+1]
        }
        func number(_ key: String, _ fallback: Int) -> Int {
            guard let value = params[key] else { return fallback }
            guard let n = Int(value) else { fail("Expected an integer for --\(key)") }
            return n
        }
        if let path = params["verify"] {
            guard params.keys.allSatisfy({ ["verify", "trial"].contains($0) }) else { fail(instructions) }
            let report = try HuntReport.load(URL(fileURLWithPath: path))
            let trial = number("trial", 0)
            let results = report.results.filter { trial == 0 || $0.id + 1 == trial }
            guard !results.isEmpty else { fail("No completed trial selected.") }
            let start = ProcessInfo.processInfo.systemUptime
            for finding in results {
                guard HuntExperiment.reproduce(report, finding) else {
                    fail("Seed \(report.seed), trial #\(finding.id + 1) failed paired rerun in \(path)")
                }
            }
            let elapsed = String(format: "%.2f", ProcessInfo.processInfo.systemUptime - start)
            print("PASS  \(results.count) independent paired reruns from seed \(report.seed) in \(elapsed) s")
            return
        }
        guard params["trial"] == nil else { fail("--trial requires --verify") }
        let request: HuntReport, file: URL
        if let path = params["resume"] {
            guard params.count == 1 else { fail(instructions) }
            file = URL(fileURLWithPath: path)
            request = try HuntReport.load(file)
            guard request.status == .cancelled || request.status == .running else { fail("Resume requires an interrupted or cancelled report.") }
        } else {
            guard let seed = UInt64(params["seed"] ?? "731") else { fail("Invalid seed.") }
            let plan = HuntPlan(trials: number("trials",384), years: number("years",40),
                                workers: number("workers",3), memoryMiB: number("memory",2048),
                                diskMiB: number("storage",8), minutes: number("minutes",30))
            request = HuntReport(seed: seed, prefix: [:], fork: number("fork",20), plan: plan)
            guard request.valid else { fail("Check trial, year or resource bounds. See docs/Hunter.md.") }
            file = URL(fileURLWithPath: params["out"] ?? ".context/tmp/Hunt.json")
            guard file.pathExtension == "json" && !FileManager.default.fileExists(atPath: file.path)
            else { fail("Choose a new .json output path. Existing reports are preserved.") }
        }
        let job = HuntJob(request, to: file)
        signal(SIGINT, SIG_IGN)
        let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        interrupt.setEventHandler { job.cancel() }
        interrupt.resume()
        let report = job.run { r in
            print("\(r.status.rawValue)  \(r.results.count)/\(r.goal) trials  \(String(format: "%.2f", r.seconds)) s  \(r.peakMiB) MiB")
            fflush(stdout)
        }
        interrupt.cancel()
        guard report.status != .file && report.status != .mismatch else { fail(report.status.rawValue) }
        let checked = try HuntReport.load(file)
        guard checked.results == report.results else { fail("Could not reload \(file.path)") }
        if let c = report.control {
            print("Control Y\(report.end)   residents \(c.residents)   savings \(c.savings)   technologies \(c.technologies)   forest \(c.forest)")
            for rank in HuntRank.allCases {
                if let row = rank.sort(report).first {
                    print("\(rank.rawValue)  #\(row.id + 1)  \(row.title)  lives \(row.lives)  births \(row.births)  savings gap \(row.totals.savings - c.savings)")
                }
            }
        }
        print(file.path)
        if report.status != .finished && report.status != .exhausted { exit(2) }
    }
}
