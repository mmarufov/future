import SwiftUI

// A reconstructed diary permits queries about ordinary visits, including the
// ones that never produced a public event. No annual diaries go into the save.
struct Diary: Sendable {
    struct Entry: Sendable {
        let person: Person
        let partner: String?
        let acts: [Record]
        let year: Int
        func different(_ other: Entry) -> Bool {
            if person.differs(from:other.person) || person.routeOrigin != other.person.routeOrigin { return true }
            return !acts.elementsEqual(other.acts) { a,b in
                a.kind == b.kind && a.people == b.people && a.district == b.district && a.title == b.title && a.detail == b.detail
            }
        }
    }
    var years: [Int:Entry] = [:]
    var family = [Person]()
    var person: Person?
    var townNames: [String] = []
    init(book: Chronicle,lane: Int,id: Int) {
        let commands = book.commands(lane,through:book.cursor)
        var world = World(seed:book.seed)
        for y in 0...book.cursor {
            if Task.isCancelled { return }
            let start = world.events.count
            if y > 0 { world.step(commands[y]) }
            guard let p = world.people[id] else { continue }
            let records = world.events.dropFirst(start).filter { $0.people.contains(id) }
            years[y] = Entry(person:p,partner:p.partner.flatMap {world.people[$0]?.name},acts:records,year:y)
            person = p
            if !p.alive { break }
        }
        if let p = person { family = world.relatives(p) }
        townNames = world.districts.map(\.name)
    }
}

struct LifeLines: View {
    let s: Studio
    let id: Int
    @State private var reference: Int
    @State private var diaries = [Diary]()
    @State private var filter = 0
    @State private var highlight: Int?
    init(s: Studio, id: Int) {
        self.s = s
        self.id = id
        _reference = State(initialValue:s.control?.id ?? s.branch.parent ?? s.book.branches.first(where:{$0.id != s.branch.id})?.id ?? -1)
    }
    private var lanes: [Int] { reference == -1 ? [s.branch.id] : [reference,s.branch.id] }
    private func changed(_ y: Int) -> Bool {
        guard diaries.count == 2 else { return false }
        switch (diaries[0].years[y],diaries[1].years[y]) {
        case (.none,.none): return false
        case (.some(let a),.some(let b)): return a.different(b)
        default: return true
        }
    }
    private var years: [Int] {
        (0...s.book.cursor).filter { y in
            if filter == 1 { return changed(y) }
            if filter == 2 { return diaries.contains { !($0.years[y]?.acts.isEmpty ?? true) } }
            return diaries.contains { $0.years[y] != nil }
        }
    }
    private func go(_ lane: Int,_ year: Int,_ target: Page) {
        s.go(lane,against:lanes.first(where:{$0 != lane}),year:year,page:target)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:17) {
            HStack(spacing:16) {
                if let p = s.world.people[id] ?? s.other?.people[id] {
                    Portrait(p:p,size:56)
                    VStack(alignment:.leading,spacing:5) {
                        Eyebrow("A life across time  /  through Y\(s.book.cursor)",.sea)
                        Text(p.name).headline(30)
                    }
                }
                Spacer()
                Picker("Compare with",selection:$reference) {
                    Text("No comparison").tag(-1)
                    ForEach(s.book.branches.filter { $0.id != s.branch.id }) { b in Text(b.name).tag(b.id) }
                }.frame(width:260)
                Glyph("xmark","Return to valley") { s.show(.valley) }.keyboardShortcut(.cancelAction)
            }
            DividerLine()
            if diaries.count == lanes.count {
                ScrollViewReader { proxy in
                    let different = years.filter(changed)
                    HStack {
                        Picker("",selection:$filter) {
                            Text("All years").tag(0)
                            if reference != -1 { Text("Differences").tag(1) }
                            Text("Recorded events").tag(2)
                        }.pickerStyle(.segmented).labelsHidden().frame(width:330)
                        if let y = different.first {
                            Button("First visible difference   Y\(y)  ↓") { highlight = y; proxy.scrollTo(y,anchor:.top) }.buttonStyle(Tile(tint:.ember,small:true))
                        }
                        Spacer()
                        Text("Select a visit to return to the preceding year.").quiet()
                    }
                    HStack(alignment:.top,spacing:14) {
                        Color.clear.frame(width:58,height:1)
                        ForEach(lanes.indices,id:\.self) { i in
                            intro(diaries[i],lane:lanes[i],tone:i == 0 ? .sea : .ember)
                        }
                    }
                    ScrollView {
                        LazyVStack(spacing:9) {
                            if years.isEmpty {
                                Text("No matching years for this person in the selected histories.").quiet().padding(24)
                            }
                            ForEach(years,id:\.self) { y in
                                HStack(alignment:.top,spacing:14) {
                                    VStack(spacing:5) {
                                        Text("Y\(y)").font(.headline.monospacedDigit())
                                        if changed(y) { Image(systemName:"diamond.fill").font(.caption2).foregroundStyle(Color.ember) }
                                    }.frame(width:58).padding(.top,13)
                                    ForEach(lanes.indices,id:\.self) { i in
                                        entry(diaries[i],y,lanes[i],i == 0 ? .sea : .ember)
                                    }
                                }.id(y).background(highlight == y ? Color.ember.opacity(0.07) : .clear,in:RoundedRectangle(cornerRadius:12))
                            }
                        }
                    }
                    Text("A diamond marks a difference in recorded events, visits, or personal state. Years are reconstructed from the seed through the current census, even beyond a timeline's saved head.").quiet()
                }
            } else { ProgressView("Retracing market visits…").frame(maxWidth:.infinity,maxHeight:.infinity) }
        }.padding(28).task(id:reference) {
            diaries = []; highlight = nil; filter = 0
            let selection = lanes, book = s.book, resident = id
            let build = Task.detached(priority:.userInitiated) { selection.map { Diary(book:book,lane:$0,id:resident) } }
            let result = await withTaskCancellationHandler(operation:{ await build.value },onCancel:{ build.cancel() })
            if !Task.isCancelled { diaries = result }
        }
    }
    @ViewBuilder private func intro(_ diary: Diary,lane: Int,tone: Color) -> some View {
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(s.book[lane].name).headline(19)
                Spacer()
                Button("Open") { go(lane,s.book.cursor,.person(id)) }.buttonStyle(Tile(tint:tone,small:true))
            }
            if let p = diary.person {
                let from = p.born <= 0 ? "Founder" : "Born Y\(p.born)"
                let until = p.died.map { "Died Y\($0)" } ?? "Age \(p.age(s.book.cursor))"
                Text("\(from)  ·  \(until)  ·  \(p.job.label)  ·  \(diary.family.count) children").foregroundStyle(tone)
                Text(diary.family.isEmpty ? "No children by this date." : diary.family.map(\.name).joined(separator:"  ·  ")).quiet().lineLimit(2)
            } else { Text("No birth recorded here by this date.").foregroundStyle(tone) }
        }.insetCard(tone)
    }
    @ViewBuilder private func entry(_ diary: Diary,_ y: Int,_ lane: Int,_ tone: Color) -> some View {
        VStack(alignment:.leading,spacing:8) {
            if let entry = diary.years[y] {
                let p = entry.person
                HStack {
                    Text("\(diary.townNames[p.home])   ·   \(p.job.label)").fontWeight(.medium)
                    Spacer()
                    Text("\(p.wealth) coins   /   Skill \(p.skill)").font(.caption.monospacedDigit()).foregroundStyle(Color.mist)
                }
                if let origin = p.routeOrigin, let slot = p.marketSlot {
                    Button { go(lane,y-1,.person(id)) } label: {
                        Label("\(diary.townNames[origin]) → \(diary.townNames[p.route])    ·    Market slot \(slot)",systemImage:"arrow.uturn.backward")
                    }.buttonStyle(.plain).foregroundStyle(tone)
                }
                if let partner = entry.partner { Text("Partner   "+partner).quiet() }
                ForEach(entry.acts) { event in
                    Button { go(lane,y,.evidence(event.id)) } label: {
                        HStack {
                            Image(systemName:event.kind.symbol).foregroundStyle(event.kind.color)
                            Text(event.title).lineLimit(2)
                            Spacer()
                            Image(systemName:"arrow.up.right").foregroundStyle(Color.mist).font(.caption2)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } else {
                Text((diary.person?.died ?? Int.max) < y ? "Life ended" : "No birth yet").quiet()
            }
        }.insetCard(changed(y) ? tone : .white)
    }
}
