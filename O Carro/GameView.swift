import SwiftUI
import UIKit

struct StoryChoice: Decodable, Identifiable {
    var id: String { text }
    let text: String
    let next: String
    let trust: Int
}
struct StoryCondition: Decodable {
    let threshold: Int
    let high: String
    let low: String
}
struct StoryNode: Decodable, Identifiable {
    let id: String
    let chapter: String
    let background: String
    let speaker: String
    let expression: String?
    let text: String
    let next: String?
    let choices: [StoryChoice]?
    let conditional: StoryCondition?
}

@MainActor final class GameModel: ObservableObject {
    @Published var started = false
    @Published var confirmRestart = false
    @Published private(set) var node: StoryNode?
    @Published private(set) var error: String?
    private var nodes: [String: StoryNode] = [:]
    private var trust = 0

    init() {
        do {
            guard let url = Bundle.main.url(forResource: "Historia", withExtension: "json") else {
                throw GameError.missingFile
            }
            let decoded = try JSONDecoder().decode([StoryNode].self, from: Data(contentsOf: url))
            for item in decoded {
                guard nodes[item.id] == nil else { throw GameError.duplicate(item.id) }
                nodes[item.id] = item
            }
            guard nodes["s1_0"] != nil else { throw GameError.missingStart }
            restart()
        } catch { self.error = "Não foi possível carregar a história: \(error.localizedDescription)" }
    }
    func restart() { trust = 0; node = nodes["s1_0"] }
    func choose(_ choice: StoryChoice) { trust += choice.trust; go(choice.next) }
    func advance() {
        guard let node else { return }
        if let condition = node.conditional { go(trust >= condition.threshold ? condition.high : condition.low) }
        else if let next = node.next { go(next) }
    }
    private func go(_ id: String) {
        guard let next = nodes[id] else { error = "Trecho da história não encontrado: \(id)"; return }
        node = next
    }
    enum GameError: LocalizedError {
        case missingFile, missingStart, duplicate(String)
        var errorDescription: String? {
            switch self {
            case .missingFile: return "o arquivo Historia.json não está no aplicativo."
            case .missingStart: return "o começo da história não foi encontrado."
            case .duplicate(let id): return "o trecho \(id) aparece duas vezes."
            }
        }
    }
}

struct GameView: View {
    @StateObject private var game = GameModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleText = ""
    @State private var isTyping = false
    private let ink = Color(red: 0.14, green: 0.18, blue: 0.17)
    private let paper = Color(red: 0.95, green: 0.92, blue: 0.86)
    private let accent = Color(red: 0.72, green: 0.39, blue: 0.24)

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                background(geometry: geometry)
                if let error = game.error {
                    Text(error).padding().foregroundStyle(.white)
                } else if !game.started {
                    cover(geometry: geometry)
                } else if let node = game.node {
                    ZStack {
                        characterLayer(node: node, geometry: geometry)
                        VStack(spacing: 0) {
                        HStack {
                            Text(node.chapter.uppercased()).font(.system(.caption, design: .rounded, weight: .bold)).tracking(1.1)
                            Spacer()
                            Button("Recomeçar") { game.confirmRestart = true }
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(paper).padding(.horizontal, 30).padding(.top, 24)
                        Spacer(minLength: 15)
                        dialogue(node: node)
                            .task(id: node.id) { await typeText(for: node) }
                        }.padding(.bottom, 24)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea(edges: .bottom)
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Recomeçar a história?", isPresented: $game.confirmRestart, titleVisibility: .visible) {
            Button("Recomeçar", role: .destructive) { game.restart() }
            Button("Cancelar", role: .cancel) { }
        } message: { Text("Suas escolhas desta partida serão apagadas.") }
    }
    @ViewBuilder private func background(geometry: GeometryProxy) -> some View {
        let asset = game.started ? (game.node?.background ?? "garagem") : "garagem"
        if let uiImage = UIImage(named: asset) {
            Image(uiImage: uiImage).resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height).clipped()
                .overlay(Color.black.opacity(game.started ? 0.25 : 0.06))
        } else {
            LinearGradient(colors: [ink, Color(red: 0.27, green: 0.29, blue: 0.26), Color(red: 0.38, green: 0.29, blue: 0.23)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
    private func cover(geometry: GeometryProxy) -> some View {
        let panelWidth = min(geometry.size.width * 0.43, 540)
        let titleSize = min(max(geometry.size.width * 0.038, 30), 54)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("UMA HISTÓRIA SOBRE RECOMEÇOS")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(2).foregroundStyle(Color(red: 0.91, green: 0.66, blue: 0.42))
                    .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Color(red: 0.91, green: 0.66, blue: 0.42))
                    .frame(width: 42, height: 2).padding(.top, 16).padding(.bottom, 20)
                Text("O CARRO QUE\nFALTAVA\nTERMINAR")
                    .font(.system(size: titleSize, weight: .bold, design: .serif))
                    .tracking(-0.5).lineSpacing(2)
                    .foregroundStyle(paper).fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.75)
                Text("Algumas coisas levam tempo\npara serem consertadas.")
                    .font(.system(size: 16, weight: .regular, design: .serif))
                    .italic().lineSpacing(4).foregroundStyle(paper.opacity(0.78))
                    .padding(.top, 18).fixedSize(horizontal: false, vertical: true)
                Button { game.started = true } label: {
                    HStack(spacing: 16) {
                        Text("Começar a história")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ink)
                    .padding(.vertical, 15).padding(.horizontal, 20)
                    .background(Color(red: 0.94, green: 0.72, blue: 0.49), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain).padding(.top, 26)
            }
            .padding(.leading, max(30, geometry.size.width * 0.045))
            .padding(.trailing, 20)
            .padding(.vertical, 28)
            .frame(width: panelWidth, alignment: .leading)
            .background(ink.opacity(0.90), in: RoundedRectangle(cornerRadius: 14))
            .padding(.leading, 16)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    @ViewBuilder private func characterLayer(node: StoryNode, geometry: GeometryProxy) -> some View {
        let character = node.speaker == "THÉO" ? "theo" : node.speaker == "LÉO" ? "leo" : node.speaker == "CHEFE" ? "chefe" : nil
        let portraitName = character.map { name in node.expression.map { "\(name)_\($0)" } ?? name }
        if let character, let portraitName, let portrait = UIImage(named: portraitName) ?? UIImage(named: character) {
            Image(uiImage: portrait)
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width * 0.8, height: geometry.size.height * 0.96, alignment: .top)
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
                .accessibilityLabel("Personagem \(node.speaker)")
        }
    }
    private func dialogue(node: StoryNode) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(node.speaker).font(.caption.weight(.bold)).tracking(1.3).foregroundStyle(accent)
            ScrollView {
                Text(visibleText).font(.system(size: 22, weight: .regular, design: .serif)).foregroundStyle(ink)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle()).onTapGesture { revealText(node) }
                    .accessibilityLabel(node.text)
            }
                .frame(maxHeight: 130)
            if isTyping {
                Button("Mostrar texto") { revealText(node) }
                    .font(.subheadline.weight(.bold)).foregroundStyle(accent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else if let choices = node.choices {
                ForEach(choices) { choice in
                    Button { game.choose(choice) } label: {
                        HStack(alignment: .top) { Text(choice.text).multilineTextAlignment(.leading); Spacer(minLength: 8); Image(systemName: "arrow.right") }
                            .font(.system(size: 16, weight: .medium)).foregroundStyle(ink).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain)
                }
            } else if node.speaker == "FIM" {
                Button("Jogar novamente") { game.restart() }.font(.subheadline.weight(.bold)).foregroundStyle(accent)
            } else {
                Button { game.advance() } label: {
                    HStack { Spacer(); Text("Continuar"); Image(systemName: "chevron.right") }.font(.subheadline.weight(.bold)).foregroundStyle(accent).padding(.top, 4)
                }.accessibilityHint("Avança para o próximo diálogo")
            }
        }.padding(24).frame(maxWidth: 1000, alignment: .leading).background(paper, in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 28)
    }
    @MainActor private func typeText(for node: StoryNode) async {
        visibleText = ""
        if reduceMotion || UIAccessibility.isVoiceOverRunning {
            visibleText = node.text
            isTyping = false
            return
        }
        isTyping = true
        for character in node.text {
            guard !Task.isCancelled, isTyping else { return }
            visibleText.append(character)
            do { try await Task.sleep(nanoseconds: 25_000_000) }
            catch { return }
        }
        if !Task.isCancelled { isTyping = false }
    }

    @MainActor private func revealText(_ node: StoryNode) {
        visibleText = node.text
        isTyping = false
    }

}
