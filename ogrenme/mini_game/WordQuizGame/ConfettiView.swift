//
//  ConfettiView.swift
//  ogrenme
//
//  Basit, hafif konfeti efekti (SwiftUI particles).
//

import SwiftUI

struct ConfettiView: View {
    private struct Particle: Identifiable {
        let id = UUID()
        let x: CGFloat
        let size: CGFloat
        let delay: Double
        let duration: Double
        let color: Color
        let rotation: Double
    }

    private let particles: [Particle] = (0..<32).map { _ in
        Particle(
            x: CGFloat.random(in: -120...120),
            size: CGFloat.random(in: 6...14),
            delay: Double.random(in: 0...0.15),
            duration: Double.random(in: 1.0...1.6),
            color: ConfettiView.randomColor(),
            rotation: Double.random(in: -180...180)
        )
    }

    @State private var animate = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(particles) { p in
                    RoundedRectangle(cornerRadius: p.size / 2)
                        .fill(p.color)
                        .frame(width: p.size, height: p.size * 0.45)
                        .rotationEffect(.degrees(animate ? p.rotation * 2 : 0))
                        .offset(
                            x: p.x,
                            y: animate ? geo.size.height * 0.35 + CGFloat.random(in: -10...30) : -geo.size.height * 0.15
                        )
                        .opacity(animate ? 0 : 1)
                        .animation(
                            .easeOut(duration: p.duration).delay(p.delay),
                            value: animate
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { animate = true }
        }
        .allowsHitTesting(false)
    }

    private static func randomColor() -> Color {
        let palette: [Color] = [.yellow, .orange, .pink, .mint, .blue, .purple, .red]
        return palette.randomElement() ?? .yellow
    }
}


