// swiftc -swift-version 5 -O -D ATLAS_BENCHMARK Sources/{Model,Simulation,Atlas}.swift Tools/AtlasBench.swift -o .context/tmp/atlas-bench
import Foundation

@main
struct AtlasBench {
    @MainActor static func main() throws {
        let broad = CGSize(width:1600,height:1000)
        let portrait = CGSize(width:800,height:1000)
        for size in [broad,portrait] {
            var camera = AtlasCamera()
            let center = CGPoint(x:size.width/2,y:size.height/2)
            for i in 0..<6 {
                let p = camera.project(i,size:size)
                precondition(CGRect(origin:.zero,size:size).contains(p))
            }
            camera.focus(2)
            camera.rotate(.pi/3)
            let p = camera.project(2,size:size)
            precondition(abs(p.x-center.x)<0.01 && p.y<center.y)
            camera.zoom(2)
            precondition(camera.project(2,size:size).y<p.y)
        }
        print("Camera framing and projection assertions passed")
        var original = World(seed:731)
        for _ in 0..<20 { original.step() }
        var changed = original
        changed.step(.bridge)
        original.step()
        for _ in 0..<12 { original.step(); changed.step() }
        print("Worlds at year \(original.year), bridge states \(original.bridge) / \(changed.bridge)")
        try Atlas.measure([original],size:broad,frames:120)
        try Atlas.measure([original,changed],size:portrait,frames:120)
        if CommandLine.arguments.contains("--capture") {
            let target = URL(fileURLWithPath:".context/tmp",isDirectory:true)
            let shot = try Atlas.snapshot(world:original,size:broad)
            try shot.write(to:target.appendingPathComponent("valley-day.png"))
            let after = try Atlas.snapshot(world:changed,size:broad)
            precondition(shot != after)
            try after.write(to:target.appendingPathComponent("valley-bridge.png"))
            let snow = try Atlas.snapshot(world:changed,night:true,season:3,size:portrait)
            try snow.write(to:target.appendingPathComponent("valley-night.png"))
            var camera = AtlasCamera()
            camera.focus(1)
            let center = try Atlas.snapshot(world:changed,camera:camera,season:2,time:23,size:broad)
            try center.write(to:target.appendingPathComponent("valley-center.png"))
            print("Four captures saved to .context/tmp/")
        }
    }
}
