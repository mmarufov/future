import SwiftUI

private struct Dialog<Content:View>: View {
    let s: Studio
    let title: String
    let kicker: String
    let width: CGFloat
    let content: Content
    init(_ s: Studio, _ title: String, _ kicker: String, width: CGFloat = 550, @ViewBuilder content: () -> Content) {
        self.s = s; self.title = title; self.kicker = kicker; self.width = width; self.content = content()
    }
    var body: some View {
        VStack(alignment:.leading,spacing:19) {
            HStack {
                VStack(alignment:.leading,spacing:6) {
                    Eyebrow(kicker,.sea)
                    Text(title).headline(29)
                }
                Spacer()
                Glyph("xmark","Return to the valley") { s.show(.valley) }.keyboardShortcut(.cancelAction)
            }
            DividerLine()
            content
        }.padding(27).frame(width:width)
            .background(Color.panel,in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(Color.hair))
            .shadow(color:.black.opacity(0.4),radius:36,y:16)
    }
}

struct Genesis: View {
    let s: Studio
    @State var seed = String(UInt64.random(in:1...9_999_999))
    @State var years = 0
    var body: some View {
        Dialog(s,"Settle a new valley","Six towns  /  300 founders") {
            Text("The seed determines the founders, local resources and the sequence of opportunities. Your current timelines stay in Saved worlds.").quiet()
            HStack {
                TextField("Seed",text:$seed)
                Glyph("dice","Generate another seed") { seed = String(UInt64.random(in:1...9_999_999)) }
            }
            Picker("Start after",selection:$years) {
                ForEach([0,10,25,50,100],id:\.self) { n in Text("\(n) years").tag(n) }
            }.pickerStyle(.segmented)
            Button("Create civilization") { if let n = UInt64(seed) { s.load(Chronicle(seed:n,year:years)) } }
                .buttonStyle(Tile(tint:.sea,filled:true)).disabled(UInt64(seed)==nil)
        }
    }
}
struct ShelfView: View {
    let s: Studio
    @State var worlds: [ShelfItem] = []
    var body: some View {
        Dialog(s,"Saved worlds","Local archive  /  Autosave") {
            ScrollView {
                LazyVStack(spacing:8) {
                    ForEach(worlds) { item in
                        let b = item.book
                        Button { s.load(b,id:item.id) } label: {
                            HStack {
                                Wings().frame(width:33,height:29)
                                VStack(alignment:.leading,spacing:5) {
                                    Text("Seed \(String(b.seed))   /   \(b[b.selected].name)").fontWeight(.medium)
                                    Text("\(item.saved.formatted())   ·   \(b.branches.count) \(b.branches.count == 1 ? "timeline" : "timelines")").quiet()
                                }
                                Spacer()
                                if item.id == s.savedID { Eyebrow("Current",.sea) }
                                Text("Y\(b.cursor)").monospacedDigit()
                            }.insetCard()
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(height:294)
            HStack {
                Button("New civilization") { s.show(.create) }.buttonStyle(Tile(tint:.sea,filled:true))
                Spacer()
                Button("Import…") { s.importFile() }.buttonStyle(Tile())
                Button("Export current…") { s.exportFile() }.buttonStyle(Tile())
            }
        }.onAppear { worlds = s.shelf.all() }
    }
}

struct Guide: View {
    let s: Studio
    private let notes = [
        ("01   A life","Choose People or click a walker. Locate frames their current position. Open Year by year to change any recorded visit. Pin a person or their descendants to see milestones during playback."),
        ("02   A turning point","Pick a meeting in a life story. Choose Before this event, then Fracture time. Send one of the two somewhere else for a year. The original history stays intact."),
        ("03   Two futures","Play both timelines with Space. A is the reference. B is active. Both cameras move together. In Changes, choose an exclusive birth to meet someone who only exists on one side."),
        ("04   Evidence","Open any record. Open the map to trace earlier inputs and later effects. Each link points to a rule input or relevant context. A linked record alone cannot prove necessity. Try the same fork without a change to check replay."),
        ("05   The hunt","Butterfly Hunter opens a collection of paired experiments. Replay a finding, or start your own from the active census. The window must stay open and your Mac awake for ongoing trials."),
        ("06   Controls","Drag to pan. Right-drag to orbit. Scroll or pinch to zoom. Double-click a town to frame it. The tag hides labels. Drag the bottom rail through up to 200 years. Playback rates are targets."),
        ("07   The scale of the model","Every step is a year. A walker illustrates that year's market journey on a loop. Markets use 24 time slots. Seasons and lighting are display settings. A town view aggregates households and public buildings. The valley is fictional."),
        ("08   Local by design","Your archive saves automatically on this Mac. Export a copy before moving computers. Books store commands for this version of the simulation. No accounts or network connection are needed.")
    ]
    var body: some View {
        Dialog(s,"A field guide to other lives","Fracture  /  The butterfly effect",width:590) {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    ForEach(notes.indices,id:\.self) { i in
                        VStack(alignment:.leading,spacing:6) {
                            Text(notes[i].0).font(.system(size:14,weight:.semibold)).foregroundStyle(Color.sea)
                            Text(notes[i].1).quiet()
                        }
                    }
                }.padding(.trailing,14)
            }.frame(height:410)
        }
    }
}

private enum Choice: String,CaseIterable {
    case path = "Take a detour", pair = "Introduce two people", book = "Give a book", gift = "Leave a gift", work = "Change occupation"
    case school = "Fund a school", workshop = "Open a workshop", dry = "Cause a drought", bridge = "Bridge the river", charter = "Open education", blank = "No change"
    var symbol: String {
        switch self {
        case .path: return "arrow.triangle.turn.up.right.diamond"
        case .pair: return "person.2"
        case .book: return "book"
        case .gift: return "gift"
        case .work: return "briefcase"
        case .school: return "graduationcap"
        case .workshop: return "building.2"
        case .dry: return "sun.max"
        case .bridge: return "point.topleft.down.to.point.bottomright.curvepath"
        case .charter: return "scroll"
        case .blank: return "equal.circle"
        }
    }
    var needsPerson: Bool { [.path,.pair,.book,.gift,.work].contains(self) }
}
struct InterventionEditor: View {
    let s: Studio
    private let people: [Person]
    @State private var choice: Choice
    @State private var name = ""
    @State private var who: Int
    @State private var second: Int
    @State private var town: Int
    @State private var job: Job = .scholar
    @State private var amount = 1
    @State private var search = ""
    init(s: Studio) {
        self.s = s
        let list = s.world.people.values.filter(\.alive).sorted { ($0.name,$0.id) < ($1.name,$1.id) }
        people = list
        let person = s.editPerson.flatMap { s.world.people[$0] }.flatMap { $0.alive ? $0 : nil } ?? list.first(where: { $0.job != .child && $0.partner == nil }) ?? list.first
        let id = person?.id ?? 0
        _choice = State(initialValue:(s.editPlace != nil && s.editPerson == nil) || person == nil ? .school : .path)
        _who = State(initialValue:id)
        _second = State(initialValue:list.first(where: { $0.id != id })?.id ?? 0)
        _town = State(initialValue:s.editPlace ?? (s.world.plannedRoute(id) == 0 ? 1 : 0))
    }
    private var action: Intervention? {
        switch choice {
        case .path: return .detour(who,town)
        case .pair: return .introduce(who,second)
        case .book: return .book(who)
        case .gift: return .grant(who,amount)
        case .work: return .vocation(who,job)
        case .school: return .school(town)
        case .workshop: return .workshop(town)
        case .dry: return .drought(town)
        case .bridge: return .bridge
        case .charter: return .education
        case .blank: return nil
        }
    }
    private var invalid: String? {
        switch choice {
        case .path where s.world.plannedRoute(who) == town: return "Already going there. Choose another market."
        case .pair where who == second || s.world.people[second] == nil: return "Choose two different residents."
        case .work where (s.world.people[who]?.age(s.world.year+1) ?? 0) < 18: return "This resident will still be under 18."
        case .work where s.world.people[who]?.job == job: return "Already in this occupation."
        case .bridge where s.world.bridge: return "The middle crossing is already open."
        case .charter where s.world.education: return "Open education is already in effect."
        default: return nil
        }
    }
    private func pick(_ label: String, _ index: Binding<Int>) -> some View {
        Picker(label,selection:index) {
            ForEach(people.filter { $0.id == index.wrappedValue || search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { p in
                Text("\(p.name) · \(p.age(s.world.year)) · \(s.world.districts[p.home].name)").tag(p.id)
            }
        }
    }
    @ViewBuilder private var controls: some View {
        if choice.needsPerson {
            TextField("Filter names…",text:$search)
            pick("Resident",$who)
            if choice == .pair { pick("Meet",$second) }
        }
        if [.path,.dry,.school,.workshop].contains(choice) {
            Picker(choice == .path ? "Visit" : "Place",selection:$town) {
                ForEach(s.world.districts) { d in Text(d.name).tag(d.id) }
            }
        }
        if choice == .path, let route = s.world.plannedRoute(who) {
            Text("Expected visit in year \(s.world.year+1) · \(s.world.districts[route].name). Only this year's route changes directly.").quiet()
        } else if choice == .gift {
            Stepper("\(amount) coins",value:$amount,in:1...100)
        } else if choice == .work {
            Picker("Occupation",selection:$job) { ForEach(Job.allCases.filter { $0 != .child },id:\.self) { Text($0.label).tag($0) } }
        } else if choice == .charter {
            Text("Give every child access to lessons. Workers pay an extra coin each year.").quiet()
        } else if choice == .dry {
            Text("Reduce rainfall to 22% of normal for one harvest.").quiet()
        } else if choice == .blank {
            Text("Run the same history twice. Both worlds should match exactly until you intervene.").quiet()
        }
    }
    var body: some View {
        Dialog(s,"Change one thing","Year \(s.world.year)  /  \(s.branch.name)",width:760) {
            HStack(alignment:.top,spacing:23) {
                VStack(alignment:.leading,spacing:4) {
                    ForEach(Choice.allCases,id:\.self) { item in
                        Button { choice = item } label: {
                            HStack {
                                Image(systemName:item.symbol).frame(width:22)
                                Text(item.rawValue)
                                Spacer()
                            }.foregroundStyle(choice == item ? Color.sea : .cream)
                                .padding(.horizontal,9).frame(height:31)
                                .background(choice == item ? Color.sea.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:7))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(item.needsPerson && people.isEmpty)
                    }
                }.frame(width:206)
                Rectangle().fill(Color.hair).frame(width:1)
                VStack(alignment:.leading,spacing:15) {
                    Eyebrow("Intervention  /  Y\(s.world.year+1)",.ember)
                    Text(action?.label(in:s.world) ?? "An identical twin").headline(22).fixedSize(horizontal:false,vertical:true)
                    controls
                    Spacer()
                    if let issue = invalid { Text(issue).font(.caption).foregroundStyle(Color.ember) }
                    DividerLine()
                    TextField("Name your timeline (optional)",text:$name)
                    Text("Compare with \(s.book[s.book.ancestor(s.branch.id,at:s.world.year)].name) at the same date. Both histories are saved.").quiet()
                    Button { s.fork(action,named:String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(30))) }
                    label: { Label("Create parallel timeline",systemImage:"arrow.triangle.branch").frame(maxWidth:.infinity) }
                        .buttonStyle(Tile(tint:.ember,filled:true)).disabled(invalid != nil)
                }.padding(.vertical,4)
            }.frame(height:385)
        }
    }
}

struct BranchRoom: View {
    @ObservedObject var s: Studio
    @State private var del: Int?
    @State private var a: Int = 0
    private var ordered: [Branch] {
        let children = Dictionary(grouping:s.book.branches.dropFirst(),by:{ $0.parent! })
        func visit(_ node: Branch) -> [Branch] {
            [node] + (children[node.id] ?? []).flatMap(visit)
        }
        return visit(s.book[0])
    }
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Eyebrow("Seed \(String(s.book.seed))   /   \(s.book.branches.count) timelines",.sea)
                    Text("The multiverse").headline(34)
                }
                Spacer()
                Picker("Compare against",selection:$a) {
                    ForEach(s.book.branches) { b in Text(b.name).tag(b.id) }
                }.frame(width:290)
                Glyph("xmark","Close") { s.show(.valley) }.keyboardShortcut(.cancelAction)
            }
            Text("Compare advances both to the later date. Return to split opens the last shared census. Each card compares with its parent at the displayed year.").quiet()
            LineageMap(s:s)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:12) {
                    ForEach(ordered) { b in
                        HStack(spacing:0) {
                            Limb(depth:s.book.lineage(b.id).count,selected:s.branch.id == b.id)
                            BranchCard(s:s,b:b,against:a,prune:{del = b.id})
                        }.id("\(b.id)/\(b.head)")
                    }
                }
            }
            if s.book.branches.count == 1 {
                Button("Create the first branch") { s.beginEdit() }.buttonStyle(Tile(tint:.ember,filled:true))
            }
        }.padding(34).onAppear { a = s.control?.id ?? s.branch.parent ?? 0 }
            .alert("Remove this timeline?",isPresented:Binding(get:{del != nil},set:{ if !$0 { del = nil } })) {
                Button("Keep",role:.cancel) {}
                Button("Remove",role:.destructive) { if let id = del { if a == id { a = 0 }; s.prune(id) } }
            } message: { Text("The parent and other timelines will stay intact.") }
    }
    private struct Limb: View {
        let depth: Int
        let selected: Bool
        var body: some View {
            Canvas { ctx,sz in
                let x = sz.width-16, y = sz.height/2
                var p = Path()
                if depth > 0 {
                    p.move(to:CGPoint(x:x-19,y:-7))
                    p.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:x-19,y:y),control2:CGPoint(x:x-17,y:y))
                } else { p.move(to:CGPoint(x:x,y:y)) }
                p.addLine(to:CGPoint(x:sz.width,y:y))
                ctx.stroke(p,with:.color(.mist.opacity(0.4)),lineWidth:1.4)
                ctx.fill(Path(ellipseIn:CGRect(x:x-5,y:y-5,width:10,height:10)),with:.color(selected ? .ember : .sea))
            }.frame(width:32+CGFloat(min(8,depth))*19)
        }
    }
}
private struct BranchCard: View {
    @ObservedObject var s: Studio
    let b: Branch
    let against: Int
    let prune: () -> Void
    @State var stats: Census?
    @State var gap = ""
    @State var label = ""
    var body: some View {
        HStack(spacing:18) {
            VStack(alignment:.leading,spacing:6) {
                Eyebrow(b.parent.map { "From \(s.book[$0].name) · Y\(b.fork)" } ?? "Founding census",.sea)
                Text("\(b.name)   /   Y\(b.head)").headline(21).lineLimit(1)
                Text(label).quiet()
                if !gap.isEmpty { Text(gap).font(.caption).foregroundStyle(Color.ember) }
            }.frame(minWidth:205,maxWidth:.infinity,alignment:.leading)
            if let stats {
                HStack(spacing:10) {
                    SmallStat("Residents","\(stats.population)")
                    SmallStat("Savings","\(stats.wealth)")
                    SmallStat("Ideas","\(stats.technology)")
                }.frame(width:270)
            }
            VStack(alignment:.trailing,spacing:8) {
                HStack {
                    if b.id != 0 && !s.book.branches.contains(where:{$0.parent == b.id}) { Glyph("trash","Remove leaf timeline",.mist,action:prune) }
                    Button("Enter") { s.go(b.id) }.buttonStyle(Tile(tint:.sea,small:true))
                    if b.id != against {
                        Button("Compare") { s.go(b.id,against:against,year:max(b.head,s.book[against].head)) }
                            .buttonStyle(Tile(tint:.ember,small:true))
                    }
                }
                if let p = b.parent {
                    Button("Return to split  ↗") { s.go(b.id,against:p,year:b.fork) }.buttonStyle(.plain).foregroundStyle(Color.mist)
                }
            }
        }.insetCard(b.id == s.branch.id ? .sea : .white)
            .task(id:b.head) {
                let history = s.history, book = s.book, item = b
                let result = await Task.detached(priority:.utility) { () -> (Census,String,String) in
                    let w = history.world(book,item.id,at:item.head)
                    guard let p = item.parent else { return (Census(w),"","The original valley") }
                    let reference = history.world(book,p,at:item.head)
                    let d = Difference(reference,w)
                    return (Census(w),"vs parent · \(d.changed.count) changed · \(d.onlyA.count+d.onlyB.count) exclusive lives",item.action?.label(in:w) ?? "Identical control")
                }.value
                (stats,gap,label) = result
            }
    }
}
