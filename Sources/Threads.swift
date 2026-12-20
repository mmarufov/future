import SwiftUI

/// Records are appended in dependency order, even within one year. Walk in each
/// direction once. At a shortcut keep the longer route, so that the intervening
/// recorded decisions stay visible. No path is inferred from time or proximity.
struct ThreadRoute {
    let focus: Int
    let inputs: [Int]
    let outputs: [Int]
    let earlier: Int
    let later: Int
    let path: [Int]
    let fromChange: [Int]

    init(records: [Record], focus: Int) {
        precondition(records.indices.contains(focus))
        self.focus = focus
        inputs = records[focus].causes.sorted()
        var links = [Int](repeating: -1, count: records.count)
        var depth = [Int](repeating: -1, count: records.count)
        depth[focus] = 0
        var first = focus, last = focus
        var change: Int?
        var before = 0, after = 0
        var children = [Int]()
        for i in stride(from: focus, through: 0, by: -1) where depth[i] >= 0 {
            first = i
            if i != focus { before += 1 }
            if change == nil && records[i].kind == .intervention { change = i }
            for parent in records[i].causes where depth[parent] < depth[i] + 1 {
                links[parent] = i
                depth[parent] = depth[i] + 1
            }
        }
        for i in (focus + 1)..<records.count {
            // Do not let a sibling with a shared ancestor into the future of the focus.
            for p in records[i].causes where p >= focus && depth[p] >= 0 {
                if p == focus { children.append(i) }
                if depth[p] + 1 > depth[i] {
                    links[i] = p
                    depth[i] = depth[p] + 1
                }
            }
            if depth[i] > 0 { last = i; after += 1 }
        }
        func walk(_ start: Int) -> [Int] {
            var result = [Int](), i = start
            while i != focus { result.append(i); i = links[i] }
            return result
        }
        let tail = [focus] + walk(last).reversed()
        path = walk(first) + tail
        fromChange = change.map { walk($0) + tail } ?? []
        earlier = before
        later = after
        outputs = children
    }
}

struct Threads: View {
    let s: Studio
    let selected: Int
    @State private var route: ThreadRoute?
    @State private var back: [Int] = []
    @State private var forward: [Int] = []
    @State private var leftPage = 0
    @State private var rightPage = 0
    @State private var anchored = false

    init(s: Studio, selected: Int) {
        self.s = s
        self.selected = selected
        let events = s.world.events
        _route = State(initialValue: events.indices.contains(selected) ? ThreadRoute(records: events, focus: selected) : nil)
    }

    private func inspect(_ id: Int, remember: Bool = true) {
        guard let old = route?.focus, old != id, s.world.events.indices.contains(id) else { return }
        if remember {
            back.append(old)
            forward = []
        }
        let next = ThreadRoute(records: s.world.events, focus: id)
        leftPage = 0
        rightPage = 0
        if next.fromChange.isEmpty { anchored = false }
        route = next
    }

    private func open(_ page: Page, locate: Bool = false) {
        s.show(.valley)
        s.open(page, focus: locate)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Wings().frame(width: 31, height: 29)
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow("\(s.branch.name)   /   Through year \(s.world.year)", .sea).lineLimit(1)
                    Text("Threads of history").headline(28)
                }
                Spacer()
                Glyph("chevron.left", "Previous focus") {
                    if let previous = back.popLast(), let current = route?.focus {
                        forward.append(current)
                        inspect(previous, remember: false)
                    }
                }.disabled(back.isEmpty)
                Glyph("chevron.right", "Next focus") {
                    if let next = forward.popLast(), let current = route?.focus {
                        back.append(current)
                        inspect(next, remember: false)
                    }
                }.disabled(forward.isEmpty)
                Button("Starting record") { inspect(selected) }
                    .buttonStyle(Tile(tint: .sea, small: true)).disabled(route?.focus == selected || route == nil)
                Divider().frame(height: 21).padding(.horizontal, 6)
                Glyph("xmark", "Return to the valley") { s.show(.valley) }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 25).frame(height: 80)
            DividerLine()
            if let r = route, s.world.events.indices.contains(r.focus) {
                let path = anchored && !r.fromChange.isEmpty ? r.fromChange : r.path
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        ThreadField(records: s.world.events, route: r, path: path,
                                    leftPage: $leftPage, rightPage: $rightPage, inspect: { inspect($0) })
                        DividerLine()
                        ThreadStrip(records: s.world.events, path: path, focus: r.focus,
                                    canAnchor: !r.fromChange.isEmpty && r.path != r.fromChange,
                                    anchored: $anchored, inspect: { inspect($0) })
                    }.frame(maxWidth: .infinity)
                    Rectangle().fill(Color.hair).frame(width: 1)
                    details(r).frame(width: 294)
                }
            } else {
                Spacer()
                Text("This record is outside the current census.").quiet()
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ink)
        .foregroundStyle(Color.cream)
    }

    private func details(_ r: ThreadRoute) -> some View {
        let event = s.world.events[r.focus]
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Eyebrow("Record " + String(event.id), event.kind.color)
                    Spacer()
                    Text("Y\(event.year)").font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.mist)
                }
                Text(event.title).headline(24).fixedSize(horizontal: false, vertical: true)
                Text(event.detail).font(.system(size: 14)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                if let district = event.district {
                    Button { open(.place(district), locate: true) } label: {
                        Label(s.world.districts[district].name, systemImage: "mappin.and.ellipse")
                    }.buttonStyle(.plain).foregroundStyle(Color.sea)
                }
                HStack(spacing: 8) {
                    Button {
                        open(.evidence(event.id))
                    } label: { Label("Open record", systemImage: "arrow.up.right") }
                        .buttonStyle(Tile(tint: .sea, filled: true, small: true))
                    Button("Visit year \(event.year)") {
                        open(.evidence(event.id))
                        s.seek(event.year)
                    }.buttonStyle(Tile(small: true))
                }
                if !event.people.isEmpty {
                    DividerLine()
                    Eyebrow("People in this record")
                    ForEach(Array(Set(event.people)).sorted(), id: \.self) { personID in
                        if let person = s.world.people[personID] {
                            Button { open(.person(person.id), locate: true) } label: {
                                HStack(spacing: 9) {
                                    Portrait(p: person, size: 29)
                                    Text(person.name).fontWeight(.medium)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.sea)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                DividerLine()
                Eyebrow("All linked records")
                HStack {
                    SmallStat("Upstream", "\(r.earlier)", .sea)
                    SmallStat("Downstream", "\(r.later)", .ember)
                }
                Text("Arrows show recorded inputs. A link alone cannot prove necessity. Open the record for available rerun tests.").quiet()
                Text("Counts include indirect links and events within the same year.").quiet()
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Color.panel).id(r.focus)
    }
}

private struct ThreadField: View {
    let records: [Record]
    let route: ThreadRoute
    let path: [Int]
    @Binding var leftPage: Int
    @Binding var rightPage: Int
    let inspect: (Int) -> Void
    @State private var hover: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var record: Record { records[route.focus] }
    private var previous: Int? { path.last { $0 < route.focus } }
    private var next: Int? { path.first { $0 > route.focus } }

    private func page(_ ids: [Int], _ index: Int, _ limit: Int) -> [Int] {
        let offset = min(index, max(0, ids.count - 1) / limit) * limit
        return Array(ids.dropFirst(offset).prefix(limit))
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let limit = max(2, min(7, Int((size.height - 102) / 78)))
            let left = page(route.inputs, leftPage, limit)
            let right = page(route.outputs, rightPage, limit)
            let cardWidth = min(248, (size.width - 340) / 2)
            let center = CGPoint(x: size.width / 2, y: size.height / 2 - 15)
            ZStack(alignment: .topLeading) {
                ThreadPaper(color: record.kind.color)
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduced || (left.isEmpty && right.isEmpty))) { time in
                    Canvas { context, _ in
                        let t = reduced ? 0 : time.date.timeIntervalSinceReferenceDate
                        for (i, id) in left.enumerated() {
                            let y = self.y(i, left.count, size)
                            let source = CGPoint(x: 22 + cardWidth, y: y)
                            let dest = CGPoint(x: center.x - 58, y: center.y)
                            edge(&context, source, dest, color: .sea, onPath: previous == id, id: id, time: t)
                        }
                        for (i, id) in right.enumerated() {
                            let y = self.y(i, right.count, size)
                            let source = CGPoint(x: center.x + 58, y: center.y)
                            let dest = CGPoint(x: size.width - cardWidth - 22, y: y)
                            edge(&context, source, dest, color: .ember, onPath: next == id, id: id, time: t)
                        }
                    }
                }.allowsHitTesting(false)
                column(isPast: true, items: left, width: cardWidth, limit: limit, size: size)
                column(isPast: false, items: right, width: cardWidth, limit: limit, size: size)
                centerMark(record).position(center)
                VStack(spacing: 7) {
                    Eyebrow(record.kind.rawValue, record.kind.color)
                    Text(record.title).headline(18).multilineTextAlignment(.center)
                        .lineLimit(3).minimumScaleFactor(0.8)
                }.frame(width: min(240, size.width - 2 * cardWidth - 98), height: 96)
                    .position(x: center.x, y: center.y + 118)
                Eyebrow("Select a record to follow its links", .mist)
                    .position(x: center.x, y: size.height - 19)
            }.frame(width: size.width, height: size.height)
                .onChange(of: limit, initial: true) { _, _ in followPath(limit) }
                .onChange(of: path) { _, _ in followPath(limit) }
                .onChange(of: route.focus) { _, _ in hover = nil; followPath(limit) }
        }
    }

    private func followPath(_ limit: Int) {
        leftPage = (previous.flatMap { route.inputs.firstIndex(of: $0) } ?? 0) / limit
        rightPage = (next.flatMap { route.outputs.firstIndex(of: $0) } ?? 0) / limit
    }

    private func y(_ i: Int, _ count: Int, _ size: CGSize) -> CGFloat {
        let step = min(106, (size.height - 96) / CGFloat(max(count, 1)))
        return size.height / 2 + 5 + (CGFloat(i) - CGFloat(count - 1) / 2) * step
    }

    @ViewBuilder private func column(isPast: Bool, items: [Int], width: CGFloat, limit: Int, size: CGSize) -> some View {
        let ids = isPast ? route.inputs : route.outputs
        let selectedPage = isPast ? $leftPage : $rightPage
        let title = isPast ? "Inputs" : "Used by"
        let accent: Color = isPast ? .sea : .ember
        let x = isPast ? 22 + width / 2 : size.width - 22 - width / 2
        HStack(spacing: 7) {
            Eyebrow("\(title)  /  \(ids.count)", accent)
            Spacer()
            if ids.count > limit {
                let maxPage = (ids.count - 1) / limit
                Text("\(selectedPage.wrappedValue + 1)/\(maxPage + 1)").font(.caption2.monospacedDigit()).foregroundStyle(Color.mist)
                Glyph("chevron.left", "Previous \(title.lowercased())", accent) {
                    selectedPage.wrappedValue = max(0, selectedPage.wrappedValue - 1)
                }.disabled(selectedPage.wrappedValue == 0)
                Glyph("chevron.right", "Next \(title.lowercased())", accent) {
                    selectedPage.wrappedValue = min(maxPage, selectedPage.wrappedValue + 1)
                }.disabled(selectedPage.wrappedValue >= maxPage)
            }
        }.frame(width: width).position(x: x, y: 30)
        if items.isEmpty {
            let neighbor = nearby(isPast)
            VStack(spacing: 12) {
                Image(systemName: isPast ? "circle.dotted" : "circle.dashed").font(.title2)
                Text(isPast ? "No recorded inputs" : "No later links yet").fontWeight(.medium)
                if let other = neighbor {
                    Button { inspect(other.id) } label: {
                        VStack(spacing: 6) {
                            Text(isPast ? "Earlier context" : "Later context").font(.caption).foregroundStyle(Color.mist)
                            Text(other.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.cream)
                            Text("No recorded link").font(.caption2)
                        }.frame(maxWidth: .infinity).padding(11)
                            .background(Color.panel.opacity(0.8), in: RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.plain).help("A nearby record sharing a person, or a district when no people are listed")
                }
            }.foregroundStyle(Color.mist).multilineTextAlignment(.center).frame(width: width)
                .position(x: x, y: size.height / 2)
        } else {
            ForEach(Array(items.enumerated()), id: \.element) { i, id in
                let e = records[id]
                let picked = id == hover
                let marked = id == (isPast ? previous : next)
                Button { inspect(id) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: e.kind.symbol)
                            Text("Y\(e.year)  ·  \(e.kind.rawValue.capitalized)").lineLimit(1)
                            Spacer()
                            if marked { Image(systemName: "point.3.connected.trianglepath.dotted") }
                        }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(e.kind.color)
                        Text(e.title).font(.system(size: 13, weight: .medium))
                            .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.88)
                    }.padding(.horizontal, 12).frame(width: width, height: 67, alignment: .leading)
                        .background(Color.panel, in: RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).fill(accent.opacity(picked ? 0.08 : 0)))
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(accent.opacity(picked ? 1 : (marked ? 0.53 : 0.19))))
                        .shadow(color: accent.opacity(picked ? 0.14 : 0), radius: 10)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).onHover { on in
                    if on { hover = id } else if hover == id { hover = nil }
                }.help("Record \(id)  ·  \(e.detail)")
                    .position(x: x, y: y(i, items.count, size))
            }
        }
    }

    private func nearby(_ past: Bool) -> Record? {
        let people = Set(record.people)
        func matches(_ e: Record) -> Bool {
            if !people.isEmpty { return !people.isDisjoint(with: e.people) }
            return record.district != nil && record.district == e.district
        }
        return past ? records[..<route.focus].last(where: matches) : records.dropFirst(route.focus + 1).first(where: matches)
    }

    private func centerMark(_ event: Record) -> some View {
        let color = event.kind.color
        return ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.17), .clear], center: .center, startRadius: 0, endRadius: 90))
                .frame(width: 180, height: 180)
            Circle().stroke(color.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [1.5, 4.5])).frame(width: 130, height: 130)
            Circle().fill(Color.panel).frame(width: 114, height: 114)
            Circle().fill(color.opacity(0.11)).frame(width: 114, height: 114)
            Circle().stroke(color, lineWidth: 1.6).frame(width: 114, height: 114)
            VStack(spacing: 7) {
                Image(systemName: event.kind.symbol).font(.system(size: 29, weight: .light))
                Text("Y\(event.year)").font(.system(size: 16, weight: .medium, design: .rounded))
            }.foregroundStyle(color)
        }.allowsHitTesting(false)
    }

    private func edge(_ context: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint,
                      color: Color, onPath: Bool, id: Int, time: TimeInterval) {
        let lit = hover == id
        let weight: CGFloat = lit ? 2.4 : onPath ? 1.8 : 1.15
        let alpha = lit ? 1.0 : onPath ? 0.81 : 0.42
        let middle = a.x + (b.x - a.x) * 0.5
        var line = Path()
        line.move(to: a)
        line.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
        context.stroke(line, with: .color(color.opacity(alpha)), lineWidth: weight)
        var arrow = Path()
        arrow.addLines([CGPoint(x: b.x - 8, y: b.y - 3.5), b, CGPoint(x: b.x - 8, y: b.y + 3.5)])
        context.stroke(arrow, with: .color(color.opacity(alpha)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        if !reduced && (onPath || lit) {
            let t = CGFloat((time / 2.4).truncatingRemainder(dividingBy: 1))
            let u = 1 - t
            let x = a.x * u * u * u + 3 * middle * u * t + b.x * t * t * t
            let y = a.y + (b.y - a.y) * t * t * (3 - 2 * t)
            context.fill(Path(ellipseIn: CGRect(x: x-3, y: y-3, width: 6, height: 6)), with: .color(color))
        }
    }
}

private struct ThreadPaper: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            for x in stride(from: CGFloat(10), to: size.width, by: 19) {
                for y in stride(from: CGFloat(10), to: size.height, by: 19) {
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)), with: .color(.hair))
                }
            }
        }
        .background(RadialGradient(colors: [color.opacity(0.068), .clear], center: .center,
                                   startRadius: 0, endRadius: 410))
        .allowsHitTesting(false)
    }
}

private struct ThreadStrip: View {
    let records: [Record]
    let path: [Int]
    let focus: Int
    let canAnchor: Bool
    @Binding var anchored: Bool
    let inspect: (Int) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Eyebrow("One recorded path  /  \(path.count) " + (path.count == 1 ? "record" : "records"), .sea)
                Spacer()
                if canAnchor {
                    Picker("Begin at", selection: $anchored) {
                        Text("Earliest link").tag(false)
                        Text("Last change").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 212)
                }
                if path.count > 1 {
                    Button("First") { inspect(path.first!) }.buttonStyle(Tile(small: true)).disabled(focus == path.first)
                    Button("Last") { inspect(path.last!) }.buttonStyle(Tile(small: true)).disabled(focus == path.last)
                }
            }.frame(height: 28)
            if path.count == 1 {
                Text("There is no recorded path through this event. Use a person's history to look for other records.").quiet()
                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: true) {
                        HStack(spacing: 10) {
                            ForEach(path, id: \.self) { i in
                                let e = records[i]
                                let active = focus == i
                                if i != path.first {
                                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(Color.mist)
                                }
                                Button { inspect(i) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Label("Y\(e.year)  ·  " + e.kind.rawValue.capitalized, systemImage: e.kind.symbol)
                                            .foregroundStyle(e.kind.color).font(.caption.weight(.medium))
                                        Text(e.title).font(.system(size: 13, weight: .medium)).lineLimit(2)
                                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                    }.frame(width: 164, height: 78, alignment: .leading).padding(.horizontal, 12)
                                        .background(active ? Color.sea.opacity(0.12) : Color.panel, in: RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? Color.sea : Color.hair))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).allowsHitTesting(!active).id(i).help(e.title)
                            }
                        }.padding(2)
                    }.frame(height: 92)
                        .onAppear { proxy.scrollTo(focus, anchor: .center) }
                        .onChange(of: path) { _, _ in proxy.scrollTo(focus, anchor: .center) }
                        .onChange(of: focus) { _, _ in withAnimation { proxy.scrollTo(focus, anchor: .center) } }
                }
            }
        }.padding(.horizontal, 22).padding(.vertical, 15)
    }
}
