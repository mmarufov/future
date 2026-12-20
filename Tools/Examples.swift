import Foundation

/// Small archives openable through Saved worlds > Import. Make them only from
/// verified recipes, never from a manually authored alternate census.
@main struct Examples {
    static func main() throws {
        let collection = try HuntReport.load(URL(fileURLWithPath:"Resources/Morning.json"))
        let dest = URL(fileURLWithPath:CommandLine.arguments[1])
        try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
        for trial in [710,514,903,102,851,58] {
            guard let f = collection.results.first(where:{ $0.id + 1 == trial }),
                  HuntExperiment.reproduce(collection,f) else { throw ArchiveError.invalid }
            var book = try Chronicle.trial(seed:collection.seed,prefix:collection.prefix,fork:collection.fork,action:f.action,end:collection.end)
            book.branches[book.branches.count-1].name = "Trial #\(trial)"
            if let actor = f.action.actor { book.bookmarks.insert(actor) }
            let target = dest.appendingPathComponent("Trial \(trial) - \(f.title)").appendingPathExtension("fracture")
            try book.data().write(to:target,options:.atomic)
            let restored = try Chronicle.load(Data(contentsOf:target))
            let history = History(seed:restored.seed)
            let a = history.world(restored,restored.comparison!,at:restored.cursor)
            let b = history.world(restored,restored.selected,at:restored.cursor)
            let gap = Difference(a,b)
            guard book == restored, HuntTotals(b) == f.totals, HuntTotals(a) == collection.control,
                  gap.onlyA.count == f.bornA, gap.onlyB.count == f.bornB, HuntCensus(a).different(from:b) == f.lives
            else { throw ArchiveError.invalid }
            print("PASS archive #\(trial) · \(f.title) · \(f.births) exclusive births · \(f.lives) living differences")
        }
    }
}
