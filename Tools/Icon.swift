import SwiftUI
import AppKit

@main struct MakeIcon {
    @MainActor static func main() throws {
        let dest = URL(fileURLWithPath:CommandLine.arguments[1])
        let art = ZStack {
            RoundedRectangle(cornerRadius:185).fill(LinearGradient(colors:[.panel,.ink,.black],startPoint:.topLeading,endPoint:.bottomTrailing))
            RadialGradient(colors:[Color.sea.opacity(0.13),.clear],center:.center,startRadius:20,endRadius:390)
            ForEach([630,710,790],id:\.self) { r in
                Circle().stroke(Color.sea.opacity(0.13),lineWidth:2).frame(width:CGFloat(r),height:CGFloat(r))
            }
            Wings().frame(width:588,height:536).shadow(color:.black.opacity(0.34),radius:26,y:25).offset(y:20)
            RoundedRectangle(cornerRadius:185).strokeBorder(Color.white.opacity(0.15),lineWidth:4)
        }.frame(width:824,height:824).clipShape(RoundedRectangle(cornerRadius:185)).shadow(color:.black.opacity(0.3),radius:17,y:13)
         .frame(width:1024,height:1024)
        for n in [16,32,128,256,512] {
            for k in [1,2] {
                let renderer = ImageRenderer(content:art)
                renderer.scale = CGFloat(n*k)/1024
                let image = NSBitmapImageRep(cgImage:renderer.cgImage!)
                let path = dest.appendingPathComponent("icon_\(n)x\(n)"+(k==2 ? "@2x":"")+".png")
                try image.representation(using:.png,properties:[:])!.write(to:path)
            }
        }
    }
}
