import Foundation
import AppKit

@main struct InvestigationChecks {
    @MainActor static func main() async throws {
        guard ProcessInfo.processInfo.environment["FRACTURE_HOME"] != nil else { fatalError("Run with check.sh") }
        let report = try HuntReport.load(URL(fileURLWithPath:"Resources/Morning.json"))
        let lead = report.results.first(where:{ $0.id+1 == 710 })!
        precondition(lead.action == .detour(250,0))
        let b = try Chronicle.trial(seed:report.seed,prefix:report.prefix,fork:report.fork,action:lead.action,end:report.end)
        let frame = Frame(history:History(seed:b.seed),book:b)
        let a = frame.other!, w = frame.world
        let founder = lead.action.actor!
        let diary = Diary(book:b,lane:b.selected,id:founder)
        let control = Diary(book:b,lane:b.comparison!,id:founder)
        for year in 0...20 { precondition(!diary.years[year]!.different(control.years[year]!)) }
        precondition(diary.years[21]!.different(control.years[21]!))
        precondition(diary.years[21]!.person.route == 0 && control.years[21]!.person.route == 4)
        let child = w.people.values.first { $0.name == "Mae Bell" && $0.born == 22 && $0.parents.contains(founder) }!
        precondition(a.people[child.id] == nil)
        let birth = child.birthEvent!
        let shortest = w.pathToAction(birth)
        precondition(shortest.first?.kind == .intervention && shortest.last?.id == birth)
        let route = ThreadRoute(records:w.events,focus:birth)
        let line = route.fromChange.prefix { $0 != birth }.map { w.events[$0].kind }
        precondition(line == [.intervention,.meeting,.union,.move])
        for i in stride(from:0,to:w.events.count,by:127) {
            let graph = ThreadRoute(records:w.events,focus:i)
            let proof = w.descendants(of:i)
            precondition(proof.count == graph.later)
            precondition(proof.filter { $0.causes.contains(i) }.map(\.id) == graph.outputs)
            for path in [graph.path,graph.fromChange] where !path.isEmpty {
                precondition(path.contains(i))
                for (x,y) in zip(path,path.dropFirst()) { precondition(w.events[y].causes.contains(x) && x < y) }
            }
        }
        print("PASS diaries and provenance including all edges on sampled graph paths, trial #710")
        let studio = Studio()
        studio.sound = false
        func idle(_ target: Studio) async throws {
            for _ in 0..<2000 {
                if !target.busy { return }
                try await Task.sleep(nanoseconds:5_000_000)
            }
            fatalError("Display stalled")
        }
        studio.load(Chronicle(seed:731,year:0))
        try await idle(studio)
        for y in [100,5,47,193,2,167,75,20] { studio.seek(y) }
        try await idle(studio)
        precondition(studio.world.year == 20 && studio.book.cursor == 20)
        studio.mark(founder,family:true)
        studio.beginEdit(founder,0)
        studio.fork(lead.action,named:"Alder visit")
        try await idle(studio)
        precondition(studio.world.year == 21 && studio.other?.year == 21)
        studio.pace = 3
        studio.running = true
        for n in 0..<39 {
            studio.tick(Date().addingTimeInterval(Double(n)+10))
            try await idle(studio)
        }
        studio.running = false
        precondition(studio.world == w && studio.other == a && studio.watched.contains(child.id))
        let reopened = Studio()
        precondition(reopened.book == studio.book && reopened.world == w && reopened.other == a)
        reopened.open(.evidence(birth))
        reopened.seek(21)
        try await idle(reopened)
        precondition(reopened.world.year == 21 && reopened.other?.year == 21)
        precondition(reopened.page != .evidence(birth))
        reopened.seek(5)
        try await idle(reopened)
        precondition(reopened.world.year == 5)
        reopened.fork(nil,named:"Twin")
        try await idle(reopened)
        precondition(reopened.world == reopened.other && reopened.control?.id == 0)
        print("PASS coalesced seeks, accelerated dual playback, family pinning, autosave reopening and rewound fork")
    }
}
