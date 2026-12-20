import SwiftUI

/// A picture of the command graph. Drawing and hovering never restore a world.
struct LineageMap: View {
    @ObservedObject var s: Studio
    @State private var hovered: Int?

    var body: some View {
        let graph = LineageGraph(s.book)
        let target = hovered.flatMap { graph.lookup[$0] } ?? s.branch
        let rowHeight: CGFloat = graph.lanes.count == 1 ? 74 : graph.lanes.count == 2 ? 52 : 41
        let height = rowHeight * CGFloat(min(4, graph.lanes.count))
        VStack(spacing: 0) {
            GeometryReader { proxy in
                let scale = LineageScale(width: proxy.size.width, latest: graph.latest)
                HStack(spacing: 8) {
                    Image(systemName: "point.3.connected.trianglepath.dotted").foregroundStyle(Color.sea)
                    Eyebrow("Lineage", .cream)
                }.padding(.leading, 16).frame(height: 36)
                ForEach(scale.ticks, id: \.self) { year in
                    Text("Y\(year)").font(.caption.monospacedDigit())
                        .foregroundStyle(Color.mist)
                        .position(x: scale.x(year), y: 18)
                }
                Text("YEAR").tracking(1.2).font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.mist).position(x: proxy.size.width-46, y: 18)
            }.frame(height: 36)
            DividerLine()
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(graph.lanes) { lane in
                            LineageStrip(lane: lane, graph: graph, focus: target.id,
                                         hovered: hovered == lane.id, height: rowHeight,
                                         visit: { b in
                                             s.go(b.id, against: b.parent, year: b.parent == nil ? b.head : b.fork)
                                         }, enter: { s.go(lane.id) })
                            .frame(height: rowHeight)
                            .id(lane.id)
                            .onHover { inside in
                                if inside { hovered = lane.id }
                                else if hovered == lane.id { hovered = nil }
                            }
                        }
                    }
                }.scrollDisabled(graph.lanes.count <= 4)
                    .onAppear {
                        if graph.lanes.count > 4 { reader.scrollTo(s.branch.id, anchor: .center) }
                    }
            }.frame(height: height)
            DividerLine()
            HStack(spacing: 7) {
                if let parent = target.parent.flatMap({ graph.lookup[$0] }) {
                    Image(systemName: "diamond.fill").font(.system(size: 8)).foregroundStyle(Color.ember)
                    Text("\(parent.name)   →   \(target.name)").fontWeight(.medium).lineLimit(1)
                    Text("·  Y\(target.fork) shared  ·  Y\(target.fork + 1) \(target.mapAction)")
                        .foregroundStyle(Color.mist).lineLimit(1)
                } else {
                    Image(systemName: "leaf").foregroundStyle(Color.sea)
                    Text("Origin  ·  300 founders in year 0").foregroundStyle(Color.mist)
                }
                Spacer(minLength: 12)
                Text(graph.lanes.count == 1 ? "Fracture time to grow another path." : "Select a name to revisit its split or a year at its tip to enter.")
                    .lineLimit(1).foregroundStyle(Color.mist)
            }.font(.system(size: 12)).padding(.horizontal, 16).frame(height: 40)
        }
        .frame(minWidth: 980, maxWidth: .infinity)
        .background(Color.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.hair))
        .disabled(s.busy)
    }
}

private extension Branch {
    var mapAction: String {
        switch action {
        case .detour: return "detour"
        case .introduce: return "introduction"
        case .book: return "book"
        case .grant: return "gift"
        case .vocation: return "career change"
        case .bridge: return "bridge"
        case .school: return "school"
        case .workshop: return "workshop"
        case .drought: return "drought"
        case .education: return "education charter"
        case nil: return "identical twin"
        }
    }
}

private struct LineageGraph {
    struct Lane: Identifiable {
        let branch: Branch
        let row: Int
        let parentRow: Int
        let hue: Color
        let firstChildYear: Int?
        var id: Int { branch.id }
    }
    let latest: Int
    let active: Int
    let lookup: [Int:Branch]
    let lanes: [Lane]

    init(_ book: Chronicle) {
        active = book.selected
        latest = book.branches.map(\.head).max() ?? 0
        lookup = Dictionary(uniqueKeysWithValues: book.branches.map { ($0.id, $0) })
        let children = Dictionary(grouping: book.branches.dropFirst(), by: { $0.parent! })
        var ordered = [Lane]()
        func append(_ b: Branch, parentRow: Int) {
            let index = ordered.count
            let color: Color
            if b.id == 0 || b.id == book.comparison { color = .sea }
            else if b.id == book.selected { color = .ember }
            else { color = index.isMultiple(of: 2) ? .iris : .mist }
            let firstChild = children[b.id]?.map(\.fork).min()
            ordered.append(Lane(branch: b, row: index, parentRow: parentRow, hue: color, firstChildYear: firstChild))
            // A later fork goes above an earlier sibling to minimize crossings.
            let siblings = (children[b.id] ?? []).sorted {
                $0.fork == $1.fork ? $0.id < $1.id : $0.fork > $1.fork
            }
            for child in siblings { append(child, parentRow: index) }
        }
        append(book[0], parentRow: 0)
        lanes = ordered
    }
}

private struct LineageScale {
    let left: CGFloat = 205
    let width: CGFloat
    let end: Int
    let ticks: [Int]
    init(width: CGFloat, latest: Int) {
        self.width = max(1, width - left - 96)
        let step = [1,2,5,10,20,25].first { latest <= $0 * 8 } ?? 25
        end = max(4 * step, ((latest + step - 1) / step) * step)
        ticks = Array(stride(from: 0, through: end, by: step))
    }
    func x(_ year: Int) -> CGFloat { left + width * CGFloat(year) / CGFloat(end) }
}

/// Only visible rows get a canvas. Each draws the segments that cross it, so
/// even the deepest archive never needs a tall offscreen rendering target.
private struct LineageStrip: View {
    let lane: LineageGraph.Lane
    let graph: LineageGraph
    let focus: Int
    let hovered: Bool
    let height: CGFloat
    let visit: (Branch) -> Void
    let enter: () -> Void

    private var help: String {
        let b = lane.branch
        guard let parent = b.parent.flatMap({ graph.lookup[$0] }) else { return "Enter \(b.name) at year \(b.head)" }
        return "Compare \(b.name) and \(parent.name) from year \(b.fork) before the \(b.mapAction)"
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = LineageScale(width: proxy.size.width, latest: graph.latest)
            let center = height / 2
            let b = lane.branch
            let end = scale.x(b.head)
            ZStack(alignment: .leading) {
                if hovered || lane.id == graph.active {
                    LinearGradient(colors: [lane.hue.opacity(hovered ? 0.14 : 0.08), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                }
                paths(scale)
                Button { visit(b) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: lane.id == graph.active ? "scope" : (b.parent == nil ? "circle.fill" : "diamond.fill"))
                            .font(.system(size: lane.id == graph.active ? 13 : 8))
                            .foregroundStyle(lane.hue).frame(width: 15)
                        Text(b.name).lineLimit(1).font(.system(size: 14, weight: .medium, design: .serif))
                        Spacer(minLength: 2)
                        if b.parent != nil {
                            Text("Y\(b.fork)").font(.caption.monospacedDigit()).foregroundStyle(Color.mist)
                        }
                    }.padding(.leading, 14).frame(width: scale.left-26)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(help).accessibilityLabel(help)
                Button(action: enter) {
                    HStack(spacing: 7) {
                        Circle().fill(lane.hue).frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Color.panel, lineWidth: 1.5))
                            .shadow(color: lane.hue.opacity(0.7), radius: 5)
                        Text("Y\(b.head)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                        Image(systemName: "arrow.up.right").font(.system(size: 9))
                    }.foregroundStyle(lane.hue).frame(width: 82, height: 30, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).position(x: end+37, y: center)
                    .help("Enter \(b.name) at year \(b.head)")
                    .accessibilityLabel("Enter \(b.name) at year \(b.head)")
                // Siblings can share a fork. A menu disambiguates their single
                // marker. Near the tip, the branch labels remain separate.
                let children = graph.lanes.filter { $0.parentRow == lane.row && $0.row != lane.row }
                let groups = Dictionary(grouping: children, by: { $0.branch.fork })
                ForEach(groups.keys.sorted(), id: \.self) { year in
                    if let options = groups[year], let first = options.first,
                       end - scale.x(year) >= 16 {
                        if options.count == 1 {
                            Button { visit(first.branch) } label: {
                                diamond(first.hue)
                            }.buttonStyle(.plain).position(x: scale.x(year), y: center)
                                .help("Compare \(first.branch.name) from year \(year)")
                                .accessibilityLabel("Compare \(first.branch.name) from year \(year)")
                        } else {
                            Menu {
                                ForEach(options) { item in
                                    Button(item.branch.name) { visit(item.branch) }
                                }
                            } label: { diamond(.cream) }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden)
                            .frame(width: 22, height: 22).position(x: scale.x(year), y: center)
                            .help("Choose one of \(options.count) branches at year \(year)")
                        }
                    }
                }
            }
        }
    }

    private func diamond(_ color: Color) -> some View {
        Image(systemName: "diamond.fill").font(.system(size: 10)).foregroundStyle(color)
            .padding(2).background(Color.panel, in: Circle())
            .frame(width: 22, height: 22).contentShape(Rectangle())
    }

    private func paths(_ scale: LineageScale) -> some View {
        Canvas { context, size in
            let mid = height / 2
            for year in scale.ticks {
                let x = scale.x(year)
                var tick = Path()
                tick.move(to: CGPoint(x:x,y:0))
                tick.addLine(to: CGPoint(x:x,y:size.height))
                context.stroke(tick,with:.color(.mist.opacity(0.18)),style:StrokeStyle(lineWidth:0.8,dash:[2,4]))
            }
            // Translate each curve into strip coordinates before clipping.
            for path in graph.lanes where path.parentRow <= lane.row && lane.row <= path.row {
                let y0 = mid + CGFloat(path.parentRow - lane.row) * height
                let y1 = mid + CGFloat(path.row - lane.row) * height
                let x = scale.x(path.branch.fork)
                let end = scale.x(path.branch.head)
                // Finish the bend before a nested split, even for forks
                // separated by a single yearly census.
                let join = path.firstChildYear.map(scale.x) ?? end
                let span = min(54, (join-x) * 0.78)
                var line = Path()
                line.move(to: CGPoint(x:x,y:y0))
                if path.row != 0 {
                    line.addCurve(to: CGPoint(x:x+span,y:y1),
                                  control1: CGPoint(x:x+span*0.68,y:y0),
                                  control2: CGPoint(x:x+span*0.32,y:y1))
                }
                line.addLine(to: CGPoint(x:end,y:y1))
                let lit = path.id == focus
                if lit { context.stroke(line,with:.color(path.hue.opacity(0.11)),lineWidth:8) }
                context.stroke(line,with:.color(path.hue.opacity(lit ? 1 : 0.67)),
                               style:StrokeStyle(lineWidth:lit ? 2.5 : 1.65,lineCap:.round))
            }
            if lane.id == 0 && lane.branch.head != 0 {
                let start = CGRect(x:scale.left-4, y:mid-4, width:8, height:8)
                context.fill(Path(ellipseIn:start),with:.color(.panel))
                context.stroke(Path(ellipseIn:start),with:.color(.sea),lineWidth:1.6)
            }
        }.clipped().allowsHitTesting(false)
    }
}
