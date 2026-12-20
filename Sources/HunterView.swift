import SwiftUI

private let huntInk = Color(red: 16/255, green: 25/255, blue: 28/255)
private let huntPaper = Color(red: 0.98, green: 0.96, blue: 0.89)
private let huntMint = Color(red: 140/255, green: 228/255, blue: 196/255)
private let huntSun = Color(red: 1, green: 179/255, blue: 126/255)

/// An active hunt outlives the overlay. Its only retained game data are its origin and report.
@MainActor
private final class HuntDesk: ObservableObject {
    static let shared = HuntDesk()
    let bundled = Bundle.main.url(forResource: "Morning", withExtension: "json")
    let directory: URL
    @Published var file: URL?
    @Published var shelf = [URL]()
    @Published var report: HuntReport?
    @Published var running = false
    @Published var paused = false
    @Published var issue: String?
    @Published var keepAwake = false
    private var token: NSObjectProtocol?
    private var job: HuntJob?

    init() {
        let fm = FileManager.default
        let root = ProcessInfo.processInfo.environment["FRACTURE_HOME"].map { URL(fileURLWithPath: $0) }
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fracture")
        directory = root.appendingPathComponent("Hunts")
        let entries = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        shelf = entries.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        if let first = shelf.first ?? bundled { load(first) }
    }

    func load(_ url: URL) {
        guard !running else { return }
        do {
            report = try HuntReport.load(url)
            file = url
            issue = nil
        } catch {
            issue = "Unable to read this report. \(error.localizedDescription)"
        }
    }
    func name(_ url: URL) -> String {
        if url == bundled { return "Morning report" }
        return url.deletingPathExtension().lastPathComponent
    }

    func start(_ trial: HuntReport, world: World?, resume: Bool = false) {
        guard !running, trial.valid else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch { issue = error.localizedDescription; return }
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let name = "\(date.string(from: Date())) · \(trial.seed) · \(UUID().uuidString.prefix(4)).json"
        let url = resume ? file! : directory.appendingPathComponent(name)
        if !resume { shelf.insert(url, at: 0) }
        let search = HuntJob(trial, to: url)
        report = trial
        file = url
        job = search
        issue = nil
        running = true
        paused = false
        syncSleep()
        DispatchQueue.global(qos: .utility).async {
            let result = search.run(from: world) { snapshot in
                DispatchQueue.main.async { self.report = snapshot }
            }
            DispatchQueue.main.async {
                self.report = result
                self.running = false
                self.paused = false
                self.job = nil
                self.syncSleep()
                if result.status == .file { self.issue = "Could not save this report. Check available disk space." }
                if result.status == .mismatch { self.issue = "The base history no longer reproduces under this release." }
            }
        }
    }
    func togglePause() {
        if paused { job?.resume() } else { job?.pause() }
        paused.toggle()
        syncSleep()
    }
    func cancel() { job?.cancel() }
    private func syncSleep() {
        if let token { ProcessInfo.processInfo.endActivity(token); self.token = nil }
        if running && !paused && keepAwake {
            token = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled],
                                                          reason: "Running a local Butterfly Hunter experiment")
        }
    }
}

private struct HuntCurve: View {
    let data: [Int]
    var cap: Int
    var body: some View {
        Canvas { context, size in
            guard !data.isEmpty else { return }
            var path = Path()
            let h = size.height - 3
            path.move(to: CGPoint(x: 0, y: h))
            for (i, n) in data.enumerated() {
                let x = size.width * CGFloat(i + 1) / CGFloat(data.count)
                path.addLine(to: CGPoint(x: x, y: h - h * CGFloat(n) / CGFloat(max(cap, 1))))
            }
            context.stroke(path, with: .color(huntMint), lineWidth: 1.6)
            path.addLine(to: CGPoint(x: size.width, y: h))
            path.closeSubpath()
            context.fill(path, with: .linearGradient(Gradient(colors: [huntMint.opacity(0.35), huntMint.opacity(0.03)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        }
        .accessibilityLabel("Different living residents by year, peaking at \(data.max() ?? 0)")
    }
}

private struct HuntReading: View {
    let r: HuntFinding
    let start: Int
    @State private var cursor: Int?
    private let width: CGFloat = 146

    var body: some View {
        HStack(spacing: 20) {
            HuntCurve(data: r.trace, cap: r.peak)
                .frame(width: width, height: 40)
                .overlay(alignment: .leading) {
                    if let cursor, r.trace.indices.contains(cursor) {
                        Rectangle().fill(huntSun).frame(width: 1.5)
                            .offset(x: width * CGFloat(cursor + 1) / CGFloat(r.trace.count))
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let p):
                        let index = Int((p.x / width * CGFloat(r.trace.count)).rounded()) - 1
                        cursor = max(0, min(r.trace.count-1, index))
                    case .ended: cursor = nil
                    }
                }
                .help("Move along the trace to read each annual census")
            VStack(alignment: .leading, spacing: 3) {
                let i = cursor.flatMap { r.trace.indices.contains($0) ? $0 : nil } ?? (r.trace.count - 1)
                Text("\(r.trace[i]) different lives at year \(start + i + 1) · Peak \(r.peak)")
                    .foregroundStyle(cursor == nil ? huntMint : huntSun)
                Text("\(r.bornA) births only in control · \(r.bornB) only in alternative")
            }.font(.system(size: 13, weight: .medium)).foregroundStyle(huntMint).monospacedDigit()
        }
    }
}

private struct HuntAction: ButtonStyle {
    let color: Color
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .foregroundStyle(huntInk).padding(.horizontal, 14).padding(.vertical, 9)
            .background(color, in: Capsule())
            .opacity(!enabled ? 0.5 : configuration.isPressed ? 0.79 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct HuntCaption: View {
    let text: String
    init(_ value: String) { text = value }
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .tracking(1.15).foregroundStyle(huntMint)
    }
}

struct HunterView: View {
    let world: World
    let prefix: [Int:Intervention]
    let replay: (UInt64, [Int:Intervention], Int, Intervention, Int) -> Void
    let close: () -> Void
    @ObservedObject private var desk = HuntDesk.shared
    @State private var plan = HuntPlan()
    @State private var rank: HuntRank = .reach
    @State private var selected: Int?
    @State private var verifying = false
    @State private var query = ""

    private var allowance: Int { min(100, max(0, 200 - world.year)) }
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HuntCaption("Fracture  /  Experimental histories")
                    Text("Butterfly Hunter").font(.system(size: 31, weight: .medium, design: .serif))
                }
                Spacer()
                if desk.bundled != nil || !desk.shelf.isEmpty {
                    Menu {
                        if let b = desk.bundled {
                            Button("Morning report") { load(b) }
                            Divider()
                        }
                        ForEach(desk.shelf, id: \.self) { url in
                            Button(desk.name(url)) { load(url) }
                        }
                    } label: {
                        Label(desk.file.map(desk.name) ?? "Reports", systemImage: "books.vertical")
                    }.frame(maxWidth: 268).disabled(desk.running || verifying)
                }
                Button(action: close) {
                    Label("Return to valley", systemImage: "xmark").labelStyle(.iconOnly)
                        .padding(10).background(.white.opacity(0.09), in: Circle())
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction).disabled(verifying)
                    .help(desk.running ? "Close and keep the hunt running" : "Return to the valley")
            }
            Divider()
            HStack(alignment: .top, spacing: 24) {
                controls.frame(width: 235)
                Divider()
                Group {
                    if let report = desk.report {
                        results(report)
                    } else {
                        ContentUnavailableView("No reports yet", systemImage: "point.3.connected.trianglepath.dotted",
                                               description: Text("Start a hunt from the current year."))
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(26)
        .foregroundStyle(huntPaper)
        .tint(huntMint)
        .background(huntInk)
        .preferredColorScheme(.dark)
        .onAppear { plan.years = min(plan.years, max(1, allowance)) }
        .alert("Butterfly Hunter", isPresented: Binding(get: { desk.issue != nil }, set: { if !$0 { desk.issue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(desk.issue ?? "") }
    }

    private func load(_ url: URL) {
        selected = nil
        query = ""
        rank = .reach
        desk.load(url)
    }
    private func field(_ label: String, _ value: Binding<Int>, _ options: [Int], unit: String = "") -> some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label, selection: value) {
                ForEach(options, id: \.self) { n in Text("\(n)\(unit)").tag(n) }
            }.labelsHidden().frame(width: 105)
        }
    }

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HuntCaption("New experiment")
                Text("Seed \(String(world.seed)) · Year \(world.year)").font(.system(size: 20, design: .serif))
                Text("Keep the current history through this year. Test one change at a time against the same control.")
                    .foregroundStyle(huntPaper.opacity(0.74)).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 11) {
                    let years = [5,10,20,40,60,80,100].filter { $0 < allowance } + [max(1, allowance)]
                    field("Trials", $plan.trials, [12,48,120,384,768,1536,3072,8192])
                    field("Horizon", $plan.years, years, unit: " yr")
                    field("CPU workers", $plan.workers, [1,2,3,4,6,8])
                    field("App memory", $plan.memoryMiB, [512,1024,2048,4096,8192], unit: " MiB")
                    field("Report size", $plan.diskMiB, [1,2,4,8,16,32,64], unit: " MiB")
                    field("Run time", $plan.minutes, [1,5,15,30,60,120,240,480,720], unit: " min")
                    Toggle("Prevent idle sleep during hunt", isOn: $desk.keepAwake)
                        .toggleStyle(.checkbox).font(.caption)
                }.disabled(desk.running || verifying || allowance == 0)
                if desk.running {
                    HStack {
                        Button(desk.paused ? "Resume" : "Pause") { desk.togglePause() }.buttonStyle(HuntAction(color: huntMint))
                        Button("Cancel", role: .destructive) { desk.cancel() }
                    }.controlSize(.large)
                    Text("Close this panel to keep searching in the background. Completed trials are saved locally.").font(.caption)
                } else if allowance == 0 || prefix.count > 126 {
                    Text("Rewind to an earlier year to start a hunt.").foregroundStyle(huntSun)
                } else {
                    Button {
                        rank = .reach
                        query = ""
                        selected = nil
                        let request = HuntReport(seed: world.seed, prefix: prefix, fork: world.year, plan: plan)
                        desk.start(request, world: world)
                    } label: {
                        Label("Start hunt", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(HuntAction(color: huntMint)).disabled(verifying)
                    Text("Stops at the first limit or the last unique change. Memory and time checks run between years.")
                        .foregroundStyle(huntPaper.opacity(0.7)).font(.caption)
                }
                if !desk.running, let r = desk.report, r.status == .running, desk.file != desk.bundled {
                    Button("Resume interrupted search") { desk.start(r, world: nil, resume: true) }.disabled(verifying)
                }
                Divider()
                HuntCaption("Reading the trace")
                Text("A life differs if only one version is alive or home, career, partner, friends, culture or knowledge differ. Births count identities unique to either history.")
                    .font(.caption).foregroundStyle(huntPaper.opacity(0.78))
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 4)
        }
    }

    private func results(_ report: HuntReport) -> some View {
        let rows = rank.sort(report).filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || String($0.id + 1) == query.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) }
        let current = rows.first { $0.id == selected } ?? rows.first
        let peak = max(1, report.results.lazy.map(\.peak).max() ?? 0)
        let state = desk.paused ? "Paused" : (!desk.running && report.status == .running ? "Interrupted" : report.status.rawValue)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                HuntCaption("Seed \(report.seed)  /  Y\(report.fork) to Y\(report.end)")
                Spacer()
                Text("\(state) · \(report.results.count)/\(report.goal) · \(report.seconds, specifier: "%.1f") s · \(report.peakMiB) MiB")
                    .monospacedDigit().font(.caption).foregroundStyle(huntPaper.opacity(0.75))
            }
            if desk.running {
                ProgressView(value: Double(report.results.count), total: Double(max(1, report.goal))).progressViewStyle(.linear)
            }
            Picker("Rank findings", selection: $rank) {
                ForEach(HuntRank.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().onChange(of: rank) { _,_ in selected = nil }
            Text(rank.description).font(.caption).foregroundStyle(huntPaper.opacity(0.8))
            if let current, let control = report.control {
                spotlight(report, current, control: control)
            }
            HStack {
                HuntCaption("\(rows.count) trials")
                Spacer()
                TextField("Find a person, place or trial number", text: $query)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 248)
            }
            if rows.isEmpty {
                Text(desk.running ? "Checking histories…" : "No matches. Try another ranking or search.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 14) {
                    Text("Trial").frame(width: 44, alignment: .leading)
                    Text("One change").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Annual trace").frame(width: 92)
                    Text("Lives").frame(width: 44, alignment: .trailing)
                    Text("Births").frame(width: 44, alignment: .trailing)
                    Text("Δ savings").frame(width: 72, alignment: .trailing)
                }.font(.caption).foregroundStyle(huntPaper.opacity(0.66)).padding(.horizontal, 10)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(rows) { row in
                            rowView(row, peak: peak, savings: report.control?.savings ?? 0, active: row.id == current?.id)
                        }
                    }
                }.id(rank.rawValue + "|" + query + "|" + (desk.file?.lastPathComponent ?? ""))
            }
        }
    }

    private func rowView(_ r: HuntFinding, peak: Int, savings: Int, active: Bool) -> some View {
        Button { selected = r.id } label: {
            HStack(spacing: 14) {
                Text("#" + String(r.id + 1)).frame(width: 44, alignment: .leading).foregroundStyle(huntMint)
                Text(r.title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                HuntCurve(data: r.trace, cap: peak).frame(width: 92, height: 23)
                Text("\(r.lives)").frame(width: 44, alignment: .trailing)
                Text("\(r.births)").frame(width: 44, alignment: .trailing)
                Text(String(format: "%+ld", r.totals.savings - savings)).frame(width: 72, alignment: .trailing)
            }.font(.system(size: 12.5)).monospacedDigit().padding(.horizontal, 10).padding(.vertical, 6)
                .background(active ? huntMint.opacity(0.13) : .white.opacity(0.025), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(r.title)
    }

    private func metric(_ title: String, _ a: Int, _ b: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(huntPaper.opacity(0.72))
            Text("\(a) → \(b)").font(.system(size: 14, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func spotlight(_ report: HuntReport, _ r: HuntFinding, control: HuntTotals) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("TRIAL #\(String(r.id + 1))   /   YEAR \(report.fork + 1)").font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(huntSun)
                    Text(r.title).font(.system(size: 22, weight: .medium, design: .serif))
                        .lineLimit(1).minimumScaleFactor(0.69).help(r.title)
                }
                Spacer()
                Button {
                    verifying = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let verified = HuntExperiment.reproduce(report, r)
                        DispatchQueue.main.async {
                            verifying = false
                            if verified { replay(report.seed, report.prefix, report.fork, r.action, report.end) }
                            else { desk.issue = "This trial no longer reproduces. Its recorded measurements have been preserved." }
                        }
                    }
                } label: {
                    Label(verifying ? "Verifying…" : "Replay", systemImage: "arrow.triangle.branch")
                }.buttonStyle(HuntAction(color: huntSun))
                    .disabled(verifying || (desk.running && !desk.paused))
                    .help(desk.running ? "Pause the hunt to replay a result" : "Verify the measurements, then open both timelines")
            }
            HuntReading(r: r, start: report.fork).id(r.id)
            HStack {
                metric("Population", control.residents, r.totals.residents)
                metric("Savings", control.savings, r.totals.savings)
                metric("Discoveries", control.technologies, r.totals.technologies)
                metric("Forest", control.forest, r.totals.forest)
            }
            Text(r.example ?? "Among people alive in both, \(r.careers) differ in career, \(r.partners) in partner and \(r.relocations) in home.")
                .font(.system(size: 13, design: .serif).italic()).foregroundStyle(huntPaper.opacity(0.86))
        }.padding(16)
            .background(LinearGradient(colors: [huntMint.opacity(0.11), huntPaper.opacity(0.05)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14))
    }
}
