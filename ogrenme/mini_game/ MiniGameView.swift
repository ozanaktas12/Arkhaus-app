//
//   MiniGameView.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 14.09.2025.
//
import SwiftUI
import SpriteKit

final class GameState: ObservableObject {
    @Published var score: Int = 0
    @Published var isGameOver: Bool = false
    
    func reset() {
        score = 0
        isGameOver = false
    }
}

struct MiniGameView: View {
    @StateObject private var state = GameState()
    @State private var scene: SKScene = SKScene()
    @Environment(\.dismiss) private var dismiss

    // Gameplay tuning (can be adjusted later or bound to UI)
    @State private var ballScale: CGFloat = 1.2           // yarıçap da büyüdüğü için ılımlı ek ölçek
    @State private var speedMultiplier: CGFloat = 2.2     // başlangıç hızı için çarpan (daha hızlı!)
    @State private var hazardExtraLifetime: TimeInterval = 2.0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DS.Color.bg.ignoresSafeArea() // Dark theme arka plan

                // Oyun sahnesi (Game Over olduğunda dokunmaları engelle)
                Group {
                    if let gameScene = scene as? GameScene {
                        SpriteView(scene: gameScene)
                    } else {
                        SpriteView(scene: scene)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(!state.isGameOver)

                // SCORE (sol üst)
                VStack {
                    HStack {
                        Text("Score: \(state.score)")
                            .font(.headline)
                            .padding(8)
                            .foregroundStyle(DS.Color.text)
                            .background(DS.Color.card.opacity(0.9))
                            .cornerRadius(8)
                        Spacer()
                    }
                    .padding(.top, 24)
                    .padding(.leading, 12)
                    Spacer()
                }
                .zIndex(1)
                .ignoresSafeArea(edges: .top)

                // GAME OVER OVERLAY (tam merkezde ve tüm ekranı kaplayıp alttaki tıklamaları keser)
                if state.isGameOver {
                    ZStack {
                        DS.Color.bg.opacity(0.95).ignoresSafeArea()
                        VStack(spacing: 12) {
                            Text("Game Over")
                                .font(.title2).bold()
                                .foregroundStyle(DS.Color.text)
                            Button {
                                state.reset()
                                NotificationCenter.default.post(name: .arkhausMiniGameRestart, object: nil)
                                postGameConfig()
                            } label: {
                                Text("Restart")
                                    .font(.system(size: 18, weight: .bold))
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 12)
                                    .background(DS.Color.accent1)
                                    .foregroundStyle(SwiftUI.Color(light: .white, dark: .black))
                                    .cornerRadius(10)
                            }
                        }
                        .padding()
                        .background(DS.Color.card.opacity(0.95))
                        .cornerRadius(14)
                    }
                    .zIndex(2)
                }
                // CLOSE (sağ üst)
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(DS.Color.text)
                                .background(
                                    Circle()
                                        .fill(DS.Color.card.opacity(0.9))
                                        .frame(width: 36, height: 36)
                                )
                        }
                        .accessibilityIdentifier("miniGameCloseButton")
                        .padding(.top, 12)
                        .padding(.trailing, 12)
                    }
                    Spacer()
                }
                .zIndex(3)
                .allowsHitTesting(true)
            }
            .animation(.easeInOut(duration: 0.15), value: state.isGameOver)
            .onDisappear {
                if state.score > 0 {
                    Task { await PointsService.claimDailyGamePoints() }
                }
            }
            .onAppear {
                let s = GameScene(size: geo.size, state: state)
                s.scaleMode = .resizeFill
                scene = s
                postGameConfig()
            }
            .onChange(of: geo.size) { newSize in
                (scene as? GameScene)?.resize(to: newSize)
            }
        }
    }

    /// Arkhaus mini-game için ayarlanabilir parametreleri sahneye gönderir.
    private func postGameConfig() {
        let userInfo: [AnyHashable: Any] = [
            "ballScale": ballScale,
            "speedMultiplier": speedMultiplier,
            "hazardExtraLifetime": hazardExtraLifetime
        ]
        NotificationCenter.default.post(name: .arkhausMiniGameConfig, object: nil, userInfo: userInfo)
    }
}

// Basit bir notification ile sahneyi resetliyoruz
extension Notification.Name {
    static let arkhausMiniGameRestart = Notification.Name("arkhausMiniGameRestart")
    static let arkhausMiniGameConfig = Notification.Name("arkhausMiniGameConfig")
}
