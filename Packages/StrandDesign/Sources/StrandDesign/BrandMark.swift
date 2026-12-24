import SwiftUI

/// The VITÆ mark: the orb in ice grey on a disc of black obsidian, as on the app icon.
/// Decorative, because it always sits beside the wordmark or a labelled control.
public struct BrandMark: View {
    /// Edge length of the square mark; everything scales from this.
    public var size: CGFloat

    public init(size: CGFloat = 22) {
        self.size = size
    }

    public var body: some View {
        Image(orb: OrbArt.ice)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .padding(size * 0.05)
            .frame(width: size, height: size)
            .background {
                Circle().fill(LinearGradient(colors: [Color(hex: "#14161A"), Color(hex: "#050507")],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("BrandMark sizes") {
    HStack(spacing: 28) {
        BrandMark(size: 120)
        BrandMark(size: 44)
        BrandMark(size: 22)
    }
    .padding(48)
    .background(StrandPalette.surfaceBase)
}
#endif
