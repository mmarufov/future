import SwiftUI

struct Inspector: View {
    @ObservedObject var s: Studio
    @ViewBuilder private var pane: some View {
        switch s.page {
        case .journal: Journal(s:s)
        case .residents: Directory(s:s)
        case .valley: Almanac(s:s)
        case .person(let id): Life(s:s,id:id)
        case .place(let id): Town(s:s,d:s.world.districts[id])
        case .evidence(let id): if s.world.events.indices.contains(id) { Evidence(s:s,e:s.world.events[id]) }
        case .contrast: if let a = s.other, let delta = s.frame.diff { Impact(s:s,a:a,b:s.world,d:delta) }
        }
    }
    private func tab(_ name: String,_ page: Page) -> some View {
        let lit = s.path.first == page
        return Button { s.tab(page) } label: {
            Text(name).font(.system(size:12.5,weight:.semibold))
                .foregroundStyle(lit ? Color.cream : .mist)
                .frame(maxWidth:.infinity).frame(height:43)
                .overlay(alignment:.bottom) { if lit { Rectangle().fill(page == .contrast ? Color.ember : .sea).frame(height:2) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:0) {
                if s.other != nil { tab("Changes",.contrast) }
                tab("History",.journal)
                tab("People",.residents)
                tab("Valley",.valley)
            }.padding(.horizontal,10)
            DividerLine()
            if s.path.count > 1 {
                HStack {
                    Button { s.path.removeLast() } label: { Label("Back",systemImage:"chevron.left") }.buttonStyle(.plain).foregroundStyle(Color.sea)
                    Spacer()
                    if s.other != nil { Eyebrow("B  /  "+s.branch.name,.ember).lineLimit(1) }
                }.padding(.horizontal,17).padding(.top,14)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:16) { pane }
                    .frame(maxWidth:.infinity,alignment:.leading).padding(18)
            }.id(s.page)
        }
    }
}
struct RecordRow: View {
    let s: Studio
    let e: Record
    @State private var over = false
    var body: some View {
        Button { s.open(.evidence(e.id)) } label: {
            HStack(alignment:.top,spacing:11) {
                Image(systemName:e.kind.symbol).foregroundStyle(e.kind.color).frame(width:29,height:29)
                    .background(e.kind.color.opacity(0.09),in:Circle())
                VStack(alignment:.leading,spacing:4) {
                    Text(e.title).font(.system(size:13.5,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                    HStack(spacing:4) {
                        Text("Y\(e.year)").monospacedDigit()
                        if let d = e.district { Text("·  "+s.world.districts[d].name) }
                        if !e.causes.isEmpty { Text(e.causes.count == 1 ? "·  1 link" : "·  \(e.causes.count) links") }
                    }.font(.caption).foregroundStyle(Color.mist)
                }
                Spacer(minLength:2)
                Image(systemName:"chevron.right").font(.caption2).foregroundStyle(over ? Color.sea : .mist.opacity(0.45)).padding(.top,6)
            }.padding(.vertical,7).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }
    }
}
struct Ledger: View {
    let s: Studio
    let records: [Record]
    @State private var count = 48
    var body: some View {
        LazyVStack(alignment:.leading,spacing:3) {
            if records.isEmpty { Text("No matching records at this date.").quiet() }
            ForEach(records.prefix(count)) { e in
                RecordRow(s:s,e:e)
                DividerLine()
            }
            if count < records.count { Button("Older records  ·  \(records.count-count) more") { count += 60 }.buttonStyle(Tile(small:true)) }
        }
    }
}
struct ResidentRow: View {
    let s: Studio
    let p: Person
    var note: String = ""
    var body: some View {
        Button { s.open(.person(p.id)) } label: {
            HStack(spacing:10) {
                Portrait(p:p,size:34)
                VStack(alignment:.leading,spacing:4) {
                    Text(p.name).fontWeight(.medium)
                    Text("\(p.job.label)  ·  \(p.alive ? "Age" : "Died at") \(p.age(s.world.year))").font(.caption).foregroundStyle(Color.mist)
                }
                Spacer(minLength:0)
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(Color.mist) }
                if s.book.bookmarks.contains(p.id) { Image(systemName:"bookmark.fill").font(.caption).foregroundStyle(Color.ember) }
                Image(systemName:"chevron.right").foregroundStyle(Color.mist).font(.caption2)
            }.padding(.vertical,4).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct Residents: View {
    let s: Studio
    let people: [Person]
    @State var limit = 30
    var body: some View {
        LazyVStack(spacing:4) {
            ForEach(people.prefix(limit)) { p in ResidentRow(s:s,p:p) }
            if people.count > limit {
                Button("Show more  ·  \(people.count-limit) remaining") { limit += 60 }.buttonStyle(Tile(small:true))
            }
        }
    }
}

private struct Journal: View {
    @ObservedObject var s: Studio
    @State var category = "Highlights"
    @State var query = ""
    private var records: [Record] {
        let pinned = s.watched
        return s.world.events.reversed().filter { e in
            if !query.isEmpty && !e.title.localizedCaseInsensitiveContains(query) && !e.detail.localizedCaseInsensitiveContains(query) { return false }
            if category == "All" { return true }
            if category == "Following" { return !pinned.isDisjoint(with:e.people) }
            if category == "Highlights" { return [.discovery,.building,.union,.intervention,.policy,.weather].contains(e.kind) }
            return category == e.kind.rawValue.capitalized
        }
    }
    var body: some View {
        HStack {
            Text("The chronicle").headline()
            Spacer()
            Button { s.tab(.valley) } label: { Image(systemName:"chart.xyaxis.line") }.buttonStyle(Tile(small:true)).help("Census and trends")
        }
        if s.other == nil && s.book.branches.count == 1 && s.world.year <= 20 {
            Casebook(s:s)
        }
        if let e = s.world.events.last(where: { $0.kind == .intervention }) {
            VStack(alignment:.leading,spacing:3) {
                Eyebrow("Last intervention",.ember)
                RecordRow(s:s,e:e)
            }.insetCard(.ember)
        }
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Picker("",selection:$category) {
                    ForEach(["Highlights","All","Following"] + Kind.allCases.filter { ![.policy,.travel].contains($0) }.map { $0.rawValue.capitalized },id:\.self) { Text($0).tag($0) }
                }.labelsHidden().frame(maxWidth:.infinity,alignment:.leading)
                Text("\(s.world.events.count) records").font(.caption).foregroundStyle(Color.mist)
            }
            TextField("Search this filter",text:$query).textFieldStyle(.roundedBorder)
        }
        Ledger(s:s,records:records)
    }
}

struct Casebook: View {
    let s: Studio
    static let report = Bundle.main.url(forResource:"Morning",withExtension:"json").flatMap { try? HuntReport.load($0) }
    var body: some View {
        if let r = Self.report, let lead = r.results.first(where:{$0.id + 1 == 710}) {
            VStack(alignment:.leading,spacing:9) {
                HStack { Wings().frame(width:19,height:17); Eyebrow("Seed 731  /  Hunter #710",.ember) }
                Text(lead.title).headline(19)
                Text("One detour. By year \(r.end), \(lead.births) people had been born in one history alone. Open both in a new archive.").quiet()
                Button {
                    s.replay(r.seed,r.prefix,r.fork,lead.action,r.end)
                } label: { Label("Explore this split",systemImage:"arrow.up.right").frame(maxWidth:.infinity) }
                    .buttonStyle(Tile(tint:.ember,small:true)).disabled(s.busy)
            }.insetCard(.ember)
        }
    }
}

private struct Directory: View {
    @ObservedObject var s: Studio
    @State var query = ""
    @State var filter = "Living"
    @State var sort = "Name"
    private var listed: [Person] {
        let watched = s.watched
        var items = s.world.people.values.filter { p in
            if filter == "Living" && !p.alive { return false }
            if filter == "Following" && !watched.contains(p.id) { return false }
            if filter == "Departed" && p.alive { return false }
            return query.isEmpty || "\(p.name) \(p.job.label) \(s.world.districts[p.home].name)".localizedCaseInsensitiveContains(query)
        }
        items.sort {
            switch sort {
            case "Network": return ($0.friends.count,$0.id) > ($1.friends.count,$1.id)
            case "Knowledge": return ($0.knowledge.count,$0.id) > ($1.knowledge.count,$1.id)
            case "Savings": return ($0.wealth,$0.id) > ($1.wealth,$1.id)
            case "Age": return ($0.age(s.world.year),$0.id) > ($1.age(s.world.year),$1.id)
            default: return ($0.name,$0.id) < ($1.name,$1.id)
            }
        }
        return items
    }
    var body: some View {
        let items = listed
        HStack {
            Text("People").headline()
            Spacer()
            Glyph("shuffle","Meet someone from this list",.sea) { if let p = items.randomElement() { s.open(.person(p.id),focus:true) } }.disabled(items.isEmpty)
        }
        TextField("Name, job or town",text:$query)
        HStack {
            Picker("Show",selection:$filter) {
                ForEach(["Living","Departed","Following","All"],id:\.self) { Text($0) }
            }
            Picker("Order",selection:$sort) {
                ForEach(["Name","Age","Network","Knowledge","Savings"],id:\.self) { Text($0) }
            }
        }.labelsHidden()
        Eyebrow("\(items.count) people")
        if items.isEmpty { Text("Try another name or bookmark someone in their profile.").quiet() }
        Residents(s:s,people:items)
    }
}

struct Trends: View {
    @ObservedObject var s: Studio
    @State private var field = 0
    let fields: [KeyPath<Census,Int>] = [\.population,\.wealth,\.technology,\.food]
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            Picker("Metric",selection:$field) {
                Text("People").tag(0); Text("Savings").tag(1); Text("Ideas").tag(2); Text("Grain").tag(3)
            }.pickerStyle(.segmented).labelsHidden()
            Sparkline(series:s.frame.series,other:s.frame.otherSeries,field:fields[field])
            HStack {
                Text("Y0  ·  \(s.frame.series.first?[keyPath:fields[field]] ?? 0)")
                Spacer()
                Text("Y\(s.world.year)")
                if let a = s.frame.otherSeries.last { Text("A  \(a[keyPath:fields[field]])").foregroundStyle(Color.sea) }
                Text("\(s.other == nil ? "" : "B  ")\(s.frame.series.last?[keyPath:fields[field]] ?? 0)").foregroundStyle(s.other == nil ? Color.sea : .ember)
            }.font(.caption.monospacedDigit()).foregroundStyle(Color.mist)
        }.insetCard()
    }
}
private struct Almanac: View {
    @ObservedObject var s: Studio
    var body: some View {
        let w = s.world
        Text("The valley").headline()
        HStack {
            SmallStat("People","\(w.population)")
            SmallStat("Savings","\(w.wealth)")
            SmallStat("Ideas","\(w.discoveries.count) / 12")
        }
        Trends(s:s)
        Eyebrow("Towns  /  population")
        ForEach(w.districts) { d in
            let total = w.people.values.filter { $0.alive && $0.home == d.id }.count
            Button { s.open(.place(d.id),focus:true) } label: {
                HStack {
                    Text(d.name).frame(width:75,alignment:.leading)
                    ProgressView(value:min(1,Double(total)/Double(max(1,d.housing)))).tint(total > d.housing ? Color.ember : .sea)
                    Text("\(total) / \(d.housing)").monospacedDigit().font(.caption)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        Text("Residents / beds. Amber indicates crowding.").quiet()
        Eyebrow("Public works")
        Text("Central bridge \(w.bridge ? "open" : "absent")  ·  \(w.education ? "Open education" : "Local education")").quiet()
        Eyebrow("Grain  /  Y\(w.year)")
        Text("Harvest \(w.harvest)  ·  Used \(w.consumed)  ·  Lost \(w.loss)  ·  Stored \(w.stock)  ·  Shortfall \(w.foodShortfall)").quiet()
        Eyebrow("Knowledge  /  living holders")
        ForEach(World.techNames.indices,id:\.self) { t in
            if let event = w.discoveries[t] {
                let n = w.people.values.filter { $0.alive && $0.knowledge.contains(t) }.count
                Button { s.open(.evidence(event)) } label: {
                    HStack { Text(World.techNames[t]); Spacer(); Text(n == 0 ? "Lost" : "\(n) people").foregroundStyle(n == 0 ? Color.ember : .sea); Image(systemName:"chevron.right").font(.caption2) }
                }.buttonStyle(.plain)
            } else { Text(World.techNames[t]+"  ·  Undiscovered").quiet() }
        }
    }
}
private struct Town: View {
    let s: Studio
    let d: District
    @State private var group = 0
    var body: some View {
        let people = s.world.people.values.filter { $0.alive && $0.home == d.id }.sorted { ($0.name,$0.id) < ($1.name,$1.id) }
        HStack {
            Text(d.name).headline(27)
            Spacer()
            Glyph("viewfinder","Frame town") { s.camera.focus(d.id) }
        }
        HStack {
            SmallStat("Residents","\(people.count)")
            SmallStat("Beds","\(d.housing)")
            SmallStat("Treasury","\(d.treasury)")
        }
        if let alt = s.other?.districts[d.id], let diff = s.frame.diff {
            Text("A  ·  \(diff.residentsA[d.id]) residents, \(alt.housing) beds, \(alt.schools) schools and \(alt.workshops) workshops.").quiet()
        }
        VStack(alignment:.leading,spacing:9) {
            Label("\(d.schools) schools  ·  \(d.workshops) workshops",systemImage:"building.columns")
            Label("\(d.forest) woodland  ·  \(d.fertility) fertility",systemImage:"tree")
            Label("\(d.harvest) harvested  ·  \(d.food) stored",systemImage:"leaf")
            Label("Grain price \(d.price)  ·  \(d.shortage) shortfall",systemImage:"basket")
        }.insetCard(.sea)
        Button { s.beginEdit(nil,d.id) } label: { Label("Change this town",systemImage:"arrow.triangle.branch") }.buttonStyle(Tile(tint:.ember))
        Picker("",selection:$group) { Text("Public record").tag(0); Text("Residents").tag(1) }.labelsHidden().pickerStyle(.segmented)
        if group == 0 {
            Ledger(s:s,records:s.world.events.reversed().filter { $0.district == d.id && [.building,.weather,.trade,.intervention,.discovery,.policy].contains($0.kind) })
        } else { Residents(s:s,people:people) }
    }
}
