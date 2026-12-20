// Compiled only in the tour fixture. All frames come from this process's own window.
import AppKit
import ScreenCaptureKit
import SwiftUI

@MainActor enum Shoot {
    static func run(_ s: Studio,to target: String) async {
        guard #available(macOS 14.4,*) else { exit(2) }
        do { try await record(s,URL(fileURLWithPath:target)); exit(0) }
        catch { print("Capture failed",error); exit(1) }
    }
    @available(macOS 14.4,*)
    static func record(_ s: Studio,_ dest: URL) async throws {
        let film = ProcessInfo.processInfo.environment["FRACTURE_FILM"] == "1"
        try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
        func wait(_ ms: Int) async throws { try await Task.sleep(nanoseconds:UInt64(ms)*1_000_000) }
        try await wait(600)
        guard let win = NSApp.windows.first(where:{$0.title.contains("Fracture")}) else { throw ArchiveError.invalid }
        win.setContentSize(NSSize(width:1380,height:838))
        win.center()
        win.makeKeyAndOrderFront(nil)
        s.sound = false
        try await wait(500)
        let share = try await SCShareableContent.currentProcess
        guard let mine = share.windows.first(where:{$0.windowID == CGWindowID(win.windowNumber)}) else { throw ArchiveError.invalid }
        let filter = SCContentFilter(desktopIndependentWindow:mine)
        let config = SCStreamConfiguration()
        config.width = Int(win.frame.width)/2*2
        config.height = Int(win.frame.height)/2*2
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        var count = 0
        func capture(_ name: String = "") async throws {
            let cg = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
            let bitmap = NSBitmapImageRep(cgImage:cg)
            if name != "" {
                try bitmap.representation(using:.png,properties:[:])!.write(to:dest.appendingPathComponent(name+".png"))
                print("Captured \(name), Y\(s.world.year), \(s.world.population) residents")
            }
            if film {
                try bitmap.representation(using:.jpeg,properties:[.compressionFactor:0.96])!.write(to:dest.appendingPathComponent(String(format:"frame%05d.jpg",count)))
                count += 1
            }
        }
        func ready() async throws {
            for _ in 0..<500 {
                if !s.busy { try await wait(50); return }
                try await wait(10)
            }
            throw ArchiveError.invalid
        }
        func shot(_ name: String, _ frames: Int = 30) async throws {
            try await ready()
            try await wait(230)
            try await capture(name)
            if film {
                for _ in 1..<frames { try await wait(25); try await capture() }
            }
        }
        guard let report = Casebook.report, let finding = report.results.first(where:{$0.id == 709}),
              let actor = finding.action.actor else { throw ArchiveError.invalid }
        s.load(Chronicle(seed:report.seed,year:12))
        try await shot("Valley",45)
        for y in 13...20 {
            s.seek(y); try await ready()
            if film { for _ in 0..<4 { try await capture() } }
        }
        s.open(.person(actor),focus:true)
        s.camera.rotate(0.34)
        s.labels = false
        try await shot("Nell",35)
        s.beginEdit(actor,0)
        try await shot("Change",38)
        s.camera = AtlasCamera()
        s.labels = true
        s.fork(finding.action,named:"")
        try await shot("Split",32)
        s.seek(22)
        try await ready()
        guard let child = s.world.people.values.first(where:{$0.name=="Mae Bell" && $0.born == 22}),
              let birth = child.birthEvent,s.other?.people[child.id] == nil else {throw ArchiveError.invalid}
        s.labels = false
        s.open(.person(child.id),focus:true)
        try await shot("Mae",40)
        s.open(.evidence(birth))
        try await shot("Evidence",52)
        s.show(.threads(birth))
        try await shot("Map",55)
        s.show(.valley)
        s.camera = AtlasCamera()
        s.tab(.contrast)
        for y in 23...60 {
            s.seek(y)
            try await ready()
            if film { for _ in 0..<3 { try await capture() } }
        }
        guard let a = s.other,HuntCensus(a).different(from:s.world) == finding.lives else { throw ArchiveError.invalid }
        s.labels = true
        try await shot("Futures",52)
        s.exclusive = true
        try await shot("Exclusive",34)
        s.exclusive = false
        s.show(.diary(actor))
        try await wait(700)
        try await shot("Diary",50)
        s.show(.valley)
        s.open(.place(1),focus:true)
        s.season = 2
        s.labels = false
        try await shot("Town",32)
        s.seek(35)
        try await ready()
        s.fork(.school(1),named:"The school")
        try await ready()
        s.seek(52)
        try await ready()
        s.show(.branches)
        try await shot("Branches",34)
        s.show(.lab)
        try await shot("Hunter",48)
        s.go(1,year:60)
        try await ready()
        s.wide = true
        s.night = true
        s.season = 3
        try await wait(700)
        if film {
            for _ in 0..<55 { s.camera.rotate(0.014); try await wait(35); try await capture() }
        }
        try await shot("Night",18)
        s.night = false
        s.season = 1
        s.camera = AtlasCamera()
        s.wide = false
        s.tab(.valley)
        try await shot("Census",18)
        s.show(.archive)
        try await shot("Archive",15)
        print("PASS window tour. Frames \(count).")
    }
}
