import AppKit
import SwiftUI

// From the repository root, with a logged-in macOS desktop:
// mkdir -p .context/tmp
// swiftc -swift-version 5 -target arm64-apple-macosx14.0 -j 6 -parse-as-library $(find Sources -name '*.swift' ! -name Fracture.swift) Tests/Input.swift -o .context/tmp/input
// FRACTURE_HOME="$(mktemp -d "$PWD/.context/tmp/input-home.XXXXXXXX")" .context/tmp/input
//
// The real playfield is mounted in this process's own nonactivating panel.
// Coordinates are in points from its top left, at the fixed size below.
// Only the test process receives events. No AX grants or global input APIs.
@MainActor
@main struct InputSmoke {
    private static let size = NSSize(width: 1380, height: 806)

    private static func require(_ condition: @autoclosure () -> Bool, _ failure: String) {
        guard condition() else {
            FileHandle.standardError.write(Data("FAIL \(failure)\n".utf8))
            exit(1)
        }
    }

    static func main() throws {
        let fm = FileManager.default
        let tmp = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(".context/tmp").resolvingSymlinksInPath()
        guard let path = ProcessInfo.processInfo.environment["FRACTURE_HOME"] else {
            print("Set FRACTURE_HOME to a fresh directory under .context/tmp.")
            exit(2)
        }
        let home = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let contents = try fm.contentsOfDirectory(atPath: home.path)
        require(home.deletingLastPathComponent().path == tmp.path && contents.isEmpty, "Expected an empty test home under .context/tmp")
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let s = Studio()
        s.sound = false
        require(s.shelf.root.deletingLastPathComponent().resolvingSymlinksInPath().path == home.path, "Unexpected save root")
        let first = s.savedID, second = UUID()
        let fixture = Chronicle(seed: 42, year: 4)
        try s.shelf.save(fixture,second)
        let host = NSHostingView(rootView: Playfield(s:s).frame(width:size.width, height:size.height))
        let panel = NSPanel(contentRect: CGRect(origin:.zero, size:size), styleMask:[.nonactivatingPanel,.titled], backing:.buffered, defer:false)
        panel.contentView = host
        panel.alphaValue = 0.01
        panel.setFrameOrigin(NSPoint(x:-9999,y:-9999))
        panel.makeKeyAndOrderFront(nil)
        defer { panel.orderOut(nil) }

        // A bounded local event pump lets SwiftUI, playback and background
        // census reconstruction complete without invoking any game commands.
        func pump(_ seconds: Double) {
            let end = Date(timeIntervalSinceNow:seconds)
            repeat {
                let until = min(end,Date(timeIntervalSinceNow:0.015))
                if let event = app.nextEvent(matching:.any,until:until,inMode:.default,dequeue:true) {
                    app.sendEvent(event)
                }
                RunLoop.main.run(until:Date(timeIntervalSinceNow:0.002))
            } while Date() < end
        }
        func wait(_ note: String, until predicate: () -> Bool) {
            let stop = Date(timeIntervalSinceNow:4)
            while !predicate() && Date() < stop { pump(0.025) }
            require(predicate(), "\(note). Room \(s.room), page \(s.page), year \(s.world.year), busy \(s.busy)")
            require(s.errorText == nil, s.errorText ?? "")
        }
        var sequence = 0
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
            sequence += 1
            let evt = NSEvent.mouseEvent(with:type,location:NSPoint(x:x,y:size.height-y),modifierFlags:[],
                                         timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
                                         context:nil,eventNumber:sequence,clickCount:1,pressure:1)!
            app.postEvent(evt,atStart:false)
        }
        func click(_ x: CGFloat, _ y: CGFloat) {
            mouse(.leftMouseDown,x,y)
            mouse(.leftMouseUp,x,y)
            pump(0.12)
        }
        func drag(_ from: CGFloat, _ to: CGFloat) {
            mouse(.leftMouseDown,from,759)
            pump(0.035)
            mouse(.leftMouseDragged,(from+to)/2,759)
            pump(0.050)
            mouse(.leftMouseDragged,to,759)
            pump(0.030)
            mouse(.leftMouseUp,to,759)
            pump(0.18)
        }

        pump(0.40)
        require(s.world.year == 12 && !s.running && s.book.seed == 731, "Initial settlement")
        click(191,764)
        wait("Play") { s.running && s.world.year > 12 }
        click(191,764)
        wait("Pause") { !s.running && !s.busy }
        let paused = s.world
        pump(0.82)
        require(s.world == paused, "Paused history changed")
        click(37,686)
        require(s.night, "Night switch")
        click(37,686)
        require(!s.night, "Day switch")
        print("PASS play, pause, unchanged census and both lighting toggles")

        drag(380,586)
        wait("Drag forward") { !s.busy && s.world.year > 50 }
        let pastHead = s.world.year
        drag(586,406)
        wait("Rewind") { !s.busy && (18...22).contains(s.world.year) }
        let shared = s.world
        require(s.branch.head == pastHead, "Rewind erased the original future")
        print("PASS rail from Y\(pastHead) back to Y\(shared.year)")

        // Pick a living resident with recorded parents near the top of
        // the default directory, then use the family tree to visit one.
        click(1214,84)
        wait("Open People") { s.page == .residents }
        let living = shared.people.values.filter(\.alive).sorted { ($0.name,$0.id) < ($1.name,$1.id) }
        guard let row = living.prefix(8).firstIndex(where:{ $0.parents.count == 2 }) else {
            print("FAIL expected a resident with parents in the first eight entries")
            exit(1)
        }
        let subject = living[row]
        click(1160,298 + CGFloat(row)*46)
        wait("Inspect a resident") { s.person == subject.id }
        click(1346,182)
        require(s.book.bookmarks.contains(subject.id), "Bookmark resident")
        click(1160,409)
        click(1134,482)
        wait("Visit first parent") { s.person == subject.parents[0] }
        click(1100,129)
        wait("Return to child") { s.person == subject.id }
        print("PASS resident, bookmark, family tree and back navigation")

        click(1290,764)
        wait("Open editor") { s.room == .editor }
        click(801,620)
        wait("Create parallel timeline") { !s.busy && s.room == .valley && s.book.branches.count == 2 }
        guard let a = s.other, case .detour(let actor, let destination) = s.branch.action else {
            print("FAIL branch lacks its control or detour")
            exit(1)
        }
        var expected = shared
        expected.step()
        require(a == expected && s.control?.head == pastHead, "Control future differs from direct replay")
        require(s.world.year == shared.year+1 && s.branch.fork == shared.year, "Branch date")
        require(s.world.events.starts(with:shared.events) && s.world.events[shared.events.count].kind == .intervention, "Intervention ledger")
        require(s.world.people[actor]?.route == destination && a.people[actor]?.route != destination, "Detour did not reach selected resident")
        require(actor == subject.id, "The editor changed a different resident")
        click(229,764)
        wait("Advance both histories") { !s.busy && s.world.year == shared.year+2 && s.other?.year == s.world.year }
        expected.step()
        require(s.other == expected, "Second control step")
        print("PASS editor detour, shared prefix, untouched control and synchronized step")

        let saved = s.book
        click(1302,31)
        wait("Open archive") { s.room == .archive }
        click(590,376)
        wait("Select the earlier archive") { !s.busy && s.savedID == second && s.book == fixture }
        click(1302,31)
        wait("Reopen archive") { s.room == .archive }
        click(590,376)
        wait("Restore the split") { !s.busy && s.savedID == first && s.book == saved }
        require(s.other == expected, "Restored control differs")
        require(s.book.bookmarks.contains(subject.id), "Bookmark failed to restore")
        print("PASS archive selection, autosave and paired restoration")
    }
}
