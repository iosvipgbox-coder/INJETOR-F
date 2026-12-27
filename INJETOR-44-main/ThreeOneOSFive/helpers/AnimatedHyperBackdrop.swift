import SwiftUI

/// Fundo compartilhado com arte de Ano Novo, sem animações ou blur.
struct AnimatedHyperBackdrop: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Image("NewYear2027Background")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                LinearGradient(
                    colors: [Color.black.opacity(0.38), Color.black.opacity(0.25), Color.black.opacity(0.48)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [AppTheme.newYearGold.opacity(0.10), .clear],
                    center: .topLeading,
                    startRadius: 8,
                    endRadius: 390
                )

                RadialGradient(
                    colors: [AppTheme.newYearGreen.opacity(0.12), .clear],
                    center: .bottomTrailing,
                    startRadius: 12,
                    endRadius: 360
                )

                VStack {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(AppTheme.accent.opacity(0.70))
                            .frame(width: 24, height: 3)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(AppTheme.secondaryAccent.opacity(0.52))
                            .frame(width: 12, height: 3)
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Rectangle()
                            .fill(AppTheme.signalEdge.opacity(0.08))
                            .frame(width: 220, height: 1)
                            .rotationEffect(.degrees(-24))
                            .offset(x: 34, y: -150)
                    }
                }

                NewYearAccentOverlay()
                    .opacity(0.88)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}


/// Brilhos estáticos de Ano Novo, sem partículas ou animações contínuas.
struct NewYearAccentOverlay: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Image(systemName: "sparkles")
                    .font(.system(size: 23, weight: .light))
                    .foregroundStyle(AppTheme.newYearGold.opacity(0.18))
                    .position(x: proxy.size.width * 0.12, y: proxy.size.height * 0.17)
                Image(systemName: "sparkle")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(AppTheme.newYearGreen.opacity(0.20))
                    .position(x: proxy.size.width * 0.87, y: proxy.size.height * 0.39)
                Image(systemName: "sparkle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(AppTheme.newYearGold.opacity(0.22))
                    .position(x: proxy.size.width * 0.78, y: proxy.size.height * 0.13)
                Circle()
                    .fill(AppTheme.newYearGreen.opacity(0.42))
                    .frame(width: 6, height: 6)
                    .position(x: proxy.size.width * 0.91, y: proxy.size.height * 0.20)
                Circle()
                    .fill(AppTheme.newYearGold.opacity(0.48))
                    .frame(width: 5, height: 5)
                    .position(x: proxy.size.width * 0.16, y: proxy.size.height * 0.43)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
