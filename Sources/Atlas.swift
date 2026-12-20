import SwiftUI
import MetalKit
import simd

// View transforms are shared by drawing, SwiftUI labels and picking. No scene
// object holds simulation state. The same camera value drives both renderers.
private typealias P = SIMD3<Float>
private typealias Q = SIMD4<Float>
private let east = P(1, 0, 0), sky = P(0, 1, 0), south = P(0, 0, 1)
private let towns: [P] = [
    P(-31, 0, -12), P(1, 0, -16), P(30, 0, -12),
    P(-31, 0, 14), P(1, 0, 12), P(30, 0, 15)
]

private func viewMatrix(_ center: P, _ eye: P, _ width: Float, _ height: Float) -> simd_float4x4 {
    let z = normalize(eye), x = normalize(cross(sky, z)), y = cross(z, x)
    func row(_ d: P, _ f: Float) -> Q { Q(d * f, -dot(center, d) * f) }
    var depth = row(z, -1/512)
    depth.w += 0.5
    return simd_float4x4(rows: [row(x, 2 / width), row(y, 2 / height), depth, Q(0, 0, 0, 1)])
}

struct AtlasCamera: Equatable {
    private var center = P(0, 0.7, 0)
    private var yaw: Float = 0.165
    private var pitch: Float = 0.79
    private var magnification: Float = 1

    mutating func zoom(_ factor: Double) {
        magnification = max(0.52, min(16, magnification * Float(factor)))
    }
    mutating func rotate(_ radians: Double) { yaw += Float(radians) }
    mutating func focus(_ district: Int) {
        guard towns.indices.contains(district) else { return }
        center = towns[district] + sky * 0.65
        magnification = 3.3
    }
    mutating func locate(_ p: Person, in world: World) {
        guard p.alive else { focus(p.home); return }
        let actor = Citizen(p,year:world.year)
        let route = Itinerary(p.routeOrigin ?? p.home,p.route,world.bridge,localSide: actor.itinerary % 7 == 6 ? -1 : 1)
        let t = Float(CACurrentMediaTime().truncatingRemainder(dividingBy:86400))
        let pose = actor.instance(t,route,selected:true).shift
        center = P(pose.x,pose.y+0.48,pose.z)
        magnification = 5.25
    }
    private func angle(_ size: CGSize) -> Float {
        yaw + (size.width < size.height * 1.05 ? .pi/2 - 0.09 : 0)
    }
    private func units(_ size: CGSize) -> Float {
        let w = Float(max(1, size.width)), h = Float(max(1, size.height))
        if w < h * 1.05 { return max(56/w, 74/h) / magnification }
        return max(93/w, 49/h) / magnification
    }
    fileprivate mutating func pan(dx: CGFloat, dy: CGFloat, size: CGSize) {
        let h = angle(size)
        let sx = P(cos(h), 0, -sin(h)), sz = cross(sx, sky)
        center -= (sx * Float(dx) + sz * Float(dy) / sin(pitch)) * units(size)
        center.x = min(50, max(-50, center.x))
        center.z = min(34, max(-34, center.z))
    }
    fileprivate mutating func tilt(_ delta: Double) {
        pitch = min(1.46, max(0.28, pitch + Float(delta)))
    }
    fileprivate func matrix(_ size: CGSize) -> simd_float4x4 {
        let scale = units(size)
        let h = angle(size)
        let eye = P(sin(h) * cos(pitch), sin(pitch), cos(h) * cos(pitch))
        return viewMatrix(center, eye, Float(size.width) * scale, Float(size.height) * scale)
    }
    fileprivate func projected(_ point: P, size: CGSize) -> CGPoint {
        let p = matrix(size) * Q(point, 1)
        return CGPoint(x: (1 + CGFloat(p.x)) * size.width / 2, y: (1 - CGFloat(p.y)) * size.height / 2)
    }
    func project(_ district: Int, size: CGSize) -> CGPoint {
        guard towns.indices.contains(district) else { return .zero }
        return projected(towns[district] + sky * 2.6, size: size)
    }
}

// This stream is solely for the miniature's art. It can never affect a life.
private struct Dye {
    var n: UInt64
    init(_ seed: UInt64) { n = seed }
    mutating func unit() -> Float {
        n = n &* 6364136223846793005 &+ 1442695040888963407
        return Float(n >> 40) / 16777216
    }
    mutating func between(_ a: Float, _ b: Float) -> Float { a + (b-a) * unit() }
    mutating func one(_ colors: [Int]) -> Int { colors[Int(unit() * Float(colors.count))] }
}

private func tint(_ hex: Int) -> P {
    P(Float((hex >> 16) & 255), Float((hex >> 8) & 255), Float(hex & 255)) / 255
}
private func lerp(_ p: P, _ q: P, _ t: Float) -> P { p + (q - p) * t }
private struct Grain {
    let position: Q // xyz + material
    let normal: Q   // xyz + local occlusion
    let color: Q
}
private struct Instance {
    var shift = Q(0, 0, 0, 1) // offset + scale
    var dye = Q(1, 1, 1, 0) // multiplier + yaw
    var pulse = Q.zero // walk cycle, selected, ...
}

private enum Pigment: Float {
    case matte = 0, lawn, leaf, water, glass, coat, bootA, bootB, marker, pine, stone, canvas, crop, rotor, lantern
}

// Triangle batches rather than one draw per prop. A local coordinate frame
// lets the same set of primitives build cottages, mills, roofs and bridges.
private struct Plot {
    let center: P
    let radius: Float
    let district: Int
    let note: String
}

private final class Clay {
    var plots: [Plot] = []
    var data: [Grain] = []
    var origin = P.zero
    var right = east, front = south
    func frame(_ p: P = .zero, _ heading: P = south) {
        origin = p
        front = normalize(P(heading.x, 0, heading.z))
        right = cross(sky, front)
    }
    func world(_ p: P) -> P { origin + right*p.x + sky*p.y + front*p.z }
    func face(_ a: P, _ b: P, _ c: P, _ col: P, _ m: Pigment = .matte, _ ao: Float = 1) {
        let u = world(a), v = world(b), w = world(c)
        let raw = cross(v-u, w-u)
        if length_squared(raw) < 1e-14 { return }
        let n = Q(normalize(raw), ao), dye = Q(col, 1)
        data.append(Grain(position: Q(u, m.rawValue), normal: n, color: dye))
        data.append(Grain(position: Q(v, m.rawValue), normal: n, color: dye))
        data.append(Grain(position: Q(w, m.rawValue), normal: n, color: dye))
    }
    func quad(_ a: P, _ b: P, _ c: P, _ d: P, _ col: P, _ m: Pigment = .matte, _ ao: Float = 1) {
        face(a,b,c,col,m,ao)
        face(a,c,d,col,m,ao)
    }
    // p is the bottom center
    func box(_ p: P, _ x: Float, _ h: Float, _ z: Float, _ color: Int, _ m: Pigment = .matte) {
        let dx = east * (x/2), dz = south * (z/2), dy = sky*h
        let a = p-dx-dz, b = p+dx-dz, c = p+dx+dz, d = p-dx+dz
        let col = tint(color)
        quad(a, a+dy, b+dy, b, col, m, 0.97)
        quad(b, b+dy, c+dy, c, col, m, 0.97)
        quad(c, c+dy, d+dy, d, col, m, 0.97)
        quad(d, d+dy, a+dy, a, col, m, 0.97)
        quad(d+dy, c+dy, b+dy, a+dy, col, m)
        if p.y > 0.03 { quad(a,b,c,d,col,m,0.72) }
    }
    func round(_ p: P, _ r: Float, _ top: Float, _ h: Float, _ count: Int,
               _ color: Int, _ material: Pigment = .matte, _ phase: Float = 0) {
        let col = tint(color)
        func arm(_ i: Int) -> P {
            let a = phase + Float(i % count) * (.pi * 2) / Float(count)
            return P(sin(a), 0, cos(a))
        }
        for i in 0..<count {
            let a = arm(i), b = arm(i+1)
            let high = p + sky*h
            let u = p + r*a, v = p + r*b, w = high + top*b, t = high + top*a
            face(u,v,w,col,material)
            if top > 0 {
                face(u,w,t,col,material)
                face(t,w,high,col,material)
            }
            if p.y > 0.02 { face(v,u,p,col,material,0.64) }
        }
    }
    func rock(_ p: P, _ r: Float, _ h: Float, _ color: Int, _ m: Pigment = .stone) {
        let col = tint(color), peak = p + P(r * 0.13,h,-r * 0.09)
        func corner(_ i: Int, _ band: Int) -> P {
            let angle = Float(i%6) * (.pi/3) + Float(band) * 0.52
            return p + P(cos(angle) * r, h * (band == 0 ? 0.3 : 0.73), sin(angle) * r)
        }
        for i in 0..<6 {
            let a = corner(i,0), b = corner(i+1,0), c = corner(i,1), d = corner(i+1,1)
            face(a,b,p,col,m,0.67)
            face(a,c,b,col,m,0.89)
            face(c,d,b,col,m)
            face(c,peak,d,col,m)
        }
    }
    func strip(_ a: P, _ b: P, _ halfWidth: Float, _ col: P, _ m: Pigment = .matte) {
        let d = normalize(cross(sky,b-a))*halfWidth
        quad(a-d, b-d, b+d, a+d, col,m)
    }
}

private func channel(_ x: Float) -> Float { 1.6 * sin(x * 0.213 + 0.6) - 0.8 * cos(0.082*x) }
private func bank(_ x: Float) -> Float { 2.32 + 0.47*sin(x*0.32 + 0.71) + 0.3*sin(x*0.63) }
private func elevation(_ p: P, _ phase: Float) -> Float {
    let d = max(0, max(abs(p.x)-44, abs(p.z)-25))
    let wave = sin(p.x*0.145+phase) * cos(p.z*0.11) + 0.5*sin(p.z*0.43 + p.x*0.2)
    return min(17, d * d * 0.012) * (0.86 + 0.29 * wave) * min(1, abs(p.z-channel(p.x))/14)
}
private func basin(_ seed: UInt64) -> Clay {
    let mesh = Clay()
    var rng = Dye(seed)
    let phase = Float(seed % 199) / 9
    func column(_ x: Float, _ side: Float) -> [P] {
        let edge = channel(x)+bank(x)*side
        var points = [P(x,-0.65,edge), P(x,-0.13,edge+side*0.33), P(x,0,edge+side*0.65)]
        for j in 1...46 {
            let d = Float(j) + pow(Float(max(0,j-29)), 2)*0.31
            let z = edge + side*(d + 0.65)
            var p = P(x,0,z)
            p.y = elevation(p,phase)
            points.append(p)
        }
        return points
    }
    func color(_ p: P, _ index: Int) -> P {
        if index == 0 { return tint(0xad9072) }
        if index == 1 { return tint(0xe2be84) }
        let heath = 0.5 + 0.22 * sin(phase+p.x*0.2 + p.z*0.45) + 0.22*cos(p.x*0.09-p.z*0.17)
        let meadow = lerp(tint(0x78ac74),tint(0xc8cd76),heath)
        let dark = lerp(meadow,tint(0x4b7566),min(1,p.y/8))
        if p.y > 16 { return tint(0xe3e5ce) }
        return lerp(dark, tint(0x756f62), min(1,max(0,(p.y-8)/7)))
    }
    for side: Float in [-1,1] {
        var previous: [P]?
        for i in -82...82 {
            let u = Float(max(0,abs(i)-58))
            let x = Float(i) + u*u * Float(i.signum()) * 0.13
            let points = column(x,side)
            if let last = previous {
                for j in 0..<(points.count-1) {
                    let a = last[j], b = points[j], c = points[j+1], d = last[j+1]
                    let col = color(a,j)
                    let m: Pigment = j < 2 || a.y > 8 ? .stone : .lawn
                    mesh.face(a,b,c,col*rng.between(0.95,1.04),m)
                    mesh.face(a,c,d,col*rng.between(0.95,1.04),m)
                }
            }
            previous = points
        }
    }
    // Water runs beneath the banks. The shore itself is a sloping mesh.
    mesh.quad(P(-150,-0.29,-7),P(-150,-0.29,7),P(150,-0.29,7),P(150,-0.29,-7),tint(0x3aabb8),.water)
    for _ in 0..<340 {
        let x = rng.between(-53,53)
        if [-31,1,30].contains(where:{abs(Float($0)-x) < 1.2}) { continue }
        let z = channel(x) + (bank(x)+rng.between(-0.15,0.46)) * (rng.unit() < 0.5 ? 1 : -1)
        let r = rng.between(0.08,0.38)
        mesh.rock(P(x,-0.4,z),r,r*1.42,rng.one([0xaa987e,0x918b7b,0xdfca9d]))
    }
    // A little roughness picked up by the long shadows along the water.
    for _ in 0..<1020 {
        let x = rng.between(-51,51)
        if [-31,1,30].contains(where:{abs(Float($0)-x) < 1.1}) { continue }
        let z = channel(x)+(bank(x)+rng.between(0.71,1.44))*(rng.unit() < 0.5 ? 1 : -1)
        let p = P(x,0,z), col = tint(rng.one([0x65994d,0x94a253,0x92864d]))
        mesh.face(p-east*0.07,p+east*0.06,p+sky*rng.between(0.1,0.55)+east*0.06,col,.leaf)
    }
    return mesh
}

private func treeShape(_ kind: Int) -> Clay {
    let b = Clay()
    b.round(P.zero,0.092,0.05,1.24,5,0x6f4c32)
    switch kind {
    case 0:
        b.round(P(0,0.48,0),0.66,0,1.38,7,0x235c4d,.pine)
        b.round(P(0,1.0,0),0.55,0,1.19,7,0x2a7255,.pine,0.25)
        b.round(P(0,1.47,0),0.38,0,1.01,6,0x45815d,.pine)
    case 1:
        b.rock(P(0,0.69,0),0.72,1.75,0x699c47,.leaf)
        b.rock(P(0.5,0.61,0),0.44,1.08,0x90ae4e,.leaf)
        b.rock(P(-0.36,0.83,-0.14),0.53,1.23,0x87ae49,.leaf)
    default:
        b.rock(P(0,0.54,0),0.41,2.04,0x497e47,.leaf)
        b.rock(P(0.09,1.47,0),0.33,1.72,0x60954d,.leaf)
    }
    return b
}

private struct Grove {
    var instances = [[Instance](),[Instance](),[Instance]()]
    mutating func append(_ kind: Int, _ p: P, _ height: Float, _ rng: inout Dye) {
        let value = rng.between(0.8,1.16)
        let color = P(value*rng.between(0.9,1.23),value,value*rng.between(0.84,1.18))
        instances[kind].append(Instance(shift: Q(p,height), dye: Q(color,rng.between(0,6.28))))
    }
    mutating func hills(_ seed: UInt64) {
        var r = Dye(seed &+ 247)
        let phase = Float(seed % 199) / 9
        for _ in 0..<3400 {
            let x = r.between(-79,79), z = r.between(-62,62)
            if abs(z) < 25 && abs(x) < 45 || abs(z-channel(x)) < 4.5 { continue }
            var p = P(x,0,z)
            p.y = elevation(p,phase)-0.12
            if p.y > 12 { continue }
            if sin(x*0.3+phase)+cos(z*0.25)+r.unit() < -0.24 { continue }
            append(r.unit() < 0.8 ? 0 : 1,p,r.between(0.6,1.63),&r)
        }
    }
    mutating func local(_ district: District, _ seed: UInt64) {
        let center = towns[district.id], sign: Float = district.id < 3 ? -1 : 1
        var r = Dye(seed &+ UInt64(751 + district.id))
        for _ in 0..<max(0, district.forest*3) {
            let p = center + P(r.between(-14.2,14.2),0,r.between(-10,10)*sign)
            if abs(p.z-channel(p.x)) < bank(p.x)+1.43 || abs(p.z)>=25 || abs(p.x)>=45 {continue}
            if abs(p.x-center.x)<1.05 || length(p-center)<8.73 { continue }
            let far = (p.z-center.z) * sign
            if far > 2 && abs(p.x-center.x) > 7.8 { continue } // farm plots
            if abs(p.z-center.z) < 2.95 { continue } // through roads
            if sin(p.x*0.55 + p.z*0.3) + cos(p.z*0.47) < -0.65 {continue}
            append(r.one([0,1,1,1,2,2]),p,r.between(0.46,1.1),&r)
        }
    }
}

private let crossRoads: [(Int,Int)] = [(0,1),(1,2),(3,4),(4,5),(0,3),(2,5),(1,4)]
private func causeway(_ x: Float, _ z: Float) -> P {
    let d = abs(channel(x)-z), width = bank(x)
    return P(x,max(0, min(0.44,(width+2.25-d)*0.17)),z)
}
private func roadPath(_ a: Int, _ b: Int) -> [P] {
    if a == b { return [towns[a]] }
    if abs(a-b) == 3 {
        let start = towns[a], end = towns[b]
        let mid = channel(start.x), width = bank(start.x)
        let dz: Float = a < b ? 1 : -1
        return [start] + [-width-2.25,-width,0,width,width+2.25].map { causeway(start.x,mid+dz*$0) } + [end]
    }
    let u = towns[a], v = towns[b]
    let ab = normalize(v-u)
    let offset = (min(a,b) % 2 == 0 ? 1.0 : -1.0) as Float
    return [u,u+ab*7.8,lerp(u,v,0.49)+south*offset,v-ab*7.8,v]
}
private func road(_ builder: Clay, _ a: Int, _ b: Int) {
    let path = roadPath(a,b)
    var rng = Dye(UInt64(a+b+3))
    for (u,v) in zip(path,path.dropFirst()) {
        let direction = normalize(v-u), lean = normalize(cross(sky,direction))
        let start = u - direction * 0.09, end = v + direction*0.09
        let lifted = max(u.y,v.y) > 0.1
        let bump = sky * (lifted ? Float(0.038) : 0.012)
        if lifted {
            for side: Float in [-1,1] {
                let p = start+lean*side*0.64, q = end+lean*side*0.64
                let post = sky * 0.52
                builder.quad(p,q,q-post,p-post,tint(0x987657))
                builder.strip(p+post,q+post,0.047,tint(0x573226))
                builder.quad(p+post,q+post,q+post*0.84,p+post*0.84,tint(0x74402b))
                let count = max(2,Int(length(v-u)/0.75))
                for j in 0..<count {
                    let t = Float(j)/Float(count)
                    builder.box(lerp(p,q,t),0.083,0.56,0.083,0x68402a)
                }
            }
            builder.box(u - sky*1.26,1.14,1.21,0.51,0xaa9673)
        }
        builder.strip(start+bump,end+bump,0.64,tint(lifted ? 0x876247 : 0xb29560))
        builder.strip(start+bump+sky*0.006,end+bump+sky*0.006,0.53,tint(lifted ? 0xba8453 : 0xecd099))
        if lifted {
            let n = Int(length(end-start)/0.19)
            for k in 0..<n {
                let p = lerp(start,end,Float(k)/Float(n)) + bump + sky*0.012
                builder.strip(p+lean*0.59,p-lean*0.59,0.011,tint(0x8c6746))
            }
        } else {
            for _ in 0..<Int(length(v-u)*4) {
                let p = lerp(u,v,rng.unit())+lean*rng.between(-0.49,0.49)
                builder.strip(p+sky*0.021,p+sky*0.021+direction*rng.between(0.045,0.18),0.021,tint(0xc1a875))
            }
        }
    }
}

private extension Clay {
    // Pitched shake roof with gable faces, projecting eaves and a ridge cap.
    func roof(_ y: Float, _ width: Float, _ depth: Float, _ rise: Float, _ color: Int, _ wall: Int) {
        let w = width/2 + 0.115, d = depth/2 + 0.105
        let ridgeBack = P(0,y+rise,-d), ridgeFront = P(0,y+rise,d)
        for side: Float in [-1,1] {
            let cornerA = P(w*side,y,-d), cornerB = P(w*side,y,d)
            quad(cornerA,cornerB,ridgeFront,ridgeBack,tint(color))
            let z = side * depth/2
            face(P(-width/2,y,z),P(width/2,y,z),P(0,y+rise,z),tint(wall))
            box(P(side*w,y-0.06,0),0.045,0.081,d*2,0x703f34)
        }
        box(P(0,y+rise-0.014,0),0.065,0.055,d*2,0x874636)
    }
    func cottage(_ seed: UInt64, stories: Int, accent: Int, workshop: Bool, school: Bool) {
        var r = Dye(seed)
        let wall = r.one([0xffdfae,0xf3eccf,0xf7d196,0xe8ba89,0xf2e6c9,0xe7d4ba])
        let tile = workshop ? 0x4f6876 : (school ? 0x368a89 : r.one([0xb84930,0xbb5734,0xde8245,accent,accent,accent,accent]))
        let w = school || workshop ? 1.38 : r.between(1.05,1.37)
        let d = workshop ? 1.37 : r.between(1.07,1.37)
        let h = 0.85 * Float(stories) + 0.17
        box(.zero,w+0.1,0.14,d+0.1,0x9b8268)
        box(P(0,0.14,0),w,h-0.13,d,wall)
        roof(h,w,d,r.between(0.49,0.78),tile,wall)
        let wood = 0x784537
        box(P(0,0.09,d/2+0.01),0.3,0.59,0.06,wood)
        box(P(0,0,d/2+0.12),0.39,0.12,0.23,0xb59974)
        for i in 0..<stories {
            let y = 0.36 + Float(i)*0.85
            for k: Float in [-1,1] {
                let x = k * w * 0.307
                for side: Float in [-1,1] {
                    let z = (d/2 + 0.013)*side
                    box(P(x,y,z),0.225,0.31,0.031,0x395264,.glass)
                    box(P(w/2*side,y,k*0.31*d),0.049,0.29,0.23,0x395368,.glass)
                    box(P(x,y-0.048,z),0.277,0.044,0.076,wood)
                }
                box(P(k*(w/2-0.038),0.12,d/2),0.074,h-0.12,0.054,wood)
            }
            if i > 0 { box(P(0,y-0.21,0),w+0.055,0.07,d+0.055,wood) }
        }
        if school {
            box(P(-0.43,h-0.23,-0.3),0.58,1.47,0.58,0xf7ebc2)
            round(P(-0.43,h+1.24,-0.3),0.53,0,0.87,4,0x266662,.matte,.pi/4)
            box(P(-0.43,h+0.73,0),0.18,0.31,0.043,0x294646,.glass)
            box(P(-0.43,h+2,-0.3),0.035,0.57,0.035,wood)
            box(P(-0.24,h+2.36,-0.3),0.37,0.21,0.035,0xf3a038,.canvas)
        } else if workshop {
            for x: Float in [-0.41,0.41] {
                let wall = 0xa65744
                round(P(x,h-0.07,-0.47),0.21,0.154,1.1,8,wall)
                round(P(x,h+1.03,-0.47),0.193,0.193,0.11,8,0x693d36)
            }
            box(P(0,0.69,d/2+0.19),1.1,0.086,0.41,0x467380)
        } else if r.unit() > 0.23 {
            box(P(0.31,h-0.16,-0.32),0.174,0.91,0.19,0xb27255)
            box(P(0.31,h+0.7,-0.32),0.23,0.102,0.235,0x654135)
        }
    }
}

private struct Hamlet: Equatable {
    let id: Int
    let housing: Int, workshops: Int, schools: Int, farmers: Int, fertility: Int, shortage: Bool
    let seed: UInt64
    let hasMill: Bool, irrigation: Bool, steam: Bool, optics: Bool
    let banner: Int
    init(_ d: District, _ world: World) {
        id = d.id
        housing = d.housing
        workshops = d.workshops
        schools = d.schools
        fertility = d.fertility
        shortage = d.shortage > 0
        let residents = world.people.values.filter { $0.alive && $0.home == d.id }
        farmers = residents.filter { $0.job == .farmer }.count
        let known = residents.reduce(into:Set<Int>()) { $0.formUnion($1.knowledge) }
        hasMill = known.contains(1) && workshops > 0
        irrigation = known.contains(4)
        steam = known.contains(8)
        optics = known.contains(11)
        let cultures = [0,1,2,3].map { tradition in residents.filter { $0.culture == tradition }.count }
        banner = cultures.firstIndex(of:cultures.max() ?? 0) ?? 0
        seed = world.seed &+ UInt64(300001*d.id)
    }
    var wheelPosition: P {
        let x = towns[id].x + (id < 3 ? -9.33 : 9.34)
        return P(x,0.51,channel(x)+(bank(x)-0.59)*(id < 3 ? -1 : 1))
    }
    func build() -> Clay {
        let b = Clay()
        let center = towns[id]
        var rng = Dye(seed)
        let accent = [0xac3832,0x407e87,0x615b78,0x64804a,0x416380,0xd78c37][id]
        let pennant = [0x8eae3f,0xc95328,0xecad24,0x459ac2][banner]
        let tradition = World.cultures[banner]
        b.plots.append(Plot(center:center+sky*1.4,radius:1.34,district:id,
                            note:"Market square · The pennant shows a leading tradition, \(tradition)."))
        // Town green and four awnings at the edge of the open meeting place.
        b.round(center+sky*0.008,1.97,1.97,0.019,12,0xe5c58c)
        b.round(center+sky*0.031,0.56,0.56,0.14,10,0x998572)
        b.round(center+sky*0.173,0.49,0.49,0.019,10,0x50a9ae)
        // Local market silhouettes. A pennant displays the most common
        // resident tradition, using the smallest id to settle a tied count.
        let pole = [Float(3.53),5.2,4.14,3.79,4.67,4.18][id]
        switch id {
        case 0,3:
            b.round(center,0.17,0.13,1.54,7,0x865536)
            b.rock(center+sky*0.86,0.68,1.19,0x639b3c,.leaf)
            b.rock(center+sky*1.31,0.61,id == 0 ? 1.3 : 1.95,id == 0 ? 0xa8ba36 : 0x468950,.leaf)
        case 1,4:
            let height = pole - 1.86
            b.round(center,0.42,0.33,height,8,0xffdbab)
            b.round(center+sky*(height-0.77),0.42,0.42,0.1,8,0x8d4f37)
            b.round(center+sky*(height-0.6),0.355,0.355,0.48,8,0xffd578,.lantern)
            b.round(center+sky*height,0.66,0.064,1.02,8,accent)
        case 2:
            b.round(center,0.43,0.33,1.85,6,0xc49767)
            b.round(center+sky*1.85,0.64,0.54,0.42,6,0x827063)
            b.round(center+sky*2.26,0.52,0,0.84,6,accent)
        default:
            b.round(center,0.29,0.24,1.57,9,0xffd3a2)
            b.rock(center+sky*1.32,0.54,1.32,0xe49131,.matte)
            b.round(center+sky*2.29,0.34,0,0.82,9,0xc6753e)
        }
        b.round(center+sky*1.28,0.047,0.042,pole-1.28,6,0x663e2b)
        b.box(center+P(0.51,pole-0.55,0),1.02,0.493,0.036,pennant,.canvas)
        b.rock(center+P(0,pole-0.012,0),0.093,0.147,0xfcc54f,.matte)
        for k in 0..<4 {
            let sx: Float = k%2 == 0 ? -1 : 1, sz: Float = k < 2 ? -1 : 1
            let p = center+P(0.88*sx,0,sz*0.88)
            b.frame(p,center-p)
            b.box(.zero,0.62,0.3,0.31,0xae7143)
            for m in 0..<5 {
                b.box(P((Float(m)-2)*0.145,0.64,0),0.145,0.061,0.57,m%2 == 0 ? accent : 0xffedc3)
            }
            for x: Float in [-0.25,0.25] { b.box(P(x,0,0),0.043,0.66,0.043,0x87582b) }
        }
        b.frame()
        let eastSlope = id%3 != 2 ? (towns[id+1].z-center.z)/(towns[id+1].x-center.x) : 0
        let westSlope = id%3 != 0 ? (towns[id-1].z-center.z)/(towns[id-1].x-center.x) : 0
        func site(_ x: Float, _ z: Float) -> P {
            center + P(x,0,z + (x >= 0 ? eastSlope : westSlope)*x)
        }
        for sign: Float in [-1,1] {
            b.strip(center+sky*0.021,center+sky*0.021+south*sign*7.42,0.4,tint(0xe9c88c))
            let v = site(sign*4.39,0)+sky*0.024
            b.strip(v-south*6.69,v+south*6.69,0.294,tint(0xd7bc82))
            let p = site(0,sign*4.29)+sky*0.026
            b.strip(site(-7.96,sign*4.29)+sky*0.026,p,0.314,tint(0xd7bc82))
            b.strip(p,site(7.96,sign*4.29)+sky*0.026,0.314,tint(0xd7bc82))
            if (sign == 1 && id%3 == 2) || (sign == -1 && id%3 == 0) {
                b.strip(center+sky*0.023,site(sign*8.31,0)+sky*0.023,0.44,tint(0xe2c88d))
            }
        }
        // Slots are permanently reserved for each use, so opening one school
        // won't permute every unrelated building in the district.
        // Building lots have a stable, district-specific growth order.
        var order: [(key:Int, cost: Float)] = []
        let expansion = Float(id) * 2.31 + Float(seed%100) / 100
        let lots = [(0,0),(1,0),(0,1),(1,1),(2,0),(0,2),(2,1),(1,2),(2,2),(3,0),(3,1),(3,2)]
        for (slot,coord) in lots.enumerated() where ![6,9,11].contains(slot) {
            for k in 0..<4 {
                if (slot == 0 && k == 0) || (slot == 2 && k == 3) || (slot == 4 && k == 1) { continue }
                let sx: Float = k%2 == 0 ? -1 : 1, sz: Float = k < 2 ? -1 : 1
                let x = sx * (Float(coord.0)+0.64), z = sz * (Float(coord.1)+0.64)
                let influence = (sin(expansion)*x+cos(expansion)*z) * 0.46
                let siteCost = hypot(x,z) + influence + rng.between(-0.49,0.49)
                order.append((slot*4+k,siteCost))
            }
        }
        order.sort { $0.cost < $1.cost }
        var academy = 0, shop = 0
        for (slot,coord) in lots.enumerated() {
            for k in 0..<4 {
                let col = coord.0, row = coord.1
                let sx: Float = k%2 == 0 ? -1 : 1, sz: Float = k<2 ? -1 : 1
                let x = [Float(1.74),3.37,5.57,7.36][col] * sx
                let z = [Float(1.82),3.42,5.58][row] * sz
                let p = site(x,z)+P(rng.between(-0.068,0.068),0,rng.between(-0.06,0.06))
                let heading = row == 0 ? -south*sz : (row == 1 ? south*sz : -south*sz)
                let siteSeed = seed &+ UInt64(88*slot+k)
                let school = (slot == 0 && k == 0) || (slot == 2 && k == 3) || (slot == 4 && k == 1)
                let workshop = slot == 6 || slot == 9 || slot == 11
                var floors = 1 + (rng.unit() < 0.29 ? 1 : 0)
                let face = normalize(heading+east*rng.between(-0.14,0.14))
                var open = false
                if school {
                    academy += 1
                    open = academy > schools
                    floors = 2
                } else if workshop {
                    shop += 1
                    open = shop > workshops
                    floors = shop+12 <= workshops ? 2 : 1
                } else {
                    let rank = order.firstIndex(where: { $0.key == slot*4+k }) ?? 0
                    open = rank*4 >= housing
                    if (rank+33)*4 < housing { floors += 1 }
                }
                if open {
                    if siteSeed % 5 != 0 {
                        let h: Float = siteSeed % 3 == 0 ? 1.9 : 1.23
                        b.frame(p,face)
                        b.round(.zero,0.077,0.043,0.66,5,0x7e533b)
                        b.rock(P(0,0.43,0),0.44,h,id == 0 ? 0x76a042 : 0x529154,.leaf)
                        if siteSeed % 2 == 0 {
                            b.rock(P(-0.32,0,0.3),0.29,0.48,0x87b14b,.leaf)
                            b.rock(P(-0.44,0,0.55),0.16,0.25,0x82a848,.leaf)
                        }
                    }
                    continue
                }
                let detail: String
                if school {
                    detail = "School · \(schools) in this district." + (optics ? " A resident knows optics." : "")
                } else if workshop {
                    detail = "Workshop · \(workshops) in this district." + (steam ? " A resident knows steam power." : "")
                } else {
                    detail = "Homes · The district has room for \(housing) people."
                }
                b.plots.append(Plot(center:p+sky*(Float(floors)*0.59+0.18),radius:0.97,district:id,note:detail))
                b.frame(p,face)
                b.cottage(siteSeed,stories: floors,accent: accent,workshop: workshop,school: school)
                if steam && workshop {
                    b.round(P(0,1,-0.33),0.19,0.13,2.86,9,0x9b5942)
                    b.round(P(0,3.68,-0.33),0.15,0.15,0.19,9,0xf3e1b7)
                }
                if optics && school {
                    b.round(P(0.31,1.9,0.26),0.36,0.36,0.89,10,0xf4e8c6)
                    b.rock(P(0.31,2.64,0.26),0.43,0.63,0x4d948a,.matte)
                }
            }
        }
        let sign: Float = id < 3 ? -1 : 1
        if hasMill {
            let axle = wheelPosition
            b.plots.append(Plot(center:axle+sky*0.6+south*sign*1.1,radius:1.64,district:id,
                                note:"Watermill · A resident knows the waterwheel and the district has a workshop."))
            b.frame(axle+south*sign*1.46-sky*0.35, south*sign)
            b.box(P(0,-0.83,0),1.87,0.84,2.05,0x846548)
            b.box(P(0,0,0),2.0,0.11,2.26,0xd0a168)
            b.cottage(seed &+ 38,stories:2,accent: accent,workshop:false,school:false)
            b.box(P(0,0.26,-0.89),0.18,0.17,1.4,0x624430)
        }
        // Street lanterns stand on the corners of the market.
        for side: Float in [-1,1] {
            for end: Float in [-1,1] {
                b.frame(site(side*4.67,end*0.64))
                b.round(.zero,0.048,0.039,0.87,6,0x49382f)
                b.box(P(0,0.82,0),0.18,0.29,0.18,0xffe589,.lantern)
                b.round(P(0,1.11,0),0.21,0,0.23,4,0x4d4534,.matte,.pi/4)
            }
        }
        for i in 0..<min(4,(farmers+2)/3) {
            let side: Float = (i+id)%2 == 0 ? -1 : 1
            let fieldX = side * rng.between(10.95,11.48)
            let fieldZ = sign * ((i<2 ? Float(4.29) : 8.44)+rng.between(-0.17,0.17))
            let p = site(fieldX,fieldZ)
            let harvest = shortage ? " A food shortage was recorded." : ""
            b.plots.append(Plot(center:p,radius:1.88,district:id,
                                note:"Cropland · \(farmers) farmers, \(fertility) fertility.\(harvest)"))
            b.frame(p,normalize(P(rng.between(-0.18,0.18),0,sign)))
            let stalks = [0x99ad46,0xf2c354,0xb58536,0x91b550,0xd79b4f,0xeaaf45]
            let value = shortage ? 0x956f3a : stalks[(id+i*3)%6]
            let length = rng.between(2.48,3.69), breadth = rng.between(3.05,4.45)
            let shear = rng.between(-0.7,0.7), slant = rng.between(-0.57,0.57)
            let rows = max(8,Int(breadth*3))
            func furrow(_ x: Float, _ end: Float) -> P {
                P(x * breadth + shear * end,0.034, length * end + slant * x)
            }
            b.quad(furrow(-0.5,-0.5),furrow(-0.5,0.5),furrow(0.5,0.5),furrow(0.5,-0.5),tint(0x98643e))
            for j in 0..<rows {
                let x = (Float(j)+0.5)/Float(rows)-0.5
                let q = furrow(x,-0.495), r = furrow(x,0.495)
                let offset = sky * rng.between(0.043,0.079)
                let col = tint(value) * rng.between(0.92,1.13)
                b.strip(q+offset,r+offset,breadth/Float(rows)*0.41,col,.crop)
                for side: Float in [-1,1] {
                    let delta = east*(breadth/Float(rows)*0.41*side)
                    b.quad(q+delta,q+offset+delta,r+offset+delta,r+delta,col*0.71,.crop)
                }
            }
            if irrigation { b.strip(furrow(-0.54,-0.5),furrow(-0.54,0.5),0.095,tint(0x61acc0)) }
            let a = furrow(0.5,-0.5), c = furrow(0.5,0.5)
            b.strip(a+sky*0.28,c+sky*0.28,0.039,tint(0xe7be83))
            for f: Float in [0,0.5,1] { b.box(lerp(a,c,f),0.08,0.35,0.08,0x8b5b32) }
            if (id+i)%3 == 0 {
                b.round(P(-0.7,0.04,0.42),0.48,0.33,0.69,9,0xe5b754)
                b.round(P(-0.7,0.73,0.42),0.34,0,0.23,9,0xffce68)
                b.box(P(-0.7,0.84,0.42),0.067,0.34,0.065,0x986032)
            }
        }
        return b
    }
}

// One invisible path per itinerary. The simulation supplies the destination,
// while this annual vignette supplies interpolation and time-of-day only.
private struct Itinerary {
    let path: [P]
    let length: Float
    init(_ a: Int, _ b: Int, _ bridge: Bool, localSide: Float) {
        var trail = [towns[a]]
        if a == b {
            let along = (a%3 == 2 ? -1 : 1) as Float
            let adjacent = a + Int(along)
            var p = towns[a] + normalize(towns[adjacent]-towns[a])*4.36
            trail.append(p)
            p.z += localSide*4.28
            trail.append(p)
            trail.append(towns[a]+south*4.28*localSide)
            trail.append(towns[a])
        } else {
            var queue = [[a]], seen: Set<Int> = [a]
            while let chain = queue.first {
                queue.removeFirst()
                guard let last = chain.last else {break}
                if last == b {
                    for (u,v) in zip(chain,chain.dropFirst()) { trail.append(contentsOf: roadPath(u,v).dropFirst()) }
                    break
                }
                for (u,v) in crossRoads where bridge || u != 1 || v != 4 {
                    if u != last && v != last { continue }
                    let next = u == last ? v : u
                    if seen.insert(next).inserted { queue.append(chain+[next]) }
                }
            }
        }
        self.path = trail
        self.length = zip(trail,trail.dropFirst()).reduce(Float(0)) { $0+distance($1.0,$1.1) }
    }
    func pose(_ offset: Float, _ lane: Float) -> (P,Float) {
        let x = offset.truncatingRemainder(dividingBy:max(0.01,2*length))
        var d = min(x,2*length-x)
        for (a,b) in zip(path,path.dropFirst()) {
            let len = distance(a,b)
            if d <= len {
                let dir = (x>length ? -1 as Float : 1) * (b-a)/len
                var p = lerp(a,b,d/len) + cross(sky,dir)*lane + sky*0.062
                // Leave space around the central plinth.
                for plaza in towns where distance_squared(p,plaza)<0.58 {
                    let spread = P(p.x-plaza.x,0,p.z-plaza.z)
                    if length_squared(spread) > 0.00001 {
                        p = plaza + normalize(spread)*(0.61+lane*0.44) + sky*p.y
                    }
                }
                return (p,atan2(dir.x,dir.z))
            }
            d -= len
        }
        return (path[0]+sky*0.062,0)
    }
}

private struct Citizen {
    let id: Int
    let itinerary: Int
    let offset, speed, lane, size: Float
    let coat: P
    init(_ p: Person, year: Int) {
        id = p.id
        var r = Dye(UInt64(truncatingIfNeeded: p.id))
        let origin = p.routeOrigin ?? p.home
        itinerary = origin*7 + (origin == p.route && r.unit() < 0.5 ? 6 : p.route)
        offset = r.unit()
        speed = r.between(0.78,1.23)
        lane = r.between(0.083,0.28)
        size = r.between(0.84,1.12) * (p.age(year) < 12 ? 0.67 : 1)
        switch p.job {
        case .farmer: coat = tint(0xe9a12d)
        case .maker: coat = tint(0xb7492e)
        case .teacher: coat = tint(0x0d7771)
        case .merchant: coat = tint(0x93456b)
        case .scholar: coat = tint(0x40589c)
        case .child: coat = tint(0x72b6c1)
        }
    }
    func instance(_ t: Float, _ path: Itinerary, selected: Bool) -> Instance {
        let d = offset*path.length*2 + t*speed
        let (p,yaw) = path.pose(d,lane)
        return Instance(shift: Q(p,size),dye: Q(coat,yaw),pulse: Q(sin(d*17),selected ? 1 : 0,0,0))
    }
}
private func walker() -> Clay {
    let b = Clay()
    b.box(P(-0.042,0,0),0.07,0.154,0.087,0x402e2d,.bootA)
    b.box(P(0.042,0,0),0.07,0.154,0.087,0x402e2d,.bootB)
    b.round(P(0,0.132,0),0.117,0.09,0.209,7,0xffffff,.coat)
    b.box(P(0,0.346,0),0.14,0.13,0.131,0xd79c6e)
    b.box(P(0,0.44,0),0.17,0.061,0.151,0x543526)
    b.box(P(0,0.343,-0.058),0.139,0.1,0.051,0x543526)
    b.box(P(-0.106,0.185,0),0.054,0.134,0.06,0xefd9ad,.bootB)
    b.box(P(0.106,0.185,0),0.054,0.134,0.06,0xefd9ad,.bootA)
    return b
}
private func paddleWheel() -> Clay {
    let b = Clay()
    func spoke(_ i: Int, _ r: Float, _ depth: Float) -> P {
        let angle = Float(i) * .pi/8
        return P(cos(angle)*r,sin(angle)*r,depth)
    }
    for i in 0..<16 {
        let a = spoke(i,0.96,-0.25), c = spoke(i,0.96,0.25)
        let d = spoke(i,0.74,0.25), e = spoke(i,0.74,-0.25)
        b.quad(a,c,d,e,tint(0xd7a263),.rotor)
        for z: Float in [-0.24,0.24] {
            let edge = spoke(i,0.84,z)
            let next = spoke(i+1,0.84,z)
            b.quad(edge,next,spoke(i+1,0.735,z),spoke(i,0.735,z),tint(0x6f4028),.rotor)
            if i % 2 == 0 {
                let delta = spoke(i+4,0.032,0)
                let hub = P(0,0,z)
                b.quad(hub-delta,hub+delta,edge+delta,edge-delta,tint(0x5a361f),.rotor)
            }
        }
    }
    return b
}
private func targetRing() -> Clay {
    let b = Clay()
    func point(_ i: Int, _ r: Float) -> P {
        let a = Float(i) * .pi / 32
        return P(cos(a)*r,0.075,sin(a)*r)
    }
    for i in 0..<64 {
        b.quad(point(i,1.12),point(i+1,1.12),point(i+1,1),point(i,1),tint(0x25312f),.marker)
        b.quad(point(i,1),point(i+1,1),point(i+1,0.75),point(i,0.75),tint(0xfff1a3),.marker)
    }
    return b
}

private let atlasMetal = """
#include <metal_stdlib>
using namespace metal;
struct Vertex { float4 position, normal, color; };
struct Actor { float4 shift, dye, pulse; };
struct Scene { float4x4 view, light; float4 sun, clock, frame; };
struct Fragment {
    float4 position [[position]];
    float3 world;
    float3 n;
    float3 pigment;
    float kind [[flat]];
};

vertex Fragment miniature(uint vid [[vertex_id]], uint iid [[instance_id]],
                         device const Vertex *mesh [[buffer(0)]],
                         device const Actor *actors [[buffer(1)]],
                         constant Scene &s [[buffer(2)]]) {
    Vertex v = mesh[vid];
    Actor a = actors[iid];
    float3 p = v.position.xyz;
    float3 c = v.color.rgb;
    float kind = v.position.w;
    float time = s.clock.x;
    float2 h = float2(cos(a.dye.w),sin(a.dye.w));
    float2x2 rot = float2x2(h.x,-h.y,h.y,h.x);
    if (kind==6 || kind==7) {
        float swing = a.pulse.x*(kind==6 ? 1.0f : -1.0f);
        p.z += swing*0.059;
        p.y += max(0.f, swing*0.026);
    }
    if (kind==2 || kind==9) {
        p.x += sin(time * 1.43 + a.shift.x*0.7 + a.shift.z*0.4) * p.y * 0.022;
        c *= a.dye.xyz;
    }
    if (kind==13) {
        float2 dir = float2(cos(time*0.82),sin(time*0.82));
        float2x2 rotor = float2x2(dir.x,dir.y,-dir.y,dir.x);
        p.xy = rotor * p.xy;
        v.normal.xy = rotor * v.normal.xy;
    }
    if (kind==11) p.z += sin(time*4 + p.x*4)*0.042;
    if (kind==5) c = mix(a.dye.rgb,float3(1,0.93,0.42),a.pulse.y);
    p.xz = rot * p.xz;
    p = p * a.shift.w + a.shift.xyz;
    float3 n = v.normal.xyz;
    n.xz = rot * n.xz;
    Fragment f;
    f.position = s.view * float4(p, 1);
    f.world = p; f.n = n; f.pigment = c*v.normal.w; f.kind = kind;
    return f;
}

float softShadow(depth2d<float> shadow, float4 light, float ndotl) {
    constexpr sampler pc(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float2 uv = light.xy * float2(0.5,-0.5) + 0.5;
    if (any(uv<0.001) || any(uv>0.999)) return 1;
    float z = light.z - (0.000066 + (1.0-ndotl)*0.00018);
    float w = 0;
    for (int i=-1;i<=1;i++) {
        for (int j=-1;j<=1;j++) {
            w += shadow.sample_compare(pc, uv + float2(i,j)*0.00038, z);
        }
    }
    return w/9;
}
float hash(float2 p) {
    float3 t = fract(p.xyx * float3(0.1031,0.1030,0.0973));
    t += dot(t,t.yzx+33.33);
    return fract((t.x+t.y)*t.z);
}
fragment float4 lightbox(Fragment f [[stage_in]], constant Scene &s [[buffer(2)]],
                         depth2d<float> shadows [[texture(0)]]) {
    float3 n = f.n;
    if (n.y < -0.08 && (f.kind==1 || f.kind==3 || f.kind==10 || f.kind==0)) n = -n;
    float3 c = f.pigment;
    float3 p = f.world;
    float day = s.clock.y, season = s.clock.z, t = s.clock.x;
    float ndotl = saturate(dot(n,s.sun.xyz));
    float vis = softShadow(shadows,s.light*float4(p,1),ndotl);
    float2 uv = f.position.xy / s.frame.xy;
    if (f.kind==8) return float4(c,1);
    if (f.kind==1 || f.kind==2 || f.kind==9 || f.kind==12) {
        float warmth = hash(floor(p.xz*0.41));
        if (season==0) c *= float3(0.94,1.09,1.08);
        if (season==2 && f.kind==2) c = mix(float3(0.75,0.26,0.09),float3(1,0.74,0.18),warmth)*max(0.41,c.g*1.35);
        if (season==2 && f.kind==1) c *= float3(1.16,0.94,0.83);
        if (season==3) c = mix(c,float3(0.93,0.96,1),f.kind==1 ? 0.92 : saturate(n.y+0.22));
    } else if (season==3 && n.y > 0.56 && f.kind==0 && p.y > 0.87) {
        c = mix(c,float3(0.89,0.92,1),0.82);
    }
    // Broad moving bands of sun between clouds.
    float cloud = saturate(0.87 + 0.16*sin(p.x*0.16+p.z*0.13+t*0.091) + 0.11*cos(p.z*0.29-t*0.07));
    float3 sky = mix(float3(0.19,0.29,0.47),float3(0.64,0.72,0.81),day);
    float3 sun = mix(float3(0.24,0.31,0.43),float3(0.69,0.58,0.40),day);
    float3 color = c * (sky*(0.82 + 0.18*n.y) + sun*ndotl*vis*cloud);
    if (f.kind==3) {
        float center = 1.6*sin(p.x*0.213+0.6) - 0.8*cos(0.082*p.x);
        float r = 2.32 + 0.47*sin(p.x*0.32+0.71) + 0.3*sin(p.x*0.63);
        float shore = abs(p.z-center)/r;
        float shimmer = sin(p.x*3.1+p.z*30 - t*2.4) * cos(p.z*3.5 - t*1.8 + sin(p.x*2));
        float sparkle = smoothstep(0.88,0.99,shimmer);
        float3 water = mix(float3(0.08,0.46,0.54),float3(0.39,0.82,0.77),smoothstep(0.13,1.02,shore));
        water += (shimmer*0.045 + sparkle*0.42) * vis;
        water += 0.17*smoothstep(0.94,1.13,shore);
        color = water*mix(float3(0.18,0.29,0.48),float3(1),day)*(0.71+0.29*vis);
    }
    // Amber pools around the six markets. They lend scale at night without
    // treating a settlement as a new light source in the simulation model.
    if (day<1) {
        const float2 plaza[6] = { ATLAS_PLAZAS };
        float nearest = 9999.0;
        for (int i=0;i<6;i++) {
            float2 delta = p.xz - plaza[i];
            nearest = min(nearest, dot(delta,delta));
        }
        color += float3(0.49,0.224,0.053) * c * (1-day) * exp(-0.049*nearest);
    }
    if (f.kind==14) color = mix(float3(1,0.81,0.44),color,day);
    if (f.kind==4 && day<1) {
        float lit = 0.59+0.41*hash(floor(p.xz*0.4));
        color = mix(color,lit*float3(1.44,0.96,0.44),1-day);
    }
    if (day<1 && f.kind==0 && p.y < 0.25) {
        color += (1-day)*float3(0.08,0.036,0.008)*smoothstep(0.6,0.9,c.r);
    }
    float3 fog = mix(float3(0.079,0.13,0.24),float3(0.78,0.89,0.92),day);
    float mist = smoothstep(0.505,0.621,f.position.z) * 0.58;
    color = mix(color,fog,mist);
    color *= 1.02 - 0.295 * dot(uv-0.5,uv-0.5);
    color += (hash(f.position.xy) - 0.5) * 0.014;
    return float4(saturate(color),1);
}
"""

private enum AtlasFault: LocalizedError {
    case missingMetal, resource, image
    var errorDescription: String? {
        switch self {
        case .missingMetal: return "The map needs a Metal-capable GPU."
        case .resource: return "Unable to allocate the map renderer."
        case .image: return "Unable to capture the map."
        }
    }
}
private struct Lighting {
    var view: simd_float4x4
    var light: simd_float4x4
    var sun: Q
    var clock: Q
    var frame: Q
}
private struct DrawGroup {
    let mesh: MTLBuffer, size: Int
    var actors: MTLBuffer?
    var count = 0

    init(_ device: MTLDevice, _ shape: Clay, _ instances: [Instance] = [Instance()]) throws {
        size = shape.data.count
        guard size > 0, let buffer = device.makeBuffer(bytes: shape.data, length: MemoryLayout<Grain>.stride*size, options:.storageModeShared)
        else { throw AtlasFault.resource }
        mesh = buffer
        try populate(device,instances)
    }
    mutating func populate(_ device: MTLDevice, _ instances: [Instance]) throws {
        count = instances.count
        guard count > 0 else { actors = nil; return }
        guard let buffer = device.makeBuffer(bytes: instances,length: MemoryLayout<Instance>.stride*count,options:.storageModeShared) else {throw AtlasFault.resource}
        actors = buffer
    }
    func draw(_ encoder: MTLRenderCommandEncoder) {
        guard let actors, count > 0 else {return}
        encoder.setVertexBuffer(mesh,offset: 0,index: 0)
        encoder.setVertexBuffer(actors,offset: 0,index: 1)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:size,instanceCount:count)
    }
}

private final class Miniature {
    let gpu: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState, shadowPipeline: MTLRenderPipelineState
    let depth: MTLDepthStencilState, front: MTLDepthStencilState
    let shadows: MTLTexture
    let samples: Int
    var land: DrawGroup?, streets: DrawGroup?, blocks: [DrawGroup] = []
    var trees: [DrawGroup] = []
    var footsteps: DrawGroup, rings: DrawGroup, wheels: DrawGroup
    var villages: [Hamlet] = []
    var pickedPlots: [[Plot]] = []
    var previousWorld: World?
    var hillTrees = Grove()
    var forest: [Int] = []
    var previousSeed: UInt64?, previousBridge: Bool?
    var paths: [Itinerary] = []
    var walkers: [Citizen] = []
    var picks: [(Int,P)] = []
    var person: Int?, district: Int?
    var exclusive = Set<Int>()

    init(_ device: MTLDevice) throws {
        gpu = device
        samples = device.supportsTextureSampleCount(4) ? 4 : 1
        guard let q = device.makeCommandQueue() else { throw AtlasFault.resource }
        queue = q
        let coordinates = towns.map { "float2(\($0.x),\($0.z))" }.joined(separator:", ")
        let lib = try device.makeLibrary(source:atlasMetal.replacingOccurrences(of:"ATLAS_PLAZAS",with:coordinates), options:nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name:"miniature")
        desc.depthAttachmentPixelFormat = .depth32Float
        shadowPipeline = try device.makeRenderPipelineState(descriptor:desc)
        desc.fragmentFunction = lib.makeFunction(name:"lightbox")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        desc.rasterSampleCount = samples
        pipeline = try device.makeRenderPipelineState(descriptor:desc)
        let dd = MTLDepthStencilDescriptor()
        dd.depthCompareFunction = .lessEqual
        dd.isDepthWriteEnabled = true
        guard let dp = device.makeDepthStencilState(descriptor:dd) else {throw AtlasFault.resource}
        depth = dp
        dd.depthCompareFunction = .always
        dd.isDepthWriteEnabled = false
        guard let fp = device.makeDepthStencilState(descriptor:dd) else {throw AtlasFault.resource}
        front = fp
        let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.depth32Float,width:3072,height:3072,mipmapped:false)
        sd.storageMode = .private
        sd.usage = [.shaderRead,.renderTarget]
        guard let sh = device.makeTexture(descriptor:sd) else {throw AtlasFault.resource}
        shadows = sh
        footsteps = try DrawGroup(device,walker(),[])
        wheels = try DrawGroup(device,paddleWheel(),[])
        rings = try DrawGroup(device,targetRing(),[])
        for kind in 0...2 { trees.append(try DrawGroup(device,treeShape(kind),[])) }
    }
    func update(_ world: World) throws {
        // Panning, opening inspectors and toggling lights publish UI changes
        // against the same immutable world. Value equality short-circuits
        // shared collection storage and still catches same-year branch swaps.
        if let previousWorld, previousWorld == world { return }
        if previousSeed != world.seed {
            land = try DrawGroup(gpu,basin(world.seed))
            hillTrees = Grove()
            hillTrees.hills(world.seed)
            forest.removeAll()
            previousSeed = world.seed
        }
        if previousBridge != world.bridge {
            let ways = Clay()
            for (a,b) in crossRoads where world.bridge || a != 1 || b != 4 { road(ways,a,b) }
            streets = try DrawGroup(gpu,ways)
            paths = (0..<42).map { key in
                Itinerary(key/7, key%7 == 6 ? key/7 : key%7, world.bridge, localSide: key%7 == 6 ? -1 : 1)
            }
            previousBridge = world.bridge
        }
        let canopy = world.districts.map(\.forest)
        if canopy != forest {
            var grove = hillTrees
            for d in world.districts { grove.local(d,world.seed) }
            for i in trees.indices { try trees[i].populate(gpu,grove.instances[i]) }
            forest = canopy
        }
        var refreshWheels = false
        for d in world.districts {
            let village = Hamlet(d,world)
            if d.id >= villages.count {
                let built = village.build()
                blocks.append(try DrawGroup(gpu,built))
                pickedPlots.append(built.plots)
                villages.append(village)
                refreshWheels = true
            } else if villages[d.id] != village {
                let built = village.build()
                blocks[d.id] = try DrawGroup(gpu,built)
                pickedPlots[d.id] = built.plots
                villages[d.id] = village
                refreshWheels = true
            }
        }
        if refreshWheels {
            try wheels.populate(gpu,villages.filter { $0.hasMill }.map { Instance(shift:Q($0.wheelPosition,1)) })
        }
        walkers = world.people.values.compactMap { $0.alive ? Citizen($0,year:world.year) : nil }.sorted { $0.id < $1.id }
        previousWorld = world
    }
    private func encode(_ encoder: MTLRenderCommandEncoder, _ lighting: Lighting, _ shade: Bool) {
        var scene = lighting
        if shade { scene.view = lighting.light }
        encoder.setRenderPipelineState(shade ? shadowPipeline : pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBytes(&scene,length:MemoryLayout<Lighting>.stride,index:2)
        if !shade {
            encoder.setFragmentBytes(&scene,length:MemoryLayout<Lighting>.stride,index:2)
            encoder.setFragmentTexture(shadows,index:0)
        }
        land?.draw(encoder)
        streets?.draw(encoder)
        for group in blocks { group.draw(encoder) }
        for grove in trees { grove.draw(encoder) }
        footsteps.draw(encoder)
        wheels.draw(encoder)
        if !shade {
            encoder.setDepthStencilState(front)
            rings.draw(encoder)
        }
        encoder.endEncoding()
    }
    func render(_ pass: MTLRenderPassDescriptor, size: CGSize, camera: AtlasCamera, daylight: Float,
                season: Int, time: Double) throws -> MTLCommandBuffer {
        let t = Float(time.truncatingRemainder(dividingBy:86400))
        var figures: [Instance] = [], markers: [Instance] = []
        picks.removeAll(keepingCapacity:true)
        let map = camera.matrix(size)
        let mapUnit = max(0.00001,hypot(map.columns.0.x,map.columns.2.x))
        let ringRadius = max(0.26,min(0.88,0.016/mapUnit))
        for w in walkers {
            let i = w.instance(t,paths[w.itinerary],selected:w.id == person)
            let p = P(i.shift.x,i.shift.y,i.shift.z)
            figures.append(i)
            picks.append((w.id,p+sky*0.28))
            if w.id != person && exclusive.contains(w.id) {
                markers.append(Instance(shift:Q(p,ringRadius)))
            }
            if w.id == person {
                let k = max(0.45,0.025/mapUnit)
                markers.append(Instance(shift:Q(p,min(k,1.37))))
                markers.append(Instance(shift:Q(p,min(k*1.31,1.8))))
            }
        }
        if person == nil, let district, towns.indices.contains(district) {
            markers.append(Instance(shift:Q(towns[district],1.97)))
        }
        try footsteps.populate(gpu,figures)
        try rings.populate(gpu,markers)
        let sun = normalize(P(-0.83,1,0.42))
        let shadow = viewMatrix(P.zero,sun,125,125)
        let lighting = Lighting(view:camera.matrix(size),light:shadow,sun:Q(sun,1),
                                clock:Q(t,daylight,Float(season),0),frame:Q(Float(size.width),Float(size.height),0,0))
        let sunPass = MTLRenderPassDescriptor()
        sunPass.depthAttachment.texture = shadows
        sunPass.depthAttachment.loadAction = .clear
        sunPass.depthAttachment.storeAction = .store
        sunPass.depthAttachment.clearDepth = 1
        guard let command = queue.makeCommandBuffer(), let first = command.makeRenderCommandEncoder(descriptor:sunPass) else {throw AtlasFault.resource}
        encode(first,lighting,true)
        guard let main = command.makeRenderCommandEncoder(descriptor:pass) else {throw AtlasFault.resource}
        encode(main,lighting,false)
        return command
    }
    func target(size: CGSize) throws -> (MTLRenderPassDescriptor,MTLTexture) {
        let w = Int(size.width), h = Int(size.height)
        func target(_ format: MTLPixelFormat, _ count: Int, _ mode: MTLStorageMode) throws -> MTLTexture {
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
            td.storageMode = mode
            td.usage = .renderTarget
            td.sampleCount = count
            if count>1 {td.textureType = .type2DMultisample}
            guard let texture = gpu.makeTexture(descriptor:td) else {throw AtlasFault.resource}
            return texture
        }
        let pass = MTLRenderPassDescriptor()
        let image = try target(.bgra8Unorm,1,.shared)
        let color = pass.colorAttachments[0]!
        color.loadAction = .clear
        color.clearColor = MTLClearColorMake(0.27,0.43,0.5,1)
        if samples > 1 {
            color.texture = try target(.bgra8Unorm,samples,.private)
            color.resolveTexture = image
            color.storeAction = .multisampleResolve
        } else {
            color.texture = image
            color.storeAction = .store
        }
        pass.depthAttachment.texture = try target(.depth32Float,samples,.private)
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        return (pass,image)
    }
    func capture(size: CGSize, camera: AtlasCamera, night: Bool, season: Int, time: Double) throws -> Data {
        let w = Int(size.width), h = Int(size.height)
        let (pass,image) = try target(size:size)
        let command = try render(pass,size:size,camera:camera,daylight:night ? 0 : 1,season:season,time:time)
        command.commit()
        command.waitUntilCompleted()
        if let failure = command.error { throw failure }
        var bytes = Data(count:w*h*4)
        bytes.withUnsafeMutableBytes { dst in
            image.getBytes(dst.baseAddress!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
        }
        let info = CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue))
        guard let provider = CGDataProvider(data:bytes as CFData),
              let cg = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                               space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:info,provider:provider,
                               decode:nil,shouldInterpolate:false,intent:.defaultIntent),
              let png = NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:]) else {throw AtlasFault.image}
        return png
    }
}

final class AtlasSurface: MTKView, NSViewToolTipOwner {
    private var miniature: Miniature?
    private var viewCamera = AtlasCamera()
    private var changeCamera: ((AtlasCamera)->Void)?
    private var selectPerson: ((Int)->Void)?
    private var selectDistrict: ((Int)->Void)?
    private var night = false, season = 1
    private var daylight: Float = 1, last: Double = 0
    private var movement: CGFloat = 0
    private var errorShown = false

    init() {
        let gpu = MTLCreateSystemDefaultDevice()
        super.init(frame:.zero,device:gpu)
        do {
            guard let gpu else {throw AtlasFault.missingMetal}
            let model = try Miniature(gpu)
            self.miniature = model
            colorPixelFormat = .bgra8Unorm
            depthStencilPixelFormat = .depth32Float
            clearDepth = 1
            sampleCount = model.samples
            preferredFramesPerSecond = 30
            clearColor = MTLClearColorMake(0.27,0.43,0.5,1)
            isPaused = false
            enableSetNeedsDisplay = false
        } catch { showError(error) }
    }
    required init(coder: NSCoder) { fatalError("Atlas is created programmatically") }

    private func showError(_ error: Error) {
        guard !errorShown else { return }
        errorShown = true
        isPaused = true
        let message = NSTextField(wrappingLabelWithString:error.localizedDescription)
        message.frame = bounds.insetBy(dx:20,dy:20)
        message.autoresizingMask = [.width,.height]
        addSubview(message)
    }
    func configure(_ config: Atlas) {
        let binding = config.$camera
        changeCamera = { binding.wrappedValue = $0 }
        viewCamera = config.camera
        selectDistrict = config.onDistrict
        selectPerson = config.onPerson
        night = config.night
        season = config.season
        miniature?.person = config.person
        miniature?.exclusive = config.exclusive
        miniature?.district = config.district
        do { try miniature?.update(config.world) } catch { showError(error) }
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let miniature, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              drawableSize.width > 0, drawableSize.height > 0 else {return}
        do {
            let t = CACurrentMediaTime()
            daylight += ((night ? 0 : Float(1))-daylight)*Float(min(1,(t-last)*4.2))
            last = t
            let command = try miniature.render(pass,size:drawableSize,camera:viewCamera,
                                               daylight:daylight,season:season,time:t)
            command.present(drawable)
            command.commit()
        } catch { showError(error) }
    }
    override var acceptsFirstResponder: Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { movement = 0 }
    override func rightMouseDown(with event: NSEvent) { movement = 0 }
    override func mouseDragged(with event: NSEvent) {
        movement += abs(event.deltaX) + abs(event.deltaY)
        if event.modifierFlags.contains(.option) { rightMouseDragged(with:event); return }
        viewCamera.pan(dx:event.deltaX,dy:event.deltaY,size:bounds.size)
        changeCamera?(viewCamera)
    }
    override func rightMouseDragged(with event: NSEvent) {
        viewCamera.rotate(-Double(event.deltaX)*0.007)
        viewCamera.tilt(Double(event.deltaY)*0.004)
        changeCamera?(viewCamera)
    }
    override func scrollWheel(with event: NSEvent) {
        let delta = Double(event.scrollingDeltaY) * (event.hasPreciseScrollingDeltas ? 0.006 : 0.09)
        viewCamera.zoom(exp(min(0.43,max(-0.43,delta))))
        changeCamera?(viewCamera)
    }
    override func magnify(with event: NSEvent) {
        viewCamera.zoom(max(0.25,1+Double(event.magnification)))
        changeCamera?(viewCamera)
    }
    override func rotate(with event: NSEvent) {
        viewCamera.rotate(-Double(event.rotation)*Double.pi/180)
        changeCamera?(viewCamera)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        removeAllToolTips()
        if !bounds.isEmpty { addToolTip(bounds,owner:self,userData:nil) }
    }
    private func inspect(_ cursor: CGPoint) -> (person: Int?, district: Int, text: String)? {
        var pt = cursor
        if !isFlipped { pt.y = bounds.height-pt.y }
        let size = bounds.size
        guard size.width > 0 && size.height > 0, let miniature, let world = miniature.previousWorld else {return nil}
        let map = viewCamera.matrix(size)
        func range(_ p: P) -> CGFloat {
            let q = map * Q(p,1)
            let x = (1+CGFloat(q.x)) * size.width/2
            let y = (1-CGFloat(q.y)) * size.height/2
            return hypot(x-pt.x,y-pt.y)
        }
        let pixels = CGFloat(hypot(map.columns.0.x,map.columns.2.x))*size.width/2
        var radius = min(19,max(4,pixels*0.22))
        var walker: Int?
        for (id,p) in miniature.picks {
            let d = range(p)
            if d < radius { radius = d; walker = id }
        }
        if let walker, let person = world.people[walker] {
            let district = world.districts[person.route]
            return (walker,district.id,"\(person.name) · \(person.job.label) · \(district.name) market")
        }
        var best: Plot?
        var tolerance: CGFloat = .infinity
        for group in miniature.pickedPlots {
            for plot in group {
                let d = range(plot.center)
                if d < tolerance && d < CGFloat(plot.radius)*pixels {
                    best = plot
                    tolerance = d
                }
            }
        }
        if let best { return (nil,best.district,world.districts[best.district].name+" · "+best.note) }
        let ndc = Q(Float(pt.x/size.width)*2-1,1-Float(pt.y/size.height)*2,0.5,1)
        let inverse = map.inverse
        let base = inverse*ndc, normal = inverse.columns.2
        let hit = base-normal*(base.y/normal.y)
        let p = P(hit.x,0,hit.z)
        if let i = towns.indices.min(by:{distance(p,towns[$0])<distance(p,towns[$1])}) {
            let x = towns[i].x
            if abs(p.x-x)<0.96 && abs(p.z-channel(x))<bank(x)+1.5 && (i%3 != 1 || world.bridge) {
                return (nil,i,"Crossing · " + world.districts[i%3].name + " and " + world.districts[i%3+3].name)
            }
            return (nil,i,"")
        }
        return nil
    }
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
              userData: UnsafeMutableRawPointer?) -> String {
        inspect(point)?.text ?? ""
    }
    override func mouseUp(with event: NSEvent) {
        guard movement <= 3, let hit = inspect(convert(event.locationInWindow,from:nil)) else { return }
        if event.clickCount == 1, let person = hit.person {
            selectPerson?(person)
        } else {
            if event.clickCount > 1 { viewCamera.focus(hit.district); changeCamera?(viewCamera) }
            selectDistrict?(hit.district)
        }
    }
}

struct Atlas: NSViewRepresentable {
    let world: World
    @Binding var camera: AtlasCamera
    let person: Int?
    let district: Int?
    let night: Bool
    let season: Int
    var exclusive: Set<Int> = []
    let onPerson: (Int)->Void
    let onDistrict: (Int)->Void

    func makeNSView(context: Context) -> AtlasSurface { AtlasSurface() }
    func updateNSView(_ nsView: AtlasSurface, context: Context) { nsView.configure(self) }

    static func snapshot(world: World, camera: AtlasCamera = .init(), night: Bool = false,
                         season: Int = 1, time: Double = 0,
                         size: CGSize = CGSize(width:1920,height:1080)) throws -> Data {
        guard let gpu = MTLCreateSystemDefaultDevice() else { throw AtlasFault.missingMetal }
        let builder = try Miniature(gpu)
        try builder.update(world)
        return try builder.capture(size:size,camera:camera,night:night,season:season,time:time)
    }
}

#if ATLAS_BENCHMARK
extension Atlas {
    /// Wait for each frame to finish before submitting the next. This includes
    /// CPU preparation, shader work, MSAA resolve and the command buffer fence.
    static func measure(_ worlds: [World], size: CGSize, frames: Int) throws {
        guard let gpu = MTLCreateSystemDefaultDevice() else { throw AtlasFault.missingMetal }
        let start = CACurrentMediaTime()
        let renderers = try worlds.map { world -> Miniature in
            let model = try Miniature(gpu)
            try model.update(world)
            return model
        }
        let passes = try renderers.map { try $0.target(size:size).0 }
        let setup = (CACurrentMediaTime()-start)*1000
        var milliseconds: [Double] = []
        for i in -10..<frames {
            let cost = try autoreleasepool { () throws -> Double in
                var camera = AtlasCamera()
                camera.rotate(Double(i)*0.002)
                let startFrame = CACurrentMediaTime()
                var batch: [MTLCommandBuffer] = []
                for (r,pass) in zip(renderers,passes) {
                    let command = try r.render(pass,size:size,camera:camera,daylight:1,
                                               season:1,time:Double(i+10)/30)
                    command.commit()
                    batch.append(command)
                }
                for command in batch {
                    command.waitUntilCompleted()
                    if let error = command.error { throw error }
                }
                return 1000*(CACurrentMediaTime()-startFrame)
            }
            if i >= 0 {milliseconds.append(cost)}
        }
        milliseconds.sort()
        func decimal(_ n: Double) -> String { String(format:"%.2f",n) }
        let mean = milliseconds.reduce(0,+) / Double(frames)
        let republishStart = CACurrentMediaTime()
        for _ in 0..<1000 {
            for (r,w) in zip(renderers,worlds) { try r.update(w) }
        }
        let republish = (CACurrentMediaTime()-republishStart)*1000
        var updating = worlds
        var costs: [Double] = []
        for _ in 0..<40 {
            for i in updating.indices { updating[i].step() }
            let before = CACurrentMediaTime()
            for (r,w) in zip(renderers,updating) { try r.update(w) }
            costs.append(1000*(CACurrentMediaTime()-before))
        }
        costs.sort()
        print("1000 unchanged publishes took \(decimal(republish)) ms. New census geometry across 40 years p50 \(decimal(costs[20])) ms and p95 \(decimal(costs[38])) ms")
        print("\(gpu.name), \(worlds.count) x \(Int(size.width))x\(Int(size.height)), \(renderers[0].samples)x MSAA, \(frames) frames")
        print("Walkers \(worlds.map { $0.population }), setup \(decimal(setup)) ms, mean \(decimal(mean)) ms, p50 \(decimal(milliseconds[frames/2])) ms, p95 \(decimal(milliseconds[frames*95/100])) ms, \(decimal(1000/mean)) frames/s offscreen")
    }
}
#endif
