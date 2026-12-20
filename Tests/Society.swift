import Foundation

/// Cross-check the simulation without calling any of its decision helpers.
/// The only fields ignored in behavioral comparisons are local ledger offsets.
@main struct SocietyChecks {
    private static func samePerson(_ p: Person, _ q: Person) -> Bool {
        p.id == q.id && p.name == q.name && p.born == q.born && p.died == q.died &&
        p.home == q.home && p.route == q.route && p.routeOrigin == q.routeOrigin && p.marketSlot == q.marketSlot &&
        p.job == q.job && p.wealth == q.wealth && p.skill == q.skill && p.curiosity == q.curiosity &&
        p.social == q.social && p.ambition == q.ambition && p.culture == q.culture &&
        p.parents == q.parents && p.partner == q.partner && p.friends == q.friends && p.knowledge == q.knowledge
    }

    private static func interventions() {
        let start = World(seed: 731)
        let actions: [Intervention] = [
            .detour(21,4), .introduce(21,22), .book(20), .grant(20,5), .vocation(23,.merchant),
            .bridge, .school(0), .workshop(5), .drought(2), .education
        ]
        var control = start
        control.step()
        for action in actions {
            var trial = start
            trial.step(action)
            precondition(trial.events.first?.kind == .intervention)
            precondition(trial.events.filter { $0.kind == .intervention }.count == 1)
            precondition(trial.balanceAtStart == start.balance && trial.stockAtStart == start.stock)
            precondition(start.stock + trial.harvest == trial.stock + trial.loss + trial.consumed)
            precondition(start.balance + trial.issued == trial.balance + trial.spent)
            switch action {
            case .detour(let i,let d):
                precondition(trial.people[i]?.route == d && trial.people[i]?.routeEvent == 0)
                for p in trial.people.values where p.id != i && p.born < 1 {
                    precondition(p.route == control.people[p.id]?.route)
                    precondition(p.marketSlot == control.people[p.id]?.marketSlot)
                }
            case .introduce(let a,let b):
                precondition(trial.events.contains {
                    $0.kind == .meeting && $0.people == [a,b] && $0.causes.contains(0)
                })
            case .book(let id):
                precondition(trial.people[id]!.skill > start.people[id]!.skill)
            case .grant(let id,let n):
                precondition(trial.issued == control.issued + n && trial.people[id]!.grantEvent == 0)
            case .vocation(let id, let job):
                precondition(trial.people[id]?.job == job && trial.people[id]?.jobEvent == 0)
            case .bridge:
                precondition(trial.bridge && trial.bridgeEvent == 0)
                let crossings = trial.people.values.filter {
                    ($0.routeOrigin == 1 && $0.route == 4) || ($0.routeOrigin == 4 && $0.route == 1)
                }
                precondition(!crossings.isEmpty && crossings.allSatisfy { $0.routeEvent == 0 })
            case .school(let d):
                precondition(trial.districts[d].schools > start.districts[d].schools)
            case .workshop(let d):
                precondition(trial.districts[d].workshops > start.districts[d].workshops)
            case .drought(let d):
                precondition(trial.districts[d].harvest < control.districts[d].harvest)
            case .education:
                precondition(trial.education && trial.educationEvent == 0)
            }
        }
        // Negative control adds a log entry and extra provenance, with no physical change.
        var noop = start
        noop.step(.detour(21, start.plannedRoute(21)!))
        for _ in 1..<50 { control.step(); noop.step() }
        precondition(control.people.keys == noop.people.keys)
        precondition(control.people.allSatisfy { samePerson($0.value, noop.people[$0.key]!) })
        precondition(control.stock == noop.stock && control.balance == noop.balance)
        print("PASS ten interventions, local route isolation and 50-year same-route control")
    }

    private static func population(seed: UInt64) {
        var w = World(seed: seed)
        var discoveryCount = 0, transfers = 0, privateWorkshops = 0, unions = 0
        let needs = [[Int](),[],[],[],[0,1],[1,2],[2,3],[0,2],[4,5],[4,7],[6,8],[5,6]]
        var proofs = [Int:Int]()
        for turn in 1...300 {
            let first = w.events.count, stock = w.stock, balance = w.balance, population = w.population
            w.step()
            let year = w.events[first...]
            precondition(stock + w.harvest == w.stock + w.loss + w.consumed)
            precondition(balance + w.issued == w.balance + w.spent)
            precondition(population == w.consumed + w.foodShortfall)
            precondition(w.population == population + year.filter { $0.kind == .birth }.count - year.filter { $0.kind == .death }.count)
            precondition((1..<5000).contains(w.population), "Population failure for seed \(seed) at year \(turn)")
            for e in year {
                switch e.kind {
                case .union:
                    let a = w.people[e.people[0]]!, b = w.people[e.people[1]]!
                    precondition(turn - a.born >= 18 && turn - b.born >= 18)
                    precondition(Set(a.parents).isDisjoint(with: b.parents) && !a.parents.contains(b.id) && !b.parents.contains(a.id))
                    precondition(e.causes.contains { w.events[$0].kind == .meeting })
                    unions += 1
                case .discovery:
                    let t = World.techNames.firstIndex { e.title.hasPrefix($0 + " ") }!
                    for input in needs[t] {
                        precondition(e.causes.contains { proofs[$0] == input && !Set(w.events[$0].people).isDisjoint(with: e.people) })
                    }
                    precondition(e.people.count == 2 && e.people.allSatisfy { w.people[$0]!.lessons[t] == e.id })
                    proofs[e.id] = t
                    discoveryCount += 1
                case .learning where e.people.count == 2 && e.title.contains(" learned "):
                    let t = World.techNames.firstIndex { e.title.hasSuffix(" " + $0) }!
                    let pupil = w.people[e.people[0]]!, teacher = w.people[e.people[1]]!
                    precondition(pupil.lessons[t] == e.id)
                    guard let earlier = teacher.lessons[t], earlier < e.id, e.causes.contains(earlier), proofs[earlier] == t else {
                        fatalError("Missing prior knowledge in seed \(seed) event \(e.id)")
                    }
                    proofs[e.id] = t
                    transfers += 1
                case .building where e.people.count == 2:
                    precondition(e.causes.contains { w.events[$0].kind == .meeting })
                    privateWorkshops += 1
                default: break
                }
            }
            for p in w.people.values where p.alive {
                precondition((0...100).contains(p.skill) && p.wealth >= 0)
                precondition(p.born == turn || (1...24).contains(p.marketSlot ?? -1))
                precondition(p.knowledge == Set(p.lessons.keys))
                for (t, source) in p.lessons { precondition(proofs[source] == t) }
                if let visit = p.routeEvent {
                    precondition(w.events[visit].year <= turn && visit == w.bridgeEvent)
                }
            }
        }
        precondition(discoveryCount > 0 && transfers > 0 && privateWorkshops > 0 && unions > 0)
        print("PASS seed \(seed), year 300, population \(w.population), \(transfers) lessons, \(privateWorkshops) joint workshops, \(unions) partnerships")
    }

    static func main() {
        interventions()
        for seed: UInt64 in 0..<8 { population(seed: seed) }
    }
}
