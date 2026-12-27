import SwiftUI
import WebKit

/// Central de ajuda preenchida pelos tutoriais publicados no painel GBOX.
struct TutorialsView: View {
    @State private var tutorials: [TutorialItem] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var playingTutorial: TutorialItem?

    var body: some View {
        ZStack {
            AnimatedHyperBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if isLoading && tutorials.isEmpty {
                        ProgressView("Carregando tutoriais…")
                            .tint(AppTheme.gboxGreen)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    } else if tutorials.isEmpty, let loadError {
                        emptyState(
                            icon: "wifi.exclamationmark",
                            title: "Não foi possível carregar",
                            detail: loadError
                        ) {
                            Task { await loadTutorials() }
                        }
                    } else if tutorials.isEmpty {
                        emptyState(
                            icon: "play.rectangle.on.rectangle",
                            title: "Nenhum tutorial publicado",
                            detail: "Os novos tutoriais aparecerão aqui assim que forem publicados pela equipe GBOX."
                        ) {
                            Task { await loadTutorials() }
                        }
                    } else {
                        ForEach(tutorials) { tutorial in
                            TutorialCard(item: tutorial) {
                                playingTutorial = tutorial
                            }
                        }
                    }

                    offerSection

                    Text("Use Assistir aqui para ver o vídeo no app ou abra diretamente no YouTube.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.50))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(.horizontal, 16)
                .padding(.top, 24)
                .padding(.bottom, 120)
            }
            .refreshable { await loadTutorials() }
        }
        .preferredColorScheme(.dark)
        .task { await loadTutorials() }
        .sheet(item: $playingTutorial) { tutorial in
            YouTubePlayerSheet(item: tutorial)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .black))
                Text("CENTRAL DE AJUDA")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(1.2)
            }
            .foregroundStyle(AppTheme.gboxGreen)

            Text("Tutoriais")
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Guias e métodos publicados pela equipe GBOX.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.62))
        }
    }

    private func emptyState(
        icon: String,
        title: String,
        detail: String,
        retry: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(AppTheme.newYearGold)
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.62))
                .multilineTextAlignment(.center)
            Button(action: retry) {
                Label("Tentar novamente", systemImage: "arrow.clockwise")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AppTheme.pageBackground)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(AppTheme.gboxGreen, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(AppTheme.consoleBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AppTheme.newYearGold.opacity(0.30), lineWidth: 1))
    }

    @MainActor
    private func loadTutorials() async {
        isLoading = true
        loadError = nil
        guard let request = FilzaLicense.makePublicRequest(path: "/tutorials") else {
            loadError = "O endereço dos tutoriais está indisponível."
            isLoading = false
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let payload = try JSONDecoder().decode(TutorialCatalogResponse.self, from: data)
            tutorials = payload.items
                .filter { $0.validatedVideoID != nil }
                .sorted {
                    if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                    return $0.id < $1.id
                }
        } catch {
            loadError = "Confira sua conexão e tente carregar a lista novamente."
        }
        isLoading = false
    }

    private var offerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "tag.fill")
                    .font(.system(size: 11, weight: .black))
                Text("OFERTAS GBOX IOS VIP")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.0)
            }
            .foregroundStyle(AppTheme.gboxGreen)

            TutorialOfferCard(
                title: "Gerador de chaves ilimitado",
                price: "R$ 120 / mês",
                detail: "De R$250 por R$120 mensais",
                icon: "key.fill",
                color: AppTheme.gboxGreen,
                message: "Quero ter acesso ao gerador de chaves por R$120 mensal. Gerador ilimitado, com desconto de R$250 por R$120 mensais."
            )

            TutorialOfferCard(
                title: "Injetor personalizado",
                price: "R$ 250 na criação",
                detail: "Gerador ilimitado por R$120 nos próximos meses",
                icon: "wand.and.stars",
                color: AppTheme.gboxGreen,
                message: "Quero meu injetor personalizado por R$250, com gerador mensal ilimitado por R$120 nos próximos meses. Sei que os R$250 são pagos somente na primeira vez para criação com minha marca, nome e logo, com atualizações remotas pelo servidor."
            )
        }
    }
}

private struct TutorialCatalogResponse: Decodable {
    let items: [TutorialItem]
}

private struct TutorialItem: Decodable, Identifiable, Hashable {
    let id: Int
    let title: String
    let subtitle: String?
    let youtubeUrl: String
    let videoId: String
    let sortOrder: Int

    var validatedVideoID: String? {
        guard videoId.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil,
              let components = URLComponents(string: youtubeUrl),
              components.scheme?.lowercased() == "https",
              let host = components.host?.lowercased() else { return nil }

        let urlVideoID: String?
        if host == "youtu.be" {
            urlVideoID = components.path.split(separator: "/").first.map(String.init)
        } else if ["youtube.com", "www.youtube.com", "m.youtube.com"].contains(host) {
            if let value = components.queryItems?.first(where: { $0.name == "v" })?.value {
                urlVideoID = value
            } else {
                let parts = components.path.split(separator: "/")
                urlVideoID = parts.count == 2 && ["embed", "shorts", "live"].contains(String(parts[0]))
                    ? String(parts[1]) : nil
            }
        } else {
            urlVideoID = nil
        }
        return urlVideoID == videoId ? videoId : nil
    }

    var youtubeURL: URL? {
        guard let validatedVideoID else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=\(validatedVideoID)")
    }

    var thumbnailURL: URL? {
        guard let validatedVideoID else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(validatedVideoID)/hqdefault.jpg")
    }
}

private struct TutorialCard: View {
    let item: TutorialItem
    let onPlay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: item.thumbnailURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        ZStack {
                            LinearGradient(
                                colors: [AppTheme.gboxGreen.opacity(0.34), AppTheme.consoleBackground],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: "play.rectangle.fill")
                                .font(.system(size: 48, weight: .bold))
                                .foregroundStyle(AppTheme.gboxGreen.opacity(0.62))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 168)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.74)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                Label("TUTORIAL GBOX", systemImage: "play.fill")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(0.75)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(AppTheme.gboxGreen.opacity(0.92), in: Capsule())
                    .padding(13)
            }
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle = item.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.64))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button(action: onPlay) {
                Label("ASSISTIR AQUI", systemImage: "play.fill")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(0.45)
                    .foregroundStyle(AppTheme.pageBackground)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        LinearGradient(colors: [AppTheme.gboxGreen, AppTheme.accent], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Assistir \(item.title) dentro do aplicativo")

            if let url = item.youtubeURL {
                Link(destination: url) {
                    Label("ABRIR DIRETAMENTE NO YOUTUBE", systemImage: "arrow.up.right")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.newYearGold)
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Abrir tutorial \(item.title) no YouTube")
            }
        }
        .padding(12)
        .background(AppTheme.panelGradient, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).stroke(AppTheme.gboxGreen.opacity(0.65), lineWidth: 1.1))
        .overlay(alignment: .topLeading) {
            HStack(spacing: 4) {
                Capsule().fill(AppTheme.gboxGreen).frame(width: 32, height: 3)
                Capsule().fill(AppTheme.newYearGreen).frame(width: 12, height: 3)
                Capsule().fill(AppTheme.newYearGold).frame(width: 8, height: 3)
            }
            .padding(.leading, 18)
            .padding(.top, 1)
            .allowsHitTesting(false)
        }
        .shadow(color: AppTheme.gboxGreen.opacity(0.20), radius: 15, y: 7)
    }
}

private struct YouTubePlayerSheet: View {
    let item: TutorialItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if let videoID = item.validatedVideoID {
                    YouTubeInlinePlayer(videoID: videoID)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                Text(item.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if let subtitle = item.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }

                if let url = item.youtubeURL {
                    Link(destination: url) {
                        Label("Se o vídeo não carregar, abrir no YouTube", systemImage: "arrow.up.right")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.newYearGold)
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AppTheme.pageBackground.ignoresSafeArea())
            .navigationTitle("Assistindo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
    }
}

private struct YouTubeInlinePlayer: UIViewRepresentable {
    let videoID: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.loadedVideoID != videoID,
              let url = URL(string: "https://www.youtube-nocookie.com/embed/\(videoID)?playsinline=1&rel=0") else { return }
        context.coordinator.loadedVideoID = videoID
        webView.load(URLRequest(url: url))
    }

    final class Coordinator {
        var loadedVideoID: String?
    }
}

private struct TutorialOfferCard: View {
    let title: String
    let price: String
    let detail: String
    let icon: String
    let color: Color
    let message: String

    private var destination: URL? {
        var components = URLComponents(string: "https://wa.me/5569992126777")
        components?.queryItems = [URLQueryItem(name: "text", value: message)]
        return components?.url
    }

    var body: some View {
        Group {
            if let destination {
                Link(destination: destination) { cardContent }
            } else {
                cardContent
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Falar no WhatsApp sobre \(title)")
    }

    private var cardContent: some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(color.opacity(0.44), lineWidth: 1).allowsHitTesting(false))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(2)
                Text(price)
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(color)
            }

            Spacer(minLength: 4)

            Image(systemName: "message.fill")
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(.black)
                .frame(width: 34, height: 34)
                .background(color, in: Circle())
                .shadow(color: color.opacity(0.35), radius: 8, y: 3)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .background(AppTheme.consoleBackground.opacity(0.94), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(color.opacity(0.62), lineWidth: 1.1).allowsHitTesting(false))
        .shadow(color: color.opacity(0.17), radius: 12, y: 6)
    }
}
