import Foundation

enum Job: String, CaseIterable, Codable, Sendable {
    case child, farmer, maker, merchant, scholar, teacher
    var label: String { rawValue.capitalized }
}
struct Person: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    var name: String
    var born: Int
    var died: Int? = nil
    var home: Int
    var route: Int // district visited this year
    var routeOrigin: Int?
    var marketSlot: Int? // 1...24, nil before a first market visit
    var routeEvent: Int?
    var job: Job
    var wealth: Int
    var skill: Int
    var curiosity: Int
    var social: Int
    var ambition: Int
    var culture: Int
    var parents: [Int] = []
    var partner: Int? = nil
    var friends: [Int:Int] = [:] // id:strength
    var knowledge: Set<Int> = []
    // Source pointers refer to immutable entries of this world's event ledger.
    var birthEvent: Int?
    var homeEvent: Int?
    var partnerEvent: Int?
    var jobEvent: Int?
    var studyEvent: Int?
    var grantEvent: Int?
    var friendshipEvents: [Int:Int] = [:]
    var lessons: [Int:Int] = [:]
    var alive: Bool { died == nil }
    func age(_ year: Int) -> Int { (died ?? year) - born }
}
struct District: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    var name: String
    var fertility: Int
    var food: Int
    var housing: Int
    var workshops: Int
    var schools: Int
    var treasury: Int
    var forest: Int
    var schoolEvent: Int?
    var workshopEvent: Int?
    var housingEvent: Int?
    var hungerEvent: Int?
    var price = 4
    var harvest = 0
    var shortage = 0
}
enum Intervention: Codable, Equatable, Hashable, Sendable {
    case detour(Int, Int) // travel to district this year
    case introduce(Int, Int)
    case book(Int)
    case grant(Int, Int) // person, amount
    case vocation(Int, Job)
    case bridge
    case school(Int)
    case workshop(Int)
    case drought(Int)
    case education
}
enum Kind: String, CaseIterable, Codable, Sendable {
    case intervention, birth, death, meeting, union, learning, discovery, career, move, building, policy, weather, trade, travel
}
struct Record: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    var year: Int
    var kind: Kind
    var title: String
    var detail: String
    var people: [Int]
    var district: Int?
    var causes: [Int] // preceding event ids
}
struct World: Codable, Equatable, Sendable {
    var seed: UInt64
    var year = 0
    var people: [Int:Person] = [:]
    var districts: [District] = []
    var events: [Record] = []
    var bridge = false
    var education = false
    var discoveries: [Int:Int] = [:] // tech id -> event id
    var bridgeEvent: Int?
    var educationEvent: Int?
    // Flow accounts from the last completed year.
    var stockAtStart = 0, harvest = 0, consumed = 0, loss = 0, foodShortfall = 0
    var balanceAtStart = 0, issued = 0, spent = 0
    var stock: Int { districts.reduce(0) { $0 + $1.food } }
    var balance: Int { wealth + districts.reduce(0) { $0 + $1.treasury } }
    var population: Int { people.values.reduce(0) { $0 + ($1.alive ? 1 : 0) } }
    var wealth: Int { people.values.reduce(0) { $0 + ($1.alive ? $1.wealth : 0) } }
}
