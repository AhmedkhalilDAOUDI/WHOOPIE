import ImageIO
import SwiftUI

// MARK: - Score orbs
//
// Every daily score is drawn as its own orb. The big ones on iPhone are live (`WhoopieParticleView`); these
// are still frames of the same orbs for rows, widgets, the watch and anything rendered to an image, where a
// web canvas cannot run. The orb is always fully lit: a missing score is a dash inside it, never a dim orb.

public enum ScoreOrbKind: String, CaseIterable, Sendable {
    case sleep, recovery, strain
}

/// The still frames, decoded once. Read as files because `Image(_:bundle:)` only searches asset catalogs,
/// and `swift test` does not compile those.
enum OrbArt {
    static let sleep = load("sleep"), recovery = load("recovery"), strain = load("strain"), ice = load("ice")

    static func image(_ kind: ScoreOrbKind) -> CGImage? {
        switch kind {
        case .sleep: return sleep
        case .recovery: return recovery
        case .strain: return strain
        }
    }

    private static func load(_ name: String) -> CGImage? {
        Bundle.module.url(forResource: "orb-\(name)", withExtension: "png")
            .flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}

extension Image {
    /// Decorative: a missing file draws nothing, which `ScoreOrbTests` guards against.
    init(orb: CGImage?) {
        self = orb.map { Image(decorative: $0, scale: 3) } ?? Image(decorative: "")
    }
}

/// One still orb, filling the space it is given. Decorative: the caller speaks the score.
public struct ScoreOrbImage: View {
    private let kind: ScoreOrbKind
    private let behindNumber: Bool

    /// - Parameter behindNumber: darkens the middle so a number on top stays readable.
    public init(_ kind: ScoreOrbKind, behindNumber: Bool = false) {
        self.kind = kind
        self.behindNumber = behindNumber
    }

    public var body: some View {
        Image(orb: OrbArt.image(kind))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .overlay {
                if behindNumber { OrbShade() }
            }
            .accessibilityHidden(true)
    }
}

/// A soft dark middle, so text on top of an orb stays readable while its edge stays fully lit.
public struct OrbShade: View {
    public init() {}

    public var body: some View {
        EllipticalGradient(colors: [.black.opacity(0.72), .black.opacity(0.5), .clear], center: .center,
                           startRadiusFraction: 0, endRadiusFraction: 0.42)
            .allowsHitTesting(false)
    }
}

/// A still orb with its score inside. `text` nil is a missing score.
public struct ScoreOrb: View {
    private let kind: ScoreOrbKind
    private let text: String?
    private let diameter: CGFloat

    public init(_ kind: ScoreOrbKind, text: String?, diameter: CGFloat) {
        self.kind = kind
        self.text = text
        self.diameter = diameter
    }

    public var body: some View {
        ZStack {
            ScoreOrbImage(kind, behindNumber: true)
            Text(text ?? "–")
                .font(StrandFont.rounded(diameter * 0.32, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: diameter * 0.64)
        }
        .frame(width: diameter, height: diameter)
    }
}
