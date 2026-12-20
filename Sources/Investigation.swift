import SwiftUI

extension World {
    func relatives(_ p: Person) -> [Person] {
        people.values.filter { $0.parents.contains(p.id) }.sorted { ($0.born,$0.id) < ($1.born,$1.id) }
    }
    /// Follow only producer edges, including same-year edges in execution order.
    func pathToAction(_ target: Int) -> [Record] {
        guard events.indices.contains(target) else { return [] }
        var next = [Int:Int]()
        var queue = [target], i = 0
        while i < queue.count {
            let node = queue[i]
            if events[node].kind == .intervention {
                var path = [events[node]]
                while let child = next[path.last!.id] { path.append(events[child]) }
                return path
            }
            for input in events[node].causes where next[input] == nil {
                next[input] = node
                queue.append(input)
            }
            i += 1
        }
        return []
    }
    func descendants(of index: Int) -> [Record] {
        var affected: Set<Int> = [index]
        var links = [Record]()
        for e in events.dropFirst(index+1) where !affected.isDisjoint(with:e.causes) {
            affected.insert(e.id)
            links.append(e)
        }
        return links
    }
}

struct Life: View {
    @ObservedObject var s: Studio
    let id: Int
    @State private var page = 0
    @State private var subjectOnly = false
    @ViewBuilder private func snapshot(_ p: Person?, _ w: World, _ lane: String, _ color: Color) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Eyebrow(lane,color)
            if let p {
                Text("\(p.job.label)  ·  \(w.districts[p.home].name)  ·  \(p.wealth) coins").fontWeight(.medium)
                let mate = p.partner.flatMap { w.people[$0]?.name }
                if p.age(w.year) < 18 {
                    Text("Age \(p.age(w.year))  ·  Parents  " + p.parents.compactMap { w.people[$0]?.name }.joined(separator:" & ")).quiet()
                } else {
                    let count = w.relatives(p).count
                    Text("\(p.died.map { "Died Y\($0)" } ?? mate ?? "Unpartnered")  ·  \(count) \(count == 1 ? "child" : "children")  ·  \(p.knowledge.count) ideas").quiet()
                }
            } else {
                Text("No birth in this history by year \(w.year).").font(.system(size:14,weight:.medium,design:.serif))
            }
        }.insetCard(color)
    }
    var body: some View {
        let w = s.world
        let active = w.people[id]
        let reference = s.other?.people[id]
        if let p = active ?? reference {
            HStack(spacing:11) {
                Portrait(p:p,size:53)
                VStack(alignment:.leading,spacing:4) {
                    Text(p.name).headline(21)
                    Text("\(p.job.label)  ·  \(p.alive ? "Age" : "Died at") \(p.age(w.year))").quiet()
                }
                Spacer()
                Glyph(s.book.bookmarks.contains(id) ? "bookmark.fill" : "bookmark","Follow this person",.ember) { s.mark(id) }
            }
            Button { s.show(.diary(id)) } label: {
                Label("Year by year",systemImage:"calendar").frame(maxWidth:.infinity)
            }.buttonStyle(Tile(tint:.sea,small:true))
            if let alt = s.other {
                snapshot(reference,alt,"A  /  "+(s.control?.name ?? ""),.sea)
                snapshot(active,w,"B  /  "+s.branch.name,.ember)
                Button("Swap histories and follow \(p.name)") {
                    if let c = s.control { s.go(c.id,against:s.branch.id,year:w.year,page:.person(id)) }
                }.buttonStyle(Tile(small:true))
            }
            if let person = active {
                biography(person)
            } else if let q = reference, let other = s.other {
                Text("Look at the parents in B. Check their partners, encounters and birth records to explore the missing link.").quiet()
                ForEach(q.parents,id:\.self) { parent in
                    if let p = w.people[parent] ?? other.people[parent] { ResidentRow(s:s,p:p,note:w.people[parent] == nil ? "A only" : "Parent") }
                }
            }
        } else {
            Text("Before this life").headline()
            Text("No birth recorded at this date. Move forward through the timeline to find them again.").quiet()
            Button("Latest year") { s.seek(s.branch.head) }.buttonStyle(Tile())
        }
    }
    @ViewBuilder private func biography(_ p: Person) -> some View {
        let w = s.world
        let first = p.born < 0 ? "Founder · born \(-p.born) years before settlement" : "Born Y\(p.born)"
        Text(first+(p.died.map { "  ·  Died Y\($0)" } ?? "")).quiet()
        HStack {
            SmallStat("Savings","\(p.wealth)")
            SmallStat("Skill","\(p.skill)")
            SmallStat("Friends","\(p.friends.count)")
        }
        if p.alive {
            HStack {
                Button { s.camera.locate(p,in:w) } label: { Label("Locate",systemImage:"location") }.buttonStyle(Tile(tint:.sea,small:true))
                Button { s.beginEdit(id) } label: { Label("Change a choice",systemImage:"arrow.triangle.branch") }.buttonStyle(Tile(tint:.ember,small:true))
            }
        }
        Picker("",selection:$page) { Text("Life").tag(0); Text("Family").tag(1); Text("Mind").tag(2) }.pickerStyle(.segmented).labelsHidden()
        if page == 0 {
            if let origin = p.routeOrigin, let slot = p.marketSlot {
                VStack(alignment:.leading,spacing:7) {
                    Eyebrow("Y\(p.died ?? w.year)  /  Market visit  ·  Slot \(slot)",.sea)
                    Text("\(w.districts[origin].name)  →  \(w.districts[p.route].name)").headline(17)
                    Button("Revisit the previous census") { s.seek((p.died ?? w.year)-1) }.buttonStyle(Tile(small:true))
                }.insetCard(.sea)
            }
            let records = w.events.reversed().filter { e in
                e.people.contains(id) && (!subjectOnly || ![.death,.learning].contains(e.kind) || e.people.first == id)
            }
            Toggle("Hide inheritance and teaching roles",isOn:$subjectOnly).toggleStyle(.checkbox).font(.caption)
            Eyebrow("Recorded life  /  \(records.count) \(records.count == 1 ? "event" : "events")")
            Ledger(s:s,records:records)
        } else if page == 1 {
            Family(s:s,p:p)
        } else {
            Text(World.cultures[p.culture]+" tradition").headline(18)
            ForEach(["Curiosity","Sociability","Ambition"],id:\.self) { label in
                let n = label == "Curiosity" ? p.curiosity : label == "Ambition" ? p.ambition : p.social
                HStack { Text(label).frame(width:84,alignment:.leading); ProgressView(value:Double(n)/100); Text("\(n)") }
            }
            Eyebrow("Where ideas came from")
            if p.knowledge.isEmpty { Text("No recorded techniques.").quiet() }
            ForEach(p.knowledge.sorted(),id:\.self) { t in
                if let proof = p.lessons[t] {
                    Button { s.open(.evidence(proof)) } label: {
                        HStack { Image(systemName:"book"); Text(World.techNames[t]); Spacer(); Text("Y\(w.events[proof].year)  ↗") }
                    }.buttonStyle(.plain).foregroundStyle(Color.sea)
                }
            }
            Eyebrow("Current ties  /  strength")
            ForEach(p.friends.keys.sorted(),id:\.self) { f in
                if let q = w.people[f] { ResidentRow(s:s,p:q,note:"\(p.friends[f] ?? 0)") }
            }
        }
    }
}

struct Family: View {
    @ObservedObject var s: Studio
    let p: Person
    private func node(_ person: Person) -> some View {
        Button { if p.id != person.id { s.open(.person(person.id)) } } label: {
            VStack(spacing:4) {
                Portrait(p:person)
                Text(person.name).font(.caption.weight(.medium)).lineLimit(1)
                Text(person.born < 0 ? "Founder" : "Y\(person.born)").font(.caption2).foregroundStyle(Color.mist)
            }.frame(maxWidth:.infinity).padding(.vertical,6).background((person.id == p.id ? Color.ember : .sea).opacity(0.07),in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain)
    }
    var body: some View {
        let w = s.world
        let children = w.relatives(p)
        let followed = s.book.families.contains(p.id)
        VStack(spacing:7) {
            if !p.parents.isEmpty {
                HStack { ForEach(p.parents,id:\.self) { i in if let q = w.people[i] { node(q) } } }
                Image(systemName:"arrow.down").foregroundStyle(Color.mist)
            } else { Eyebrow("Founding generation") }
            HStack {
                node(p)
                if let id = p.partner, let q = w.people[id] { Image(systemName:"heart").foregroundStyle(Color.ember); node(q) }
            }
            if !children.isEmpty {
                Image(systemName:"arrow.down").foregroundStyle(Color.mist)
                Eyebrow("All children of "+p.name)
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())]) {
                    ForEach(children) { q in node(q) }
                }
            } else { Text("No children recorded.").quiet() }
        }
        Button(followed ? "Unfollow this family" : "Follow this person and descendants") { s.mark(p.id,family:true) }
            .buttonStyle(Tile(tint:.sea,small:true))
        let grandchildren = children.flatMap { w.relatives($0) }
        if !grandchildren.isEmpty {
            Eyebrow("\(grandchildren.count) grandchildren")
            Residents(s:s,people:grandchildren)
        }
    }
}

struct Evidence: View {
    @ObservedObject var s: Studio
    let e: Record
    @State private var all = false
    @State private var result = ""
    @State private var testing = false
    var body: some View {
        let w = s.world
        let path = w.pathToAction(e.id)
        Eyebrow("Y\(e.year)  /  \(e.kind.rawValue)  /  Record \(e.id)",e.kind.color)
        Text(e.title).headline(23)
        Text(e.detail).font(.system(size:14)).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
        HStack {
            Button("Before this event") { if let actor = e.people.first(where:{ (w.people[$0]?.born ?? e.year) < e.year }) { s.open(.person(actor)) }; s.seek(e.year-1) }.buttonStyle(Tile(tint:.ember,small:true)).help("Return to the previous census, then fracture time")
            Button("View Y\(e.year)") { s.seek(e.year) }.buttonStyle(Tile(small:true))
        }
        Button { s.show(.threads(e.id)) } label: {
            Label("Open causal map",systemImage:"point.3.connected.trianglepath.dotted").frame(maxWidth:.infinity)
        }.buttonStyle(Tile(tint:.sea,small:true))
        ForEach(Array(Set(e.people)).sorted(),id:\.self) { id in if let p = w.people[id] { ResidentRow(s:s,p:p) } }
        if let d = e.district {
            Button { s.open(.place(d),focus:true) } label: { Label(w.districts[d].name,systemImage:"mappin") }.buttonStyle(.plain).foregroundStyle(Color.sea)
        }
        DividerLine()
        Text("Why did this happen?").headline(19)
        if !path.isEmpty && path.count > 1 {
            VStack(alignment:.leading,spacing:7) {
                Eyebrow("Path from a change",.ember)
                ForEach(path) { item in
                    if item.id != path.first?.id { Image(systemName:"arrow.down").foregroundStyle(Color.mist).font(.caption) }
                    Button { s.open(.evidence(item.id)) } label: {
                        Text("Y\(item.year)   \(item.title)").multilineTextAlignment(.leading).font(.system(size:12.5,weight:.medium))
                            .fixedSize(horizontal:false,vertical:true).foregroundStyle(item.id == e.id ? Color.cream : .ember)
                    }.buttonStyle(.plain)
                }
            }.insetCard(.ember)
        }
        if e.causes.isEmpty {
            Text(e.kind == .intervention ? "This change was applied at the start of the year." : "No earlier event was linked. Initial traits, local conditions and keyed draws can also affect a decision.").quiet()
        } else {
            Eyebrow("Recorded inputs  /  \(e.causes.count)")
            Text("Inputs and contributing context used by the rule. A link alone cannot show that an input was necessary.").quiet()
            ForEach(e.causes,id:\.self) { i in RecordRow(s:s,e:w.events[i]) }
        }
        let actions = s.book.lineage(s.branch.id).filter { $0.action != nil && $0.fork < e.year }
        if let node = actions.first(where:{ $0.fork+1 == path.first?.year }) ?? actions.last {
            VStack(alignment:.leading,spacing:9) {
                Eyebrow("Controlled rerun",.sea)
                Text(node.action?.label(in:w) ?? "").fontWeight(.medium)
                if node.id != actions.last?.id {
                    Text("Later commands are requested again. Some may no longer be possible.").quiet()
                }
                Text("Remove the change at Y\(node.fork+1). Search Y\(e.year) for the same kind, title, participants and place.").quiet()
                if !result.isEmpty { Text(result).fixedSize(horizontal:false,vertical:true) }
                Button(testing ? "Replaying…" : "Run without the change") { test(node) }
                    .buttonStyle(Tile(tint:.sea,small:true)).disabled(testing)
            }.insetCard(.sea)
        }
        let links = all ? w.descendants(of:e.id) : w.events.dropFirst(e.id+1).filter { $0.causes.contains(e.id) }
        Eyebrow("Where it leads  /  \(links.count)")
        Toggle("Include indirect links",isOn:$all).toggleStyle(.checkbox)
        Ledger(s:s,records:links)
    }
    private func test(_ node: Branch) {
        testing = true
        let b = s.book, event = e
        DispatchQueue.global(qos:.userInitiated).async {
            let commands = b.commands(b.selected,through:event.year)
            var control = World(seed:b.seed), treated = control
            for y in 1...event.year {
                treated.step(commands[y])
                control.step(y == node.fork+1 ? nil : commands[y])
            }
            let replicated = treated.events.indices.contains(event.id) && treated.events[event.id] == event
            let match = control.events.contains {
                $0.year == event.year && $0.kind == event.kind && $0.title == event.title &&
                $0.people.sorted() == event.people.sorted() && $0.district == event.district
            }
            let answer = match ? "A matching record still appeared." : "No matching record appeared that year."
            DispatchQueue.main.async {
                result = replicated ? "Original reproduced. "+answer : "Original did not reproduce. No conclusion."
                testing = false
            }
        }
    }
}

struct Impact: View {
    @ObservedObject var s: Studio
    let a: World
    let b: World
    let d: Difference
    @State private var pick = 0
    private var differenceYears: [Int] {
        let left = s.book.commands(s.control?.id ?? 0,through:a.year)
        let right = s.book.commands(s.branch.id,through:b.year)
        return Set(left.keys).union(right.keys).filter { left[$0] != right[$0] }.sorted()
    }
    private func pair(_ label: String,_ x: Int,_ y: Int) -> some View {
        HStack {
            Text(label).foregroundStyle(Color.mist)
            Spacer()
            Text("\(x)").foregroundStyle(Color.sea)
            Image(systemName:"arrow.right").font(.caption2).foregroundStyle(Color.mist)
            Text("\(y)").foregroundStyle(Color.ember)
        }.monospacedDigit()
    }
    var body: some View {
        let changes = differenceYears
        let lives = HuntCensus(a).different(from:b)
        HStack {
            Text("Two histories").headline()
            Spacer()
            Glyph("arrow.left.arrow.right","Swap A and B") { if let c = s.control { s.go(c.id,against:s.branch.id,year:b.year) } }
        }
        if let first = changes.first {
            VStack(alignment:.leading,spacing:7) {
                Eyebrow(changes.count == 1 ? "One changed input  /  Y\(first)" : "\(changes.count) changed inputs",.ember)
                if let e = b.events.first(where:{ $0.kind == .intervention && changes.contains($0.year) }) {
                    RecordRow(s:s,e:e)
                } else { Text("A contains the earlier intervention. Swap sides to open it.").quiet() }
                HStack {
                    Button("From Y\(first-1)") { s.seek(first-1) }.buttonStyle(Tile(small:true))
                    if let person = s.book.commands(s.branch.id,through:first)[first]?.actor {
                        Button("Follow both lives") { s.show(.diary(person)) }.buttonStyle(Tile(tint:.sea,small:true))
                    }
                }
            }.insetCard(.ember)
        } else {
            Text("No command differences by this census. Advance time to test whether the histories stay together.").quiet()
        }
        VStack(spacing:9) {
            pair("Residents",a.population,b.population)
            pair("Savings",a.wealth,b.wealth)
            pair("Discoveries",a.discoveries.count,b.discoveries.count)
            pair("Stored grain",a.stock,b.stock)
        }
        Trends(s:s)
        let union = a.population + b.people.values.filter { $0.alive && a.people[$0.id]?.alive != true }.count
        Text("\(lives) of \(union) lives differ").headline(20)
        Text("Hunter counts a living ID once if presence, work, home, partner, tradition, knowledge or friend IDs differ.").quiet()
        if let birth = b.events.first(where: { $0.kind == .birth && a.people[$0.people[0]] == nil }) {
            VStack(alignment:.leading,spacing:2) {
                Eyebrow("First birth only in B",.ember)
                RecordRow(s:s,e:birth)
                Button("Trace this birth") { s.show(.threads(birth.id)) }.buttonStyle(Tile(tint:.ember,small:true))
            }.insetCard(.ember)
        }
        DiscoveryGap(s:s,a:a,b:b)
        Eyebrow("All lives  /  includes the deceased")
        HStack {
            SmallStat("A only","\(d.onlyA.count)",.sea)
            SmallStat("B only","\(d.onlyB.count)",.ember)
            SmallStat("Changed","\(d.changed.count)")
        }
        Picker("",selection:$pick) { Text("B only").tag(0); Text("A only").tag(1); Text("Changed").tag(2) }.labelsHidden().pickerStyle(.segmented)
        if pick == 2 { Text("Shared identities. Also compares savings, skills, ties by strength, death year and destination.").quiet() }
        let ids = pick == 0 ? d.onlyB : pick == 1 ? d.onlyA : d.changed
        let people = ids.compactMap { b.people[$0] ?? a.people[$0] }.sorted { ($0.born,$0.id) < ($1.born,$1.id) }
        if people.isEmpty { Text("None in this group yet.").quiet() }
        Residents(s:s,people:people)
    }
}

private struct DiscoveryGap: View {
    let s: Studio
    let a,b: World
    private func year(_ w: World, _ tech: Int) -> Int? { w.discoveries[tech].map { w.events[$0].year } }
    @ViewBuilder private func jump(_ w: World,_ t: Int,_ active: Bool) -> some View {
        if let id = w.discoveries[t] {
            Button("Y\(w.events[id].year)") {
                if active { s.open(.evidence(id)) }
                else if let c = s.control { s.go(c.id,against:s.branch.id,year:a.year,page:.evidence(id)) }
            }.buttonStyle(Tile(tint:active ? .ember : .sea,small:true)).help("Read the discovery in this history")
        } else { Text("None").font(.caption).foregroundStyle(Color.mist) }
    }
    var body: some View {
        let shifted = World.techNames.indices.filter { year(a,$0) != year(b,$0) }
        if !shifted.isEmpty {
            DisclosureGroup("Different discovery years  ·  \(shifted.count)") {
                VStack(spacing:6) {
                    ForEach(shifted,id:\.self) { tech in
                        HStack {
                            Text(World.techNames[tech]).lineLimit(2)
                            Spacer()
                            jump(a,tech,false)
                            jump(b,tech,true)
                        }
                    }
                }.padding(.top,8)
            }.insetCard()
        }
    }
}
