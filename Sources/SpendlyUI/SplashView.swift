import SwiftUI

/// Full-screen branded splash shown while the app determines auth state. The system launch
/// screen can't animate (it's a static snapshot drawn before any code runs), so this view takes
/// over the instant SwiftUI does, with the same background color for a seamless handoff, and
/// animates the same mark in — giving the launch the motion a static launch screen can't.
public struct SplashView: View {
    @State private var scale: CGFloat = 0.7
    @State private var opacity: Double = 0

    public init() {}

    public var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()
            Image("LogoMark")
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .scaleEffect(scale)
                .opacity(opacity)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.68)) {
                scale = 1
                opacity = 1
            }
        }
    }
}
