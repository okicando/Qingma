import SwiftUI

struct ActionTile: View {
    let open: Bool
    let action: () -> Void

    private var foreground: Color { open ? .white : .action }
    private var colors: [Color] {
        open ? [Color(hex: 0x448AFF), Color(hex: 0x2458F0)] :
               [Color(light: 0xE4EFFF, dark: 0x283B60), Color(light: 0xD6E5FF, dark: 0x203154)]
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    if open { folder } else { paper }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(foreground.opacity(0.78))
                }
                Text(open ? "打开文件" : "新建文件")
                    .font(.system(size: 18, weight: .semibold)).foregroundStyle(foreground)
            }
            .padding(.horizontal, 19).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
        }
        .buttonStyle(PressEffect())
        .accessibilityIdentifier(open ? "home.open" : "home.new")
    }

    private var folder: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x94CBFF)).frame(width: 40, height: 29)
            RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x94CBFF)).frame(width: 18, height: 12).offset(y: -21)
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0xDAEEFF))
                .frame(width: 31, height: 28).rotationEffect(.degrees(-8)).offset(x: 5, y: -2)
            RoundedRectangle(cornerRadius: 5).fill(.linearGradient(colors: [.white, Color(hex: 0xDCEDFF)],
                                                                  startPoint: .top, endPoint: .bottom))
                .frame(width: 40, height: 23)
                .transformEffect(.init(a: 1, b: 0, c: -0.17, d: 1, tx: 4, ty: 0))
                .shadow(color: .blue.opacity(0.16), radius: 3, y: 3)
        }
        .frame(width: 44, height: 39, alignment: .bottomLeading)
        .accessibilityHidden(true)
    }

    private var paper: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x8DB9FB))
                .frame(width: 29, height: 35).rotationEffect(.degrees(-11)).offset(x: -4, y: 1)
            RoundedRectangle(cornerRadius: 6)
                .fill(.linearGradient(colors: [.white, Color(hex: 0xEFF6FF)], startPoint: .top, endPoint: .bottom))
                .frame(width: 30, height: 37)
                .overlay {
                    Image(systemName: "plus").font(.system(size: 17, weight: .bold)).foregroundStyle(Color(hex: 0x316CFA))
                }
                .shadow(color: .blue.opacity(0.18), radius: 4, y: 3)
                .rotationEffect(.degrees(6)).offset(x: 4)
        }
        .frame(width: 44, height: 39)
        .accessibilityHidden(true)
    }
}
