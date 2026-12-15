import SwiftUI

/// Full-screen branded splash shown while the app determines auth state. The system launch
/// screen can't animate (it's a static snapshot drawn before any code runs), so this view takes
/// over the instant SwiftUI does, with the same background color for a seamless handoff: the mark
/// springs in, "SPENDLY" cascades in underneath it letter by letter, then the whole mark zooms
/// out into a full-bleed brand-colored circle that hands off into the real app underneath.
///
/// Pure SwiftUI/Core Animation driven by `.onAppear` — no timers, no bundled HTML or extra image
/// assets, just a `scaleEffect` on a plain `Circle`, which costs nothing more than any other
/// transform animation regardless of how large it ends up. The whole sequence runs ~1.4s, with the
/// wordmark's letters deliberately paced out rather than snapping in almost at once. `SpendlyApp`
/// holds this view on screen for a fixed minimum so it's guaranteed to play even when auth resolves
/// (and would otherwise swap this out) almost instantly.
public struct SplashView: View {
    @State private var markScale: CGFloat = 0.7
    @State private var markOpacity: Double = 0
    @State private var lettersShown: [Bool] = Array(repeating: false, count: Self.wordmark.count)
    @State private var markGroupOpacity: Double = 1
    @State private var zoomCircleOpacity: Double = 0
    @State private var zoomCircleScale: CGFloat = 1

    private static let wordmark = Array("SPENDLY")
    /// Scales the 96pt mark past every corner of any phone screen, so the circle reads as a solid
    /// full-bleed fill rather than a visible disc by the time it stops animating.
    private static let zoomOutScale: CGFloat = 14

    public init() {}

    public var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            Circle()
                .fill(brandGradient)
                .frame(width: 96, height: 96)
                .scaleEffect(zoomCircleScale)
                .opacity(zoomCircleOpacity)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Image("LogoMark")
                    .resizable()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .scaleEffect(markScale)
                    .opacity(markOpacity)
                HStack(spacing: 3) {
                    ForEach(Self.wordmark.indices, id: \.self) { i in
                        Text(String(Self.wordmark[i]))
                            .font(Typography.wordmark)
                            .kerning(1)
                            .foregroundStyle(Color.brand)
                            .opacity(lettersShown[i] ? 1 : 0)
                            .offset(y: lettersShown[i] ? 0 : 8)
                    }
                }
            }
            .opacity(markGroupOpacity)
        }
        .onAppear(perform: runSequence)
    }

    private var brandGradient: LinearGradient {
        LinearGradient(colors: [Color.brand, Color.brand.opacity(0.8)],
                       startPoint: .topTrailing, endPoint: .bottomLeading)
    }

    private func runSequence() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
            markScale = 1
            markOpacity = 1
        }
        for i in Self.wordmark.indices {
            withAnimation(.easeOut(duration: 0.3).delay(0.2 + Double(i) * 0.07)) {
                lettersShown[i] = true
            }
        }
        // Once the mark and wordmark have settled, swap them for the circle in one spot so the
        // zoom reads as a continuation of the same mark rather than a second, separate shape.
        withAnimation(.easeInOut(duration: 0.15).delay(1.1)) {
            markGroupOpacity = 0
            zoomCircleOpacity = 1
        }
        withAnimation(.easeIn(duration: 0.3).delay(1.13)) {
            zoomCircleScale = Self.zoomOutScale
        }
    }
}
