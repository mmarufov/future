import Foundation

// A diagnostic kept separate from release tests. This intentionally uses
// the first, unbalanced rules. See docs/Simulation.md before running.
@main struct FirstModel {
    static func main() {
        let snapshots = [10, 30, 60, 100, 150, 200, 300]
        print("Seed", snapshots)
        for seed: UInt64 in 0..<8 {
            var world = World(seed: seed)
            var living = [Int]()
            for year in 1...300 {
                world.step()
                if snapshots.contains(year) { living.append(world.population) }
            }
            print(seed, living)
        }
    }
}
