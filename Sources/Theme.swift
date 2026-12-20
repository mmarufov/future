import SwiftUI

extension Color {
    static let ink = Color(red: 0.046, green: 0.078, blue: 0.088)
    static let panel = Color(red: 0.073, green: 0.11, blue: 0.119)
    static let cream = Color(red: 0.962, green: 0.943, blue: 0.875)
    static let sea = Color(red: 0.55, green: 0.895, blue: 0.768)
    static let ember = Color(red: 1.0, green: 0.705, blue: 0.495)
    static let iris = Color(red: 0.708, green: 0.738, blue: 0.991)
    static let mist = Color(red: 0.64, green: 0.72, blue: 0.71)
    static let hair = Color.white.opacity(0.1)
}

struct Wings: View {
    var body: some View {
        Canvas { c, size in
            let sx = size.width / 40, sy = size.height / 36
            func facet(_ points: [(CGFloat, CGFloat)], _ hue: Color) {
                var p = Path()
                p.addLines(points.map { CGPoint(x: $0.0*sx, y: $0.1*sy) })
                p.closeSubpath()
                c.fill(p, with: .color(hue))
            }
            facet([(19,16),(0,1),(5,17),(18,21)], .sea)
            facet([(5,17),(19,16),(18,21)], .cream.opacity(0.55))
            facet([(18,23),(7,19),(5,34),(13,31)], .sea.opacity(0.76))
            facet([(21,16),(40,1),(35,17),(22,21)], .ember)
            facet([(35,17),(21,16),(22,21)], .cream.opacity(0.52))
            facet([(22,23),(33,19),(35,34),(27,31)], .ember.opacity(0.75))
        }
    }
}

struct Eyebrow: View {
    var text: String
    var tint: Color
    init(_ text: String, _ tint: Color = .mist) { self.text = text; self.tint = tint }
    var body: some View {
        Text(text.uppercased()).tracking(1.35).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
    }
}
struct DividerLine: View {
    var body: some View { Rectangle().fill(Color.hair).frame(height: 1) }
}
struct Tile: ButtonStyle {
    var tint: Color = .cream
    var filled = false
    var small = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Chrome(label: configuration.label, tint: tint, filled: filled, small: small, pressed: configuration.isPressed)
            .opacity(enabled ? 1 : 0.38)
    }
    struct Chrome<Content: View>: View {
        var label: Content
        var tint: Color
        var filled: Bool
        var small: Bool
        var pressed: Bool
        @State private var over = false
        var body: some View {
            label.font(.system(size: small ? 12 : 13,weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(filled ? Color.ink : tint)
                .padding(.horizontal,small ? 9 : 13).frame(minHeight: small ? 28 : 36)
                .background(filled ? tint.opacity(over ? 0.89 : 1) : tint.opacity(over ? 0.15 : 0.052), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(filled ? 0 : 0.09)))
                .contentShape(Rectangle()).onHover { over = $0 }
                .scaleEffect(pressed ? 0.965 : 1)
        }
    }
}
struct Glyph: View {
    var icon: String
    var help: String
    var tint: Color
    var action: () -> Void
    init(_ icon: String, _ help: String, _ tint: Color = .cream, action: @escaping () -> Void) {
        self.icon = icon; self.help = help; self.tint = tint; self.action = action
    }
    var body: some View {
        Button(action: action) { Image(systemName: icon).frame(width: 14,height: 16) }
            .buttonStyle(Tile(tint: tint, small: true)).help(help).accessibilityLabel(help)
    }
}
struct SmallStat: View {
    let title: String
    let value: String
    var tone: Color
    init(_ title: String, _ value: String, _ tone: Color = .cream) { self.title = title; self.value = value; self.tone = tone }
    var body: some View {
        VStack(alignment: .leading,spacing: 4) {
            Eyebrow(title)
            Text(value).font(.system(size: 18, weight: .medium, design: .rounded)).monospacedDigit().foregroundStyle(tone)
        }.frame(maxWidth: .infinity,alignment: .leading)
    }
}
extension View {
    func glass(_ radius: CGFloat = 12) -> some View {
        background(Color.ink.opacity(0.88), in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.white.opacity(0.14)))
            .shadow(color: .black.opacity(0.13), radius: 8, y: 4)
    }
    func insetCard(_ color: Color = .white) -> some View {
        padding(13).frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.047),in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(color.opacity(0.085)))
    }
    func quiet() -> some View {
        font(.system(size: 12.5)).foregroundStyle(Color.mist).lineSpacing(3).fixedSize(horizontal: false,vertical: true)
    }
    func headline(_ size: CGFloat = 24) -> some View {
        font(.system(size: size, weight: .medium, design: .serif)).foregroundStyle(Color.cream)
    }
}
extension Kind {
    var symbol: String {
        switch self {
        case .birth: return "leaf"
        case .death: return "moon.stars"
        case .meeting: return "person.2"
        case .union: return "heart"
        case .learning: return "book"
        case .discovery: return "sparkles"
        case .career: return "briefcase"
        case .move: return "house"
        case .building: return "building.columns"
        case .intervention: return "arrow.triangle.branch"
        case .weather: return "cloud.sun"
        case .travel: return "figure.walk"
        case .policy: return "scroll"
        case .trade: return "shippingbox"
        }
    }
    var color: Color {
        switch self {
        case .birth,.meeting,.move,.travel: return .sea
        case .intervention,.building,.discovery,.trade: return .ember
        case .union: return .pink.opacity(0.9)
        case .career,.policy,.learning: return .iris
        default: return .mist
        }
    }
}
struct Portrait: View {
    let p: Person
    var size: CGFloat = 36
    var body: some View {
        Canvas { ctx,s in
            let w = s.width / 40
            let shade = [Color.sea,.iris,.ember,Color(red: 0.53,green: 0.8,blue: 0.94)][p.culture]
            let skin = [Color(red: 0.87,green: 0.64,blue: 0.46),Color(red: 0.67,green: 0.42,blue: 0.31),Color(red: 0.98,green: 0.8,blue: 0.63)][p.id%3]
            let hair = [Color.ink,Color(red: 0.45,green: 0.24,blue: 0.13),Color(red: 0.8,green: 0.57,blue: 0.3)][p.id/3%3]
            func oval(_ x: CGFloat,_ y: CGFloat,_ a: CGFloat,_ b: CGFloat,_ c: Color) {
                ctx.fill(Path(ellipseIn: CGRect(x:x*w,y:y*w,width:a*w,height:b*w)),with:.color(c))
            }
            oval(0,0,40,40,shade.opacity(0.19))
            oval(8,5,23,CGFloat(18+p.id%11),hair)
            oval(3,28,34,29,shade)
            oval(15,21,10,11,skin)
            oval(11,8,19,19,skin)
            oval(10,5,CGFloat(10+p.id%8),9,hair)
            oval(16,16,2,2.5,.ink)
            oval(25,16,2,2.5,.ink)
            oval(19.5,22,4,1,.ink.opacity(0.56))
        }.frame(width:size,height:size).clipShape(Circle()).saturation(p.alive ? 1 : 0.1)
    }
}
struct Sparkline: View {
    var series: [Census]
    var other: [Census] = []
    var field: KeyPath<Census,Int> = \.population
    var body: some View {
        Canvas { ctx,s in
            let values = (series+other).map { $0[keyPath:field] }
            let low = values.min() ?? 0, span = max(1,(values.max() ?? 0)-low)
            for i in 0...3 {
                var p = Path()
                let y = s.height * Double(i) / 3
                p.move(to: .init(x:0,y:y)); p.addLine(to: .init(x:s.width,y:y))
                ctx.stroke(p,with:.color(.hair),style:StrokeStyle(lineWidth:0.6,dash:[2,3]))
            }
            func plot(_ points: [Census], _ color: Color) {
                guard let last = points.last else { return }
                var path = Path()
                for c in points {
                    let x = CGFloat(c.year) * (s.width-6) / CGFloat(max(1,last.year)) + 3
                    let y = s.height-3-CGFloat(c[keyPath:field]-low)*(s.height-6)/CGFloat(span)
                    if c.year == 0 { path.move(to: .init(x:x,y:y)) } else { path.addLine(to:.init(x:x,y:y)) }
                }
                ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:1.8,lineJoin:.round))
                if let pt = path.currentPoint { ctx.fill(Path(ellipseIn:CGRect(x:pt.x-3,y:pt.y-3,width:6,height:6)),with:.color(color)) }
            }
            plot(other,.sea); plot(series,other.isEmpty ? .sea : .ember)
        }.frame(height:54)
    }
}
