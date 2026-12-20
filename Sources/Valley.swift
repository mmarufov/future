import SwiftUI
import Combine

struct Playfield: View {
    @ObservedObject var s: Studio
    private let clock = Timer.publish(every: 1/30, on: .main, in: .common).autoconnect()
    var body: some View {
        ZStack {
            Color.ink.ignoresSafeArea()
            if s.room == .lab {
                HunterView(world:s.world, prefix:s.book.commands(s.book.selected,through:s.book.cursor), replay:s.replay, close:{ s.show(.valley) })
            } else if case .threads(let id) = s.room {
                Threads(s:s,selected:id)
            } else if case .diary(let id) = s.room {
                LifeLines(s:s,id:id)
            } else if s.room == .branches {
                BranchRoom(s:s)
            } else {
                VStack(spacing:0) {
                    Banner(s:s)
                    DividerLine()
                    HStack(spacing:0) {
                        ZStack {
                            HStack(spacing:1) {
                                if let a = s.other { Diorama(s:s,w:a,left:true) }
                                Diorama(s:s,w:s.world,left:false)
                            }
                            MapTools(s:s)
                            if !s.notice.isEmpty {
                                Text(s.notice).font(.system(size:13,weight:.medium)).padding(.horizontal,16).padding(.vertical,10).glass()
                                    .frame(maxHeight:.infinity,alignment:.top).padding(.top,66).allowsHitTesting(false)
                            }
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                        if !s.wide {
                            Rectangle().fill(Color.hair).frame(width:1)
                            Inspector(s:s).frame(width:332).background(Color.panel)
                        }
                    }
                    DividerLine()
                    Transport(s:s)
                }
                .disabled(s.room != .valley).allowsHitTesting(s.room == .valley)
                if s.room != .valley {
                    Color.black.opacity(0.54).onTapGesture { s.show(.valley) }
                    switch s.room {
                    case .editor: InterventionEditor(s:s)
                    case .help: Guide(s:s)
                    case .archive: ShelfView(s:s)
                    case .create: Genesis(s:s)
                    default: EmptyView()
                    }
                }
            }
        }
        .frame(minWidth:1060,minHeight:690)
        .preferredColorScheme(.dark).tint(.sea).foregroundStyle(Color.cream)
        .onReceive(clock) { s.tick($0) }
        .alert("Archive", isPresented:Binding(get:{s.errorText != nil},set:{ if !$0 { s.errorText = nil } })) {
            Button("OK") { s.errorText = nil }
        } message: { Text(s.errorText ?? "") }
    }
}
private struct Banner: View {
    @ObservedObject var s: Studio
    var body: some View {
        HStack(spacing:10) {
            Wings().frame(width:34,height:31)
            Text("FRACTURE").tracking(3).font(.system(size:16,weight:.bold,design:.serif))
            Rectangle().fill(Color.hair).frame(width:1,height:28).padding(.horizontal,9)
            Menu {
                ForEach(s.book.branches) { b in
                    Button("\(b.name)   ·   Y\(b.head)") { s.go(b.id) }
                }
                Divider()
                Button("New civilization…") { s.show(.create) }
                Button("Saved worlds…") { s.show(.archive) }
                Button("Export archive…") { s.exportFile() }
                Button("Import archive…") { s.importFile() }
            } label: {
                HStack(spacing:8) {
                    Circle().fill(s.other == nil ? Color.sea : .ember).frame(width:7,height:7)
                    Text(s.branch.name).fontWeight(.semibold).lineLimit(1)
                    Image(systemName:"chevron.down").font(.caption)
                }
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(maxWidth:156,alignment:.leading)
            Spacer()
            Button { s.show(.branches) } label: { Label("Timelines  \(s.book.branches.count)",systemImage:"point.3.connected.trianglepath.dotted") }.buttonStyle(Tile())
            if let c = s.control {
                Button { s.go(s.branch.id,year:s.book.cursor) } label: { Label("End comparison",systemImage:"rectangle.split.2x1") }
                    .buttonStyle(Tile(tint:.sea)).help("Close \(c.name)")
            } else {
                Button {
                    if let parent = s.branch.parent { s.go(s.branch.id,against:parent,year:s.book.cursor) }
                    else if let b = s.book.branches.last, b.id != 0 { s.go(b.id,against:0,year:s.book.cursor) }
                    else { s.beginEdit() }
                } label: { Label("Compare",systemImage:"rectangle.split.2x1") }.buttonStyle(Tile())
            }
            Button { s.show(.lab) } label: { Label("Butterfly Hunter", systemImage:"scope") }.buttonStyle(Tile(tint:.sea))
            Glyph("books.vertical","Saved worlds") { s.show(.archive) }
            Glyph("questionmark.circle","Field guide") { s.show(.help) }
        }.padding(.horizontal,20).frame(height:62).disabled(s.busy && !s.running)
    }
}
struct Diorama: View {
    @ObservedObject var s: Studio
    let w: World
    let left: Bool
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let twin = s.other != nil
            let marked = s.exclusive ? Set((left ? s.frame.diff?.onlyA : s.frame.diff?.onlyB) ?? []) : Set<Int>()
            let tint: Color = left || !twin ? .sea : .ember
            ZStack {
                Atlas(world: w,camera:$s.camera,person:s.person,district:s.place,night:s.night,season:s.season,exclusive:marked,
                      onPerson:{ i in s.open(.person(i)) },onDistrict:{ i in s.open(.place(i)) })
                LinearGradient(colors:[.black.opacity(0.22),.clear,.clear,.clear,.black.opacity(0.26)],startPoint:.top,endPoint:.bottom)
                    .allowsHitTesting(false)
                if s.labels {
                    ForEach(w.districts) { d in
                        let point = s.camera.project(d.id,size:size)
                        let n = w.people.values.filter { $0.alive && $0.home == d.id }.count
                        let diff = s.frame.diff.map { $0.residentsB[d.id] - $0.residentsA[d.id] } ?? 0
                        if point.x > 34 && point.x < size.width-34 && point.y > 76 && point.y < size.height-45 {
                            Button { s.open(.place(d.id),focus:true) } label: {
                                HStack(spacing:5) {
                                    if !twin || size.width > 414 || s.place == d.id {
                                        Text(d.name).font(.system(size:11.5,weight:.semibold))
                                    }
                                    Text("\(n)").monospacedDigit().font(.system(size:11,weight:.medium)).foregroundStyle(tint)
                                    if !left && diff != 0 { Text(String(format:"%+d",diff)).font(.caption2).foregroundStyle(Color.ember) }
                                }.padding(.horizontal,9).padding(.vertical,5)
                                    .background(Color.ink.opacity(0.81),in:Capsule())
                                    .overlay(Capsule().stroke(s.place == d.id ? tint : .white.opacity(0.23)))
                                    .shadow(radius:5)
                            }.buttonStyle(.plain).help("\(d.name) · \(n) residents").position(x:point.x,y:max(66,point.y-26))
                        }
                    }
                }
                VStack {
                    HStack {
                        HStack(spacing:10) {
                            if twin {
                                Text(left ? "A" : "B").fontWeight(.bold).foregroundStyle(Color.ink)
                                    .frame(width:21,height:21).background(tint,in:Circle())
                            }
                            Text(left ? s.control?.name ?? "" : (twin ? s.branch.name : "The Valley"))
                                .font(.system(size:14,weight:.medium,design:.serif)).lineLimit(1)
                            Rectangle().fill(Color.hair).frame(width:1,height:14)
                            Label("\(w.population)",systemImage:"person.2.fill").foregroundStyle(tint).monospacedDigit()
                        }.padding(.horizontal,13).padding(.vertical,9).glass(10)
                        Spacer()
                    }
                    Spacer()
                }.padding(17).allowsHitTesting(false)
            }
        }.clipped()
    }
}
private struct MapTools: View {
    @ObservedObject var s: Studio
    var body: some View {
        VStack {
            HStack {
                Spacer()
                if s.other != nil {
                    Button { s.exclusive.toggle() } label: {
                        Label(s.exclusive ? "Exclusive births" : "Births",systemImage:"sparkle.magnifyingglass")
                    }.buttonStyle(Tile(tint:.ember,filled:s.exclusive,small:true)).padding(4).glass()
                        .help("Ring living people born in only one history")
                }
                Glyph(s.wide ? "sidebar.right" : "arrow.up.left.and.arrow.down.right",s.wide ? "Show inspector" : "Expand landscape") { s.wide.toggle() }.padding(4).glass()
            }
            Spacer()
            HStack(alignment:.bottom) {
                HStack(spacing:4) {
                    Glyph(s.night ? "moon.stars.fill" : "sun.max.fill","Switch lighting",s.night ? .iris : .ember) { s.night.toggle() }
                    Menu {
                        ForEach(0..<4,id:\.self) { i in
                            Button(["Spring","Summer","Autumn","Winter"][i]) { s.season = i; s.autoSeason = false }
                        }
                        Button("Cycle every two years") { s.autoSeason = true; s.season = (s.world.year / 2) % 4 }
                    } label: { Text((s.autoSeason ? "↻ " : "")+["Spring","Summer","Autumn","Winter"][s.season]) }
                        .menuStyle(.borderlessButton).frame(width:88)
                    Glyph("tag","Town labels",s.labels ? .sea : .mist) { s.labels.toggle() }
                    Glyph(s.sound ? "speaker.wave.2" : "speaker.slash","Sound feedback") { s.sound.toggle(); s.chime() }
                }.padding(5).glass()
                Spacer()
                HStack(spacing:4) {
                    Glyph("rotate.left","Rotate left") { s.camera.rotate(-0.24) }
                    Glyph("rotate.right","Rotate right") { s.camera.rotate(0.24) }
                    Glyph("minus","Zoom out") { s.camera.zoom(0.76) }
                    Glyph("plus","Zoom in") { s.camera.zoom(1.32) }
                    Glyph("viewfinder","Reset camera") { s.camera = AtlasCamera() }
                }.padding(5).glass()
            }
        }.padding(16)
    }
}
struct Transport: View {
    @ObservedObject var s: Studio
    private var year: Int { s.progress ?? s.book.cursor }
    var body: some View {
        HStack(spacing:14) {
            VStack(alignment:.leading,spacing:1) {
                Eyebrow(s.running ? "Running" : (s.busy ? "Seeking" : "Paused"),.sea)
                Text("Year \(year)").headline(24).monospacedDigit()
            }.frame(width:109,alignment:.leading)
            HStack(spacing:10) {
                Button { s.seek(year-1) } label: { Image(systemName:"backward.end.fill") }.buttonStyle(.plain).help("Previous year").disabled(year == 0)
                Button {
                    if year == horizon { s.seek(0) } else { s.running.toggle() }
                } label: {
                    Image(systemName:year == horizon ? "arrow.counterclockwise" : s.running ? "pause.fill" : "play.fill")
                        .font(.system(size:15,weight:.bold)).foregroundStyle(Color.ink)
                        .frame(width:42,height:42).background(Color.sea,in:Circle())
                }.keyboardShortcut(.space,modifiers:[]).buttonStyle(.plain).help("Play or pause · Space")
                Button { s.seek(year+1) } label: { Image(systemName:"forward.end.fill") }.buttonStyle(.plain).help("Next year").disabled(year == horizon)
            }
            Button(["½×","1×","4×","12×"][s.pace]) { s.pace = (s.pace+1)%4 }.buttonStyle(Tile(small:true)).frame(width:52).help("Cycle playback speed")
            TimeRail(s:s).padding(.horizontal,6)
            Glyph("forward.frame","Return to latest census") { s.seek(s.branch.head) }
            Button { s.beginEdit() } label: { Label("Fracture time",systemImage:"arrow.triangle.branch") }
                .buttonStyle(Tile(tint:.ember,filled:true)).keyboardShortcut("f",modifiers:[.command]).disabled(year == horizon || (s.busy && !s.running))
        }.padding(.horizontal,22).frame(height:84)
    }
}
private struct TimeRail: View {
    @ObservedObject var s: Studio
    @State private var drag: Int?
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let end = horizon
            let y = min(end,drag ?? s.progress ?? s.world.year)
            let x = w * CGFloat(y)/CGFloat(end)
            ZStack(alignment:.topLeading) {
                Rectangle().fill(Color.hair).frame(height:3).offset(y:17)
                Rectangle().fill(Color.mist.opacity(0.42)).frame(width:w*CGFloat(s.branch.head)/CGFloat(end),height:3).offset(y:17)
                Rectangle().fill(Color.sea).frame(width:x,height:3).offset(y:17)
                ForEach(0...10,id:\.self) { i in
                    let dx = w*CGFloat(i)/10
                    Rectangle().fill(Color.mist.opacity(0.5)).frame(width:1,height:i%2 == 0 ? 9:4).position(x:dx,y:25)
                    if i%2 == 0 {
                        Text("\(i*end/10)").font(.caption2.monospacedDigit()).foregroundStyle(Color.mist).position(x:dx,y:40)
                    }
                }
                ForEach(s.book.lineage(s.branch.id)) { b in
                    Image(systemName:"diamond.fill").font(.caption2).foregroundStyle(Color.ember).position(x:w*CGFloat(b.fork+1)/CGFloat(end),y:10)
                }
                Circle().fill(Color.sea).frame(width:12,height:12).overlay(Circle().stroke(Color.ink,lineWidth:2)).position(x:x,y:18)
                if drag != nil {
                    Text("Y\(y)").padding(4).glass(5).position(x:x,y:-5)
                }
            }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged { v in
                if drag == nil { s.running = false }
                let pick = min(end,max(0,Int((v.location.x/max(1,w)*CGFloat(end)).rounded())))
                if drag != pick { drag = pick; s.seek(pick) }
            }.onEnded { v in
                // The last drag update may be coalesced by AppKit. The release
                // position, including a fast click, is the requested census.
                let final = min(end,max(0,Int((v.location.x/max(1,w)*CGFloat(end)).rounded())))
                drag = nil
                s.seek(final)
            })
        }.frame(height:46).help("Drag to rewind or simulate ahead. Gold diamonds mark interventions.")
    }
}
