import SwiftUI

enum AppAppearance: String {
    case system, light, dark

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The main view and any presented sheets inherit a single override. Clearing it
/// lets UIKit immediately resolve the current system style for the whole window.
struct WindowAppearance: UIViewRepresentable {
    @AppStorage("appearance") private var appearance = AppAppearance.system

    final class Anchor: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { applyStyle() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyStyle()
        }

        private func applyStyle() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            window.overrideUserInterfaceStyle = style
        }
    }

    func makeUIView(context: Context) -> Anchor { Anchor() }

    func updateUIView(_ view: Anchor, context: Context) {
        view.style = appearance.interfaceStyle
    }
}

extension Color {
    init(hex: Int) {
        self.init(.sRGB, red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    init(light: Int, dark: Int) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    static let canvas = Color(light: 0xF4F6FA, dark: 0x101217)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1C2029)
    static let ink = Color(light: 0x182237, dark: 0xE9EEFA)
    static let muted = Color(light: 0x69768D, dark: 0xA1ACC2)
    static let faint = Color(light: 0xE6EAF0, dark: 0x303645)
    static let action = Color(light: 0x255EF2, dark: 0x88AEFF)
    static let codePaper = Color(light: 0xFBFCFE, dark: 0x151922)
}

struct BrandMark: View {
    var body: some View {
        Canvas { context, size in
            let s = size.width / 1024
            context.scaleBy(x: s, y: s)
            func stroke(_ points: [CGPoint], _ color: Color) {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(color), style: .init(lineWidth: 90, lineCap: .round, lineJoin: .round))
            }
            stroke([.init(x: 334, y: 340), .init(x: 159, y: 512), .init(x: 334, y: 684)], .white)
            stroke([.init(x: 690, y: 340), .init(x: 865, y: 512), .init(x: 690, y: 684)], .white)
            stroke([.init(x: 435, y: 791), .init(x: 589, y: 233)], Color(hex: 0x95F7FF))
        }
        .aspectRatio(1, contentMode: .fit)
        .background(LinearGradient(colors: [Color(hex: 0x5DAEFF), Color(hex: 0x316DFB), Color(hex: 0x1742DE)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }
}

extension TextFormat {
    var tint: Color {
        switch self {
        case .plain, .markdown: Color(light: 0x326BDB, dark: 0x79AAFF)
        case .python, .go: Color(light: 0x008375, dark: 0x50D9BF)
        case .json, .javascript: Color(light: 0xB26A00, dark: 0xF4B951)
        case .html, .swift: Color(light: 0xDB5125, dark: 0xFF9069)
        case .rust: Color(light: 0xA64A35, dark: 0xF49376)
        case .csharp, .xml, .css: Color(light: 0x7B4BCD, dark: 0xB793FF)
        case .sql, .java: Color(light: 0xAE4271, dark: 0xF58EBB)
        default: Color(light: 0x1069A9, dark: 0x85CAFF)
        }
    }
}

struct FileBadge: View {
    let format: TextFormat
    var body: some View {
        ZStack {
            Canvas { context, _ in
                var sheet = Path()
                sheet.move(to: CGPoint(x: 7, y: 0))
                sheet.addLine(to: CGPoint(x: 24, y: 0))
                sheet.addLine(to: CGPoint(x: 38, y: 14))
                sheet.addLine(to: CGPoint(x: 38, y: 39))
                sheet.addQuadCurve(to: CGPoint(x: 31, y: 46), control: CGPoint(x: 38, y: 46))
                sheet.addLine(to: CGPoint(x: 7, y: 46))
                sheet.addQuadCurve(to: CGPoint(x: 0, y: 39), control: CGPoint(x: 0, y: 46))
                sheet.addLine(to: CGPoint(x: 0, y: 7))
                sheet.addQuadCurve(to: CGPoint(x: 7, y: 0), control: .zero)
                context.fill(sheet, with: .color(format.tint.opacity(0.125)))
                var fold = Path()
                fold.move(to: CGPoint(x: 24, y: 0))
                fold.addLine(to: CGPoint(x: 24, y: 8))
                fold.addQuadCurve(to: CGPoint(x: 30, y: 14), control: CGPoint(x: 24, y: 14))
                fold.addLine(to: CGPoint(x: 38, y: 14))
                context.fill(fold, with: .color(format.tint.opacity(0.36)))
            }
            Text(format == .csharp ? "C#" : format == .cpp ? "C++" : format.fileExtension.uppercased())
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.65).lineLimit(1).frame(width: 34)
                .offset(y: 5).foregroundStyle(format.tint)
        }
        .frame(width: 38, height: 46)
        .accessibilityHidden(true)
    }
}

struct PressEffect: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

@MainActor enum Controls {
    static func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 42, height: 44)
        }
        .accessibilityLabel(label)
    }
}
