import Foundation

// Each decision gets an address. Adding a branch, participant or draw cannot
// advance an unrelated participant's random stream.
private func mix(_ n: UInt64) -> UInt64 {
    var n = n
    n = (n ^ (n >> 30)) &* 0xbf58476d1ce4e5b9
    n = (n ^ (n >> 27)) &* 0x94d049bb133111eb
    return n ^ (n >> 31)
}

private struct Draw {
    let key: UInt64
    init(_ seed: UInt64, _ year: Int) {
        key = mix(seed &+ UInt64(year) &* 0x9e3779b97f4a7c15)
    }
    func bits(_ id: Int, _ channel: Int, _ other: Int = 0) -> UInt64 {
        mix(key ^ mix(UInt64(id) &+ 0x5bd1e995) ^ mix(UInt64(channel) &* 0xd6e8feb86659fd93 &+ UInt64(other)))
    }
    func callAsFunction(_ id: Int, _ channel: Int, _ n: Int = 100, _ other: Int = 0) -> Int {
        Int(bits(id, channel, other) % UInt64(n))
    }
}

private let firstNames = [
    "Ada", "Ari", "Aster", "Amos", "Basil", "Brea", "Cam", "Cassia", "Cleo", "Dara", "Dorian", "Eli",
    "Eira", "Elio", "Etta", "Finn", "Faye", "Gale", "Hale", "Hana", "Helia", "Ivo", "Iris", "Ilya",
    "Juno", "Jori", "Kai", "Kira", "Kian", "Leo", "Lark", "Lena", "Lior", "Luca", "Lyra", "Mae",
    "Milo", "Mira", "Maris", "Nell", "Noel", "Nora", "Nils", "Ora", "Orin", "Petra", "Pia", "Quin",
    "Ren", "Rosa", "Remy", "Sage", "Soren", "Silas", "Tavi", "Tess", "Tomas", "Una", "Vera", "Wren",
    "Zia", "Theo", "Mika", "Hazel", "Rowan", "Fern", "Koa", "Oona", "Anya", "Zeno", "Niko", "Otis"
]
private let surnames = [
    "Alden", "Bay", "Beck", "Bell", "Birch", "Brook", "Coe", "Clay", "Cove", "Cairn",
    "Dale", "Dawn", "Dune", "Elm", "Ember", "Ever", "Fall", "Field", "Finch", "Flint",
    "Fox", "Glen", "Grey", "Hart", "Heath", "Hill", "Holt", "Hume", "Kestrel", "Lake",
    "Linn", "Locke", "Marsh", "Moor", "Moss", "North", "Oak", "Olive", "Park", "Pearl",
    "Pike", "Quill", "Reed", "River", "Rook", "Rowe", "Rush", "Sands", "Shaw", "Shore",
    "Slade", "Snow", "Stone", "Swift", "Thorne", "Vale", "Voss", "Wade", "Wells", "West",
    "Willow", "Wilde", "Wind", "Wood", "Wool", "Yarrow", "Arden", "Forrester", "Sun", "Cliff"
]
private let foundingJobs: [Job] = [.farmer,.maker,.farmer,.merchant,.farmer,.scholar,.maker,.teacher,.farmer,.merchant,.maker,.farmer]
private let roads = [[1,3], [0,2], [1,5], [0,4], [3,5], [2,4]]
private let occupations: [Job] = [.farmer, .maker, .teacher, .merchant, .farmer, .maker, .scholar, .farmer, .maker, .scholar, .merchant, .teacher]
private let needs = [[Int](), [], [], [], [0,1], [1,2], [2,3], [0,2], [4,5], [4,7], [6,8], [5,6]]

extension World {
    static let techNames = ["Seed selection", "Waterwheel", "Papermaking", "Standard weights",
                            "Irrigation", "Printing", "Navigation", "Crop rotation",
                            "Steam power", "Sanitation", "Telegraph", "Optics"]
    static let cultures = ["Orchard", "Forge", "Lantern", "Tide"]

    init(seed: UInt64) {
        self.init(seed: seed, year: 0)
        let draw = Draw(seed, 0)
        for (d,name) in ["Alder", "Bellwater", "Highmere", "Willow", "Low Quay", "Sunfall"].enumerated() {
            districts.append(District(id: d, name: name, fertility: 82 + draw(d, 1, 38),
                                      food: 40, housing: 54, workshops: draw(d, 2, 3),
                                      schools: d == 1 || d == 3 ? 1 : 0, treasury: draw(d, 3, 90),
                                      forest: 55 + draw(d, 4, 36)))
            let base = d * 50 + 1
            for i in 0..<50 {
                let id = base + i
                let age: Int
                switch i {
                case 0..<20: age = 32 + (i/2)*3 + draw(id, 5, 6)
                case 20..<36: age = 18 + draw(id, 5, 14) + (i < 32 ? 0 : 43)
                default: age = draw(id, 5, 18)
                }
                let job: Job = age < 18 ? .child : foundingJobs[(i + d) % foundingJobs.count]
                let surname = surnames[draw(id, 7, surnames.count)]
                var p = Person(id: id, name: firstNames[draw(id, 6, firstNames.count)] + " " + surname,
                               born: -age, home: d, route: d, job: job, wealth: age < 18 ? 0 : 15 + draw(id, 8, 58),
                               skill: age < 18 ? 5 + 2 * age : 20 + draw(id, 9, 51),
                               curiosity: draw(id, 10), social: draw(id, 11), ambition: draw(id, 12),
                               culture: draw(id, 13) < 70 ? d % 4 : draw(id, 14, 4))
                if i < 20 { p.partner = base + (i ^ 1) }
                if i >= 36 {
                    let first = base + 2 * ((i - 36) % 8 + 2)
                    p.parents = [first, first + 1]
                    p.culture = people[first]!.culture
                }
                people[id] = p
            }
        }
    }

    @discardableResult
    private mutating func emit(_ kind: Kind, _ title: String, _ detail: String, _ who: [Int],
                               _ d: Int?, _ inputs: [Int?] = []) -> Int {
        let id = events.count
        var links = [Int]()
        for case let parent? in inputs where !links.contains(parent) {
            precondition(parent >= 0 && parent < id)
            links.append(parent)
        }
        events.append(Record(id: id, year: year, kind: kind, title: title, detail: detail,
                             people: who, district: d, causes: links))
        return id
    }

    private func route(_ p: Person, _ draw: Draw) -> Int {
        let d = p.home
        let mobility = p.job == .merchant ? 55 : p.job == .farmer ? 6 : 20
        guard draw(p.id, 20) < mobility + p.social / 4 else { return d }
        // A new bridge gives a third option without shuffling other destinations.
        if bridge && (d == 1 || d == 4) && draw(p.id, 21) < 48 { return 5 - d }
        return roads[d][draw(p.id, 22, 2)]
    }

    func plannedRoute(_ id: Int) -> Int? {
        guard let p = people[id], p.alive else { return nil }
        return route(p, Draw(seed, year + 1))
    }

    mutating func step(_ action: Intervention? = nil) {
        year += 1
        let draw = Draw(seed, year)
        let ids = people.values.compactMap { $0.alive ? $0.id : nil }.sorted()
        stockAtStart = stock
        balanceAtStart = balance
        harvest = 0; consumed = 0; loss = 0; foodShortfall = 0
        issued = 0; spent = 0
        let intervention = apply(action)
        var count = [Int](repeating: 0, count: 6)
        var detour: Int?, drought: Int?
        if intervention != nil {
            switch action {
            case .detour(let id, _): detour = id
            case .drought(let d): drought = d
            default: break
            }
        }
        // One market visit per year. Buckets have stable addresses, so a single
        // visitor cannot reshuffle the entire district's meetings.
        var windows = [[Int]](repeating: [], count: 6 * 24)
        for id in ids {
            let p = people[id]!
            count[p.home] += 1
            let dest: Int
            if id == detour, case .detour(_, let d) = action { dest = d }
            else { dest = route(p, draw) }
            let slot = draw(id, 23, 24) / 2 + ((18...40).contains(p.age(year)) && draw(id,25) < 78 ? 12 : 0)
            let crossing = bridge && ((p.home == 1 && dest == 4) || (p.home == 4 && dest == 1))
            people[id]!.route = dest
            people[id]!.routeOrigin = p.home
            people[id]!.marketSlot = slot + 1
            people[id]!.routeEvent = id == detour ? intervention : crossing ? bridgeEvent : nil
            windows[dest * 24 + slot].append(id)
        }
        var known = Set<Int>()
        for id in ids { known.formUnion(people[id]!.knowledge) }
        if case .introduce(let a, let b) = action, let event = intervention {
            meet(a, b, draw, event: event, introduced: true, known: &known)
        }
        for bucket in windows where bucket.count > 1 {
            let ranked = bucket.sorted { draw.bits($0, 24) < draw.bits($1, 24) }
            for i in stride(from: 1, to: ranked.count, by: 2) {
                let a = ranked[i-1], b = ranked[i]
                let event = (detour == a || detour == b) ? intervention : nil
                meet(a, b, draw, event: event, introduced: false, known: &known)
            }
        }
        teachAndHire(ids, count, draw, action: action)
        market(ids, count, draw, drought: drought, event: intervention)
        council(ids, count, draw)
        households(ids, &count, draw)
        assert(stockAtStart + harvest == stock + loss + consumed)
        assert(balanceAtStart + issued == balance + spent)
    }

    private mutating func apply(_ action: Intervention?) -> Int? {
        guard let action else { return nil }
        let index = events.count
        switch action {
        case .detour(let id, let d):
            guard let p = people[id], p.alive, districts.indices.contains(d) else { return nil }
            let usual = route(p, Draw(seed, year))
            return emit(.intervention, "\(p.name) takes a detour",
                        "One market visit redirected from \(districts[usual].name) to \(districts[d].name).", [id], d)
        case .introduce(let a, let b):
            guard let p = people[a], let q = people[b], p.alive, q.alive, a != b else { return nil }
            return emit(.intervention, "An introduction", "\(p.name) and \(q.name) meet before the market.", [a,b], p.home)
        case .book(let id):
            guard let p = people[id], p.alive else { return nil }
            let gain = min(100-p.skill, 8 + p.curiosity / 6)
            people[id]!.skill += gain
            if gain > 0 { people[id]!.studyEvent = index }
            return emit(.intervention, "A book for \(p.name)", "Private study gained \(gain) skill.", [id], p.home)
        case .grant(let id, let amount):
            guard let p = people[id], p.alive, (0...1_000_000).contains(amount) else { return nil }
            people[id]!.wealth += amount
            issued += amount
            if amount > 0 { people[id]!.grantEvent = index }
            return emit(.intervention, "\(p.name) receives \(amount) coins", "Savings before the gift were \(p.wealth).", [id], p.home)
        case .vocation(let id, let job):
            guard let p = people[id], p.alive, p.age(year) >= 18, job != .child else { return nil }
            people[id]!.job = job
            people[id]!.jobEvent = index
            return emit(.intervention, "\(p.name) becomes a \(job.rawValue)", "Reassigned from \(p.job.rawValue) for at least one year.", [id], p.home)
        case .bridge:
            guard !bridge else { return nil }
            bridge = true
            bridgeEvent = index
            return emit(.intervention, "The middle crossing opens", "Direct market and grain access between \(districts[1].name) and \(districts[4].name).", [], 1)
        case .school(let d):
            guard districts.indices.contains(d) else { return nil }
            districts[d].schools += 1
            districts[d].schoolEvent = index
            return emit(.intervention, "A new school in \(districts[d].name)", "An outside gift funds a school and local apprenticeships.", [], d)
        case .workshop(let d):
            guard districts.indices.contains(d) else { return nil }
            districts[d].workshops += 1
            districts[d].workshopEvent = index
            return emit(.intervention, "A new workshop in \(districts[d].name)", "An outside gift creates space for makers.", [], d)
        case .drought(let d):
            guard districts.indices.contains(d) else { return nil }
            return emit(.intervention, "Drought strikes \(districts[d].name)", "The year's rainfall falls to 22% of normal.", [], d)
        case .education:
            guard !education else { return nil }
            education = true
            educationEvent = index
            return emit(.intervention, "The open school charter", "Every child has access to basic lessons. Workers pay an extra coin in tax.", [], nil)
        }
    }

    private func kin(_ a: Person, _ b: Person) -> Bool {
        if a.parents.contains(b.id) || b.parents.contains(a.id) || !Set(a.parents).isDisjoint(with: b.parents) { return true }
        let aGrand = a.parents.flatMap { people[$0]!.parents }
        let bGrand = b.parents.flatMap { people[$0]!.parents }
        return aGrand.contains(b.id) || bGrand.contains(a.id) ||
            !Set(aGrand).isDisjoint(with: bGrand + b.parents) || !Set(bGrand).isDisjoint(with: a.parents)
    }

    private mutating func meet(_ a: Int, _ b: Int, _ draw: Draw, event: Int?, introduced: Bool, known: inout Set<Int>) {
        var p = people[a]!, q = people[b]!
        let d = introduced ? p.home : p.route
        let old = p.friends[b] ?? 0
        let affinity = 12 + (p.social + q.social) / 5 + (p.culture == q.culture ? 18 : 0) + (p.job == q.job ? 9 : 0)
        let compatible = abs(p.born - q.born) <= 14
        let willing = draw(a, 30, 100, b) < affinity + (compatible ? 15 : 0)
        let room = (p.friends.count < 6 + p.social/15 && q.friends.count < 6 + q.social/15)
        guard introduced || old > 0 || (willing && room) else { return }
        let strength = min(100, old + 16 + affinity / 3)
        let meeting: Int
        if old == 0 {
            let origins = introduced ? [event] : [p.routeEvent, q.routeEvent, p.homeEvent, q.homeEvent, p.birthEvent, q.birthEvent]
            let place = introduced ? "By introduction" : "At the \(districts[d].name) market in slot \(p.marketSlot!)"
            meeting = emit(.meeting, "\(p.name) met \(q.name)", "\(place), a friendship began with strength \(strength).", [a,b], d, origins)
            p.friendshipEvents[b] = meeting
            q.friendshipEvents[a] = meeting
        } else if let source = event ?? p.routeEvent ?? q.routeEvent {
            meeting = emit(.meeting, "A bond deepened", "\(p.name) and \(q.name) met again. Friendship strength reached \(strength).",
                           [a,b], d, [p.friendshipEvents[b], source])
        } else {
            meeting = p.friendshipEvents[b]!
        }
        p.friends[b] = strength
        q.friends[a] = strength
        if p.partner == nil, q.partner == nil, p.age(year) >= 18, q.age(year) >= 18, compatible, !kin(p,q),
           draw(a,31,100,b) < 58 + strength / 3 {
            let union = emit(.union, "\(p.name) and \(q.name) became partners",
                             "Both were single adults. Their bond reached \(strength) at ages \(p.age(year)) and \(q.age(year)).",
                             [a,b], d, [meeting, event])
            p.partner = b; q.partner = a
            p.partnerEvent = union; q.partnerEvent = union
        }
        if p.culture != q.culture && strength >= 50 && draw(a,32,100,b) < p.curiosity / 3 {
            p.culture = q.culture
            emit(.learning, "\(p.name) adopted the \(Self.cultures[q.culture]) tradition",
                 "A bond of \(strength) with \(q.name) opened a new cultural affiliation.", [a,b], d, [meeting])
        }
        // Inventions require a complementary partnership and evidence that the
        // pair actually holds each prerequisite, even after a lost generation.
        if p.job != .child && q.job != .child && p.job != q.job &&
            draw(a,33,100,b) < (p.curiosity + q.curiosity + p.skill + q.skill) / 16 {
            for t in Self.techNames.indices where !known.contains(t) && (p.job == occupations[t] || q.job == occupations[t]) {
                guard needs[t].allSatisfy({ p.knowledge.contains($0) || q.knowledge.contains($0) }) else { continue }
                let inputs = needs[t].map { p.lessons[$0] ?? q.lessons[$0] }
                let prior = needs[t].map { Self.techNames[$0] }.joined(separator: " and ")
                let note = prior.isEmpty ? "A first principle" : "Combined " + prior
                let verb = discoveries[t] == nil ? "discovered" : "recovered"
                let proof = emit(.discovery, "\(Self.techNames[t]) \(verb)", "\(note) through a \(p.job.rawValue) and \(q.job.rawValue) collaboration.",
                                 [a,b], d, [meeting, p.jobEvent, q.jobEvent, p.studyEvent, q.studyEvent] + inputs)
                if discoveries[t] == nil { discoveries[t] = proof }
                known.insert(t)
                p.knowledge.insert(t); q.knowledge.insert(t)
                p.lessons[t] = proof; q.lessons[t] = proof
                break
            }
        }
        // An independent enterprise needs partners, tools, capital and a
        // market with room. Both founders pay from their personal balances.
        if (p.job == .maker && q.job == .merchant || p.job == .merchant && q.job == .maker),
           p.wealth >= 48 && q.wealth >= 48, p.ambition + q.ambition > 112,
           districts[d].forest >= 15, districts[d].workshops < districts[d].housing / 9,
           draw(a,35,100,b) < 20 + strength / 2 {
            let proof = emit(.building, "A partnership in \(districts[d].name)",
                             "\(p.name) and \(q.name) each invested 48 coins to open a workshop. It used 5 woodland units.",
                             [a,b], d, [meeting, p.jobEvent, q.jobEvent, p.grantEvent, q.grantEvent])
            districts[d].workshopEvent = proof
            districts[d].workshops += 1
            districts[d].forest -= 5
            p.wealth -= 48
            q.wealth -= 48
            spent += 96
        }
        lesson(&p, q, draw, meeting, d)
        lesson(&q, p, draw, meeting, d)
        people[a] = p; people[b] = q
    }

    private mutating func lesson(_ student: inout Person, _ teacher: Person, _ draw: Draw, _ source: Int?, _ d: Int) {
        guard student.age(year) >= 6, student.knowledge.count < Self.techNames.count,
              !teacher.knowledge.isEmpty, draw(student.id,34,100,teacher.id) < 26 + student.curiosity / 3 + (teacher.job == .teacher ? 25 : 0),
              let t = teacher.knowledge.subtracting(student.knowledge).min() else { return }
        let proof = emit(.learning, "\(student.name) learned \(Self.techNames[t])", "\(teacher.name) shared a technique they had already learned.",
                         [student.id, teacher.id], d, [source, teacher.lessons[t], student.birthEvent])
        student.knowledge.insert(t)
        student.lessons[t] = proof
        student.skill = min(100, student.skill + 2)
        student.studyEvent = proof
    }

    private mutating func teachAndHire(_ ids: [Int], _ count: [Int], _ draw: Draw, action: Intervention?) {
        var faculty = [[Int]](repeating: [], count: 6)
        var farmers = [Int](repeating: 0, count: 6)
        for id in ids {
            let p = people[id]!
            if p.job == .teacher { faculty[p.home].append(id) }
            if p.job == .farmer { farmers[p.home] += 1 }
        }
        for id in ids {
            var p = people[id]!
            let d = p.home, district = districts[p.home]
            let age = p.age(year)
            if age >= 6 && age < 18 {
                let gain = 1 + (education ? 2 : 0) + min(3, district.schools) + p.curiosity / 47
                p.skill = min(100, p.skill + gain)
                if age == 6 && (education || district.schools > 0) {
                    p.studyEvent = emit(.learning, "\(p.name) began school", "\(gain) skill this year through local schooling and curiosity.",
                                        [id], d, [p.birthEvent, district.schoolEvent, educationEvent])
                }
                if !faculty[d].isEmpty && (education || district.schools > 0) && draw(id, 40) < 30 {
                    let teacher = people[faculty[d][draw(id,41,faculty[d].count)]]!
                    lesson(&p, teacher, draw, district.schoolEvent ?? educationEvent, d)
                } else if let parent = p.parents.first, let teacher = people[parent], teacher.alive, draw(id,42) < 20 {
                    lesson(&p, teacher, draw, p.birthEvent, d)
                }
            }
            if age >= 18 {
                if case .vocation(let i, let job) = action, i == id && job != .child { continue }
                if age == 18 || (age < 60 && draw(id,43,1000) < 22 + p.ambition / 3) {
                    let mentor = p.friends.keys.min { l, r in
                        let a = p.friends[l]!, b = p.friends[r]!
                        return a == b ? l < r : a > b
                    }
                    let example = mentor.flatMap { people[$0]?.job }
                    let farmDemand = max(-12, min(28, 2 * (count[d] / 4 - farmers[d])))
                    let craft = min(24, district.workshops * 4)
                    let school = min(24, district.schools * 6) + (education ? 5 : 0)
                    let scores: [(Job, Int)] = [
                        (.farmer, 31 + farmDemand + 4 * (district.price - 4) + district.fertility/12),
                        (.maker, 13 + craft + p.ambition / 6),
                        (.merchant, 8 + p.social / 3 + (p.wealth >= 35 ? 6 : 0)),
                        (.teacher, -10 + school + p.skill / 3 + p.social / 10),
                        (.scholar, -17 + p.curiosity / 3 + p.skill / 3 + p.knowledge.count)
                    ]
                    var best = Job.farmer, high = Int.min
                    for (i, entry) in scores.enumerated() {
                        let score = entry.1 + draw(id,44+i,35) + (entry.0 == example ? 14 : 0) + (entry.0 == p.job ? 10 : 0)
                        if score > high { best = entry.0; high = score }
                    }
                    if best != p.job {
                        let inspiration = best == example ? mentor : nil
                        let inputs: [Int?] = [p.birthEvent, p.studyEvent, age == 18 ? educationEvent : nil, age == 18 ? district.schoolEvent : nil, inspiration.flatMap { p.friendshipEvents[$0] },
                                             best == .maker ? district.workshopEvent : nil,
                                             best == .teacher ? district.schoolEvent : nil,
                                             best == .teacher ? educationEvent : nil,
                                             best == .farmer ? district.hungerEvent : nil,
                                             best == .merchant && p.wealth >= 35 ? p.grantEvent : nil]
                        let reason = inspiration.map { " A friend, \(people[$0]!.name), works in this trade." } ?? ""
                        p.jobEvent = emit(.career, "\(p.name) became a \(best.rawValue)",
                                          "Highest local career score \(high), with skill \(p.skill), grain price \(district.price) and \(district.workshops) workshops.\(reason)",
                                          [id] + (inspiration.map { [$0] } ?? []), d, inputs)
                        p.job = best
                    }
                }
                if p.skill < 85 && draw(id,49) < p.curiosity / 2 { p.skill += 1 }
            }
            people[id] = p
        }
    }

    private mutating func market(_ ids: [Int], _ count: [Int], _ draw: Draw, drought: Int?, event: Int?) {
        var rain = [Int](), weather = [Int?](repeating: nil, count: 6)
        var crops = [Int](repeating: 0, count: 6)
        var traders = crops
        var exemplar = [Int?](repeating: nil, count: 6)
        for d in districts.indices {
            let dry = draw(d, 50) < 6
            rain.append(drought == d ? 22 : dry ? 43 : 83 + draw(d,51,35))
            if d == drought { weather[d] = event }
            else if dry {
                weather[d] = emit(.weather, "A dry year in \(districts[d].name)", "Rainfall reached just 43% of normal.", [], d)
            }
        }
        for id in ids {
            let p = people[id]!, d = p.home
            if p.job == .farmer {
                let yield = 370 + p.skill + (p.knowledge.contains(0) ? 70 : 0) + (p.knowledge.contains(7) ? 85 : 0)
                let water = p.knowledge.contains(4) ? max(85,rain[d]) : rain[d]
                crops[d] += yield * water * districts[d].fertility / 10000
                if exemplar[d] == nil { exemplar[d] = p.jobEvent }
            } else if p.job == .merchant {
                traders[d] += p.knowledge.contains(6) ? 4 : 2
            }
        }
        for d in districts.indices {
            let output = min(162, crops[d] / 100)
            harvest += output
            districts[d].harvest = output
            districts[d].food += output
        }

        for d in districts.indices where districts[d].food < count[d] {
            let sources = roads[d] + (bridge && (d == 1 || d == 4) ? [5 - d] : [])
            for s in sources {
                let volume = min(districts[d].food < count[d] ? count[d] - districts[d].food : 0,
                                 max(0, districts[s].food - count[s]), traders[s] + traders[d] + 3)
                if volume > 0 {
                    districts[d].food += volume
                    districts[s].food -= volume
                    if volume >= 6 || (s+d == 5 && abs(s-d) == 3) {
                        emit(.trade, "Grain reached \(districts[d].name)", "\(volume) rations from \(districts[s].name) covered a local deficit.", [], d,
                             [weather[d], exemplar[s], s+d == 5 ? bridgeEvent : nil])
                    }
                }
            }
        }
        for d in districts.indices {
            var place = districts[d]
            let taken = min(count[d], place.food)
            place.shortage = count[d] - taken
            place.food -= taken
            consumed += taken; foodShortfall += place.shortage
            let spoiled = max(place.food / 4, place.food - place.housing)
            loss += spoiled; place.food -= spoiled
            place.price = place.shortage > 0 ? 8 + min(4, place.shortage / 6) : place.food < count[d]/4 ? 6 : place.food < count[d]/2 ? 4 : 3
            if place.shortage > 0 {
                place.hungerEvent = emit(.trade, "Shortage in \(place.name)",
                                         "\(place.shortage) rations missing after trade. Harvest \(place.harvest) for \(count[d]) residents.",
                                         [], d, [weather[d], exemplar[d]])
            } else { place.hungerEvent = nil }
            districts[d] = place
        }
        for id in ids {
            var p = people[id]!
            guard p.job != .child else { continue }
            let d = p.home, district = districts[p.home]
            let premium: Int
            switch p.job {
            case .farmer: premium = rain[d] < 50 && !p.knowledge.contains(4) ? -4 : district.price - 3
            case .maker: premium = min(6, district.workshops) + (p.knowledge.contains(8) ? 4 : p.knowledge.contains(1) ? 2 : 0)
            case .merchant: premium = (p.route == d ? 0 : 3) + (p.knowledge.contains(3) ? 2 : 0) + (p.knowledge.contains(10) ? 3 : 0)
            case .teacher: premium = min(4,district.schools) + (p.knowledge.contains(5) ? 3 : 0)
            case .scholar: premium = min(4,p.knowledge.count) + (p.knowledge.contains(11) ? 4 : 0)
            case .child: premium = 0
            }
            let gross = 9 + p.skill/20 + premium
            let tax = education ? 2 : 1
            let rent = count[d] > district.housing ? 5 : 2
            let expenses = min(p.wealth + gross - tax, district.price + rent + p.wealth / 16 + (p.partner != nil ? 2 : 0))
            issued += gross
            spent += expenses
            p.wealth += gross - tax - expenses
            districts[d].treasury += tax
            if p.wealth == 0 { p.grantEvent = nil }
            people[id] = p
        }
    }

    private mutating func council(_ ids: [Int], _ count: [Int], _ draw: Draw) {
        var votes = [[Int]](repeating: [0,0,0], count: 6)
        for id in ids {
            let p = people[id]!
            guard p.job != .child else { continue }
            let d = p.home
            if count[d] >= districts[d].housing - 5 { votes[d][0] += 1 }
            else if p.curiosity + (p.culture == 2 ? 22 : 0) > 57 { votes[d][1] += 1 }
            else { votes[d][2] += 1 }
        }
        for d in districts.indices {
            var p = districts[d]
            // Timber structures require maintenance. Financial stress and a
            // sustained labor shortage can close the last workshop.
            p.forest = min(100, p.forest + (draw(d,60) < 36 ? 1 : 0))
            let upkeep = 2 * p.schools + 3 * p.workshops + max(0, (p.housing - 54) / 8)
            if upkeep > p.treasury && p.workshops > 0 {
                p.workshopEvent = emit(.building, "A workshop closed in \(p.name)",
                                       "The council had \(p.treasury) coins against \(upkeep) in maintenance.", [], d, [p.workshopEvent])
                p.workshops -= 1
            }
            let paid = min(p.treasury,upkeep)
            p.treasury -= paid
            spent += paid
            let room = p.housing < 150
            let choices = [room, p.schools < 1 + count[d] / 36, p.workshops < 2 + count[d] / 13]
            if p.treasury >= 210 && p.forest >= 16 {
                let candidates = (0...2).filter { choices[$0] && votes[d][$0] > 0 }
                if let pick = candidates.max(by: { votes[d][$0] < votes[d][$1] }) {
                    let label = ["eight new beds", "a school", "a workshop"][pick]
                    let proof = emit(.building, "\(p.name) funded \(label)",
                                     "\(votes[d][pick]) local votes. The council spent 210 coins and 6 woodland units.",
                                     [], d, [educationEvent])
                    if pick == 0 { p.housing += 8; p.housingEvent = proof }
                    if pick == 1 { p.schools += 1; p.schoolEvent = proof }
                    if pick == 2 { p.workshops += 1; p.workshopEvent = proof }
                    p.treasury -= 210; spent += 210; p.forest -= 6
                }
            }
            districts[d] = p
        }
        if !bridge && districts[1].treasury >= 860 && districts[4].treasury >= 860 {
            districts[1].treasury -= 860
            districts[4].treasury -= 860
            spent += 1720
            bridge = true
            bridgeEvent = emit(.building, "Two shores funded the middle crossing", "Both councils had 860 coins in reserve and shared the cost equally.", [], 1, [educationEvent])
        }
    }

    private mutating func households(_ ids: [Int], _ count: inout [Int], _ draw: Draw) {
        for id in ids {
            let p = people[id]!, d = p.home, age = p.age(year)
            let famine = 260 * districts[d].shortage / max(1, count[d]) / (p.wealth > 10 ? 2 : 1)
            let senescence = max(0,age - 53)
            let hazard = 18 + senescence * senescence + famine - (p.knowledge.contains(9) ? 12 : 0)
            if age >= 101 || draw(id,70,10000) < hazard {
                count[d] -= 1
                let children = ids.filter { people[$0]!.alive && people[$0]!.parents.contains(id) }
                let recipients = children.isEmpty ? p.partner.map { [$0] } ?? [] : children
                let shares = recipients.isEmpty ? 0 : p.wealth / recipients.count
                for heir in recipients { people[heir]!.wealth += shares }
                districts[d].treasury += p.wealth - shares * recipients.count
                let note = recipients.isEmpty ? "The council inherited \(p.wealth) coins." : "\(recipients.count) heirs received \(shares) coins each."
                emit(.death, "\(p.name) died at \(age)", "Annual mortality exposure \(hazard) per 10,000, with an age limit of 101. \(note)",
                     [id] + recipients, d, [p.birthEvent, famine > 0 ? districts[d].hungerEvent : nil, p.lessons[9]])
                people[id]!.wealth = 0
                people[id]!.died = year
                if let partner = p.partner {
                    people[partner]!.partner = nil
                    people[partner]!.partnerEvent = nil
                }
                people[id]!.partner = nil
                for friend in p.friends.keys {
                    people[friend]!.friends[id] = nil
                    people[friend]!.friendshipEvents[id] = nil
                }
                people[id]!.friends = [:]
                people[id]!.friendshipEvents = [:]
            }
        }
        for id in ids {
            var p = people[id]!
            guard p.alive else { continue }
            for friend in p.friends.keys.sorted() where id < friend && friend != p.partner {
                if draw(id,71,100,friend) < 10 {
                    p.friends[friend] = nil
                    p.friendshipEvents[friend] = nil
                    people[friend]!.friends[id] = nil
                    people[friend]!.friendshipEvents[id] = nil
                }
            }
            people[id] = p
            if let partner = p.partner, id < partner {
                let q = people[partner]!
                if p.home != q.home {
                    let dest = count[p.home] - districts[p.home].housing <= count[q.home] - districts[q.home].housing ? p.home : q.home
                    let migrant = p.home == dest ? q : p
                    move(migrant, to: dest, &count, cause: p.partnerEvent, reason: "Joined a partner where housing pressure was lower or equal.")
                }
                let d = people[id]!.home
                let older = max(p.age(year), q.age(year))
                let younger = min(p.age(year), q.age(year))
                if younger >= 20 && older <= 46 {
                    let pressure = max(0,count[d] - 55) + 2 * max(0,count[d] - districts[d].housing)
                    let rate = max(8, 225 - pressure * 2 - districts[d].shortage * 2 + min(15, (p.wealth + q.wealth) / 8))
                    if draw(id,72,1000,partner) < rate {
                        birth(p,q,d,rate,draw)
                        count[d] += 1
                    }
                }
            } else if p.partner == nil && p.age(year) >= 18 && p.route != p.home {
                let target = districts[p.route], here = districts[p.home]
                let pull = here.price - target.price + (target.housing - count[p.route] > 0 ? 2 : -3)
                            + (p.job == .maker ? target.workshops - here.workshops : 0)
                if pull > 0 && p.wealth >= 10 && draw(id,73) < min(15,pull + p.ambition/22) {
                    people[id]!.wealth -= 10; spent += 10
                    move(p, to: p.route, &count, cause: here.hungerEvent, reason: "Spent 10 coins to settle after a visit. Grain prices \(here.price) vs \(target.price), destination capacity \(target.housing).")
                }
            }
        }
    }

    private mutating func move(_ p: Person, to d: Int, _ count: inout [Int], cause: Int?, reason: String) {
        let proof = emit(.move, "\(p.name) moved to \(districts[d].name)", reason,
                         [p.id], d, [cause, p.homeEvent, districts[d].housingEvent, p.partner == nil ? p.routeEvent : nil, p.partner == nil ? p.grantEvent : nil])
        count[p.home] -= 1
        count[d] += 1
        people[p.id]!.home = d
        people[p.id]!.homeEvent = proof
    }

    private mutating func birth(_ p: Person, _ q: Person, _ d: Int, _ rate: Int, _ draw: Draw) {
        // A birth identity depends only on seed, year and its two parents. An
        // unrelated earlier birth never renumbers subsequent children.
        let id = Int(draw.bits(p.id,74,q.id) & 0x3fff_ffff_ffff_ffff) + 1000
        precondition(people[id] == nil, "Birth identity collision")
        let parent = draw(id,75,2) == 0 ? p : q
        let name = firstNames[draw(id,76,firstNames.count)] + " " + (parent.name.split(separator: " ").last.map(String.init) ?? "")
        func trait(_ a: Int, _ b: Int, _ channel: Int) -> Int {
            min(100,max(0,(a + b) / 2 + draw(id,channel,71) - 35))
        }
        var baby = Person(id: id, name: name, born: year, home: d, route: d, job: .child, wealth: 0, skill: 0,
                          curiosity: trait(p.curiosity,q.curiosity,77), social: trait(p.social,q.social,78),
                          ambition: trait(p.ambition,q.ambition,79), culture: parent.culture, parents: [p.id,q.id])
        baby.birthEvent = emit(.birth, "\(name) was born",
                               "Parents \(p.name) and \(q.name). Their household birth chance was \(rate) per 1,000 after crowding, reserves and shortages.",
                               [id,p.id,q.id], d, [p.partnerEvent, people[p.id]?.homeEvent, people[q.id]?.homeEvent,
                                                  districts[d].hungerEvent, districts[d].housingEvent, p.grantEvent, q.grantEvent])
        people[id] = baby
    }
}
