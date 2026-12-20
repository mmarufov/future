import AppKit
import Metal
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.activate(ignoringOtherApps:true) }
}

@main struct Fracture: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var studio = Studio()
    var body: some Scene {
        Window("Fracture   ·   The Butterfly Effect",id:"valley") {
            Playfield(s:studio)
                .task {
                    if CommandLine.arguments.contains("--verify-bundle") {
                        do { try await verifyRelease(studio); exit(0) }
                        catch { print("FAILED",error); exit(1) }
                    }
                    #if TOUR
                    if let target = ProcessInfo.processInfo.environment["FRACTURE_TOUR"] {
                        await Shoot.run(studio,to:target)
                    }
                    #endif
                }
        }
        .defaultSize(width:1380,height:848)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing:.newItem) {
                Button("New Civilization…") { studio.show(.create) }.keyboardShortcut("n")
                Button("Saved Worlds…") { studio.show(.archive) }.keyboardShortcut("o")
                Divider()
                Button("Export Archive…") { studio.exportFile() }.keyboardShortcut("s")
                Button("Import Archive…") { studio.importFile() }.keyboardShortcut("o",modifiers:[.command,.shift])
            }
            CommandGroup(replacing:.help) {
                Button("Field Guide") { studio.show(.help) }.keyboardShortcut("?",modifiers:.command)
            }
        }
    }
    @MainActor private func verifyRelease(_ s: Studio) async throws {
        guard let report = Casebook.report, report.results.count == 1024,
              let finding = report.results.first(where:{$0.id == 709}),
              HuntExperiment.reproduce(report,finding) else { throw ArchiveError.invalid }
        let trial = try Chronicle.trial(seed:report.seed,prefix:report.prefix,fork:report.fork,action:finding.action,end:report.end)
        let reopened = try Chronicle.load(trial.data())
        let paired = Frame(history:History(seed:reopened.seed),book:reopened)
        guard let a = paired.other, let d = paired.diff, d.onlyA.count == finding.bornA, d.onlyB.count == finding.bornB,
              HuntCensus(a).different(from:paired.world) == finding.lives,
              let mae = paired.world.people.values.first(where: { $0.name == "Mae Bell" && $0.born == 22 && a.people[$0.id] == nil }),
              let birth = mae.birthEvent, paired.world.pathToAction(birth).first?.year == 21
              else { throw ArchiveError.invalid }
        let png = try Atlas.snapshot(world:paired.world,size:CGSize(width:960,height:600))
        guard let rep = NSBitmapImageRep(data:png),rep.pixelsWide == 960,png.count > 10000 else { throw ArchiveError.invalid }
        print("PASS standalone \(Bundle.main.bundlePath) • \(report.results.count) recipes • trial #710 • \(a.population)/\(paired.world.population) • \(finding.lives) living contrasts • Mae Bell provenance • Metal \(png.count) bytes")
    }
}
