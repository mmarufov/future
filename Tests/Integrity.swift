import Foundation
import CryptoKit
import Darwin

private func check(_ value: @autoclosure () -> Bool, _ note: String = #function, line: Int = #line) {
    if !value() { fatalError("Integrity check failed at line \(line): \(note)") }
}
private func direct(_ book: Chronicle, _ id: Int, _ year: Int) -> World {
    let commands = book.commands(id, through: year)
    var w = World(seed: book.seed)
    while w.year < year { w.step(commands[w.year+1]) }
    return w
}
private func inspect(_ w: World, from start: Int) {
    let note = "seed \(w.seed) year \(w.year)"
    check(w.balanceAtStart + w.issued == w.balance + w.spent, note)
    check(w.stockAtStart + w.harvest == w.stock + w.consumed + w.loss, note)
    check(w.districts.allSatisfy { $0.food >= 0 && $0.treasury >= 0 && $0.housing >= 0 && (0...100).contains($0.forest) }, note)
    for index in start..<w.events.count {
        let e = w.events[index]
        check(e.id == index && e.year == w.year, note)
        check(e.causes.allSatisfy { $0 >= 0 && $0 < index && w.events[$0].year <= e.year }, note)
        check(e.people.allSatisfy { w.people[$0] != nil }, note)
        check(e.district.map { w.districts.indices.contains($0) } ?? true, note)
    }
    for p in w.people.values {
        check((0...100).contains(p.skill) && p.wealth >= 0 && w.districts.indices.contains(p.route) && w.districts.indices.contains(p.home), note)
        check(p.parents.allSatisfy { (w.people[$0]?.born ?? Int.max) < p.born }, note)
        check(p.parents.isEmpty || Set(p.parents).count == 2, note)
        if p.born > 0 { check(w.events[p.birthEvent!].kind == .birth && w.events[p.birthEvent!].year == p.born, note) }
        for tech in p.knowledge {
            guard let source = p.lessons[tech], let found = w.discoveries[tech] else { fatalError("missing provenance \(note)") }
            check(source >= found && w.events[source].people.contains(p.id) && w.events[found].kind == .discovery, note)
        }
        if p.alive {
            if let mate = p.partner {
                check(mate != p.id && p.age(w.year) >= 18 && w.people[mate]?.partner == p.id && w.people[mate]?.alive == true, note)
            }
            for (f,value) in p.friends {
                check(f != p.id && w.people[f]?.friends[p.id] == value && w.people[f]?.alive == true, note)
            }
        }
    }
}

@main struct Integrity {
    static func main() throws {
        let seed: UInt64 = 731
        var book = Chronicle(seed: seed, year: 25)
        let history = History(seed: seed, capacity: 5)
        let a = history.world(book, 0, at: 25)
        let saved = direct(book, 0, 25)
        check(saved == a)
        let control = book.split(nil)!
        book.seek(65)
        let original = history.world(book, 0, at: 65)
        check(history.world(book, control, at: 65) == original)
        book.inspect(0, year: 25)
        let person = a.people.values.filter { $0.alive }.map(\.id).min()!
        let delta = book.split(.detour(person, (a.plannedRoute(person)! + 1) % 6))!
        book.seek(65)
        let later = history.world(book, delta, at: 65)
        check(later == direct(book, delta, 65))
        check(a == saved && original == direct(book, 0, 65))
        check(later.events.starts(with: a.events))
        check(history.world(book, delta, at: 25) == a)
        book.seek(41)
        let descendant = book.split(.school(4))!
        book.seek(75)
        let leaf = history.world(book, descendant, at: 75)
        check(leaf == direct(book, descendant, 75))
        check(history.series(book, descendant, through: 75).count == 76)
        check(!book.prune(delta))
        book.seek(12)
        let sibling = book.split(.workshop(0))!
        check(book[sibling].parent == 0 && book.comparison == 0 && book.commands(sibling, through: 75) == [13:.workshop(0)])
        check(book.prune(sibling))
        check(history.world(book, descendant, at: 75) == leaf)
        book.inspect(descendant, versus: delta, year: 75)
        book.bookmarks.insert(person)
        let bytes = try book.data()
        let restored = try Chronicle.load(bytes)
        check(restored == book)
        let future = History(seed: seed).world(restored, descendant, at: 100)
        check(future == history.world(book, descendant, at: 100))
        var damaged = bytes
        damaged[bytes.count/2] ^= 1
        check((try? Chronicle.load(damaged)) == nil)
        var cyclic = restored
        cyclic.branches.append(Branch(id: 700, name: "Loop", parent: 700, fork: 0, action: nil, head: 1))
        cyclic.next = 701
        check((try? cyclic.data()) == nil)
        let branches = book
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            let id = branches.branches[index % branches.branches.count].id
            let year = index*5+11
            check(history.world(branches, id, at: year) == direct(branches, id, year))
        }
        var chain = Chronicle(seed: seed, year: 0)
        for _ in 0..<32 { chain.split(.school(chain.next%6)) }
        check(historyOf(chain) == direct(chain, chain.selected, 32))
        print("PASS matched no-op | split | nested rewind | immutable snapshots | eviction | save/restore | corruption | 12 parallel seeks | 32 nested forks")
        for s: UInt64 in [0,1,2,42,99,731,2026,999_999,.max] {
            var w = World(seed: s)
            var lo = w.population, hi = lo
            for _ in 1...horizon {
                let start = w.events.count
                w.step()
                inspect(w, from: start)
                lo = min(lo, w.population)
                hi = max(hi, w.population)
            }
            check(lo > 0 && hi < 5000, "population \(s)")
            print("PASS seed \(s) range \(lo)...\(hi), end \(w.population), records \(w.events.count), discoveries \(w.discoveries.count)")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let digest = SHA256.hash(data: try encoder.encode(future.events)).map {String(format: "%02x",$0)}.joined()
        print("event digest \(digest)")
    }
    static func historyOf(_ c: Chronicle) -> World { History(seed: c.seed).world(c, c.selected, at: c.cursor) }
}
