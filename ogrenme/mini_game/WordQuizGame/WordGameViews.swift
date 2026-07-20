//
//  WordGameViews.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 18.12.2025.
//

import SwiftUI
import UIKit

// MARK: - Root

struct WordGameRootView: View {
    @StateObject private var vm = WordGameViewModel()
    @State private var tab: Tab = .play
    @State private var showTabChangeAlert = false

    enum Tab: Hashable {
        case play
        case dashboard
    }

    var body: some View {
        TabView(selection: $tab) {
        NavigationStack {
            WordGameCategoryView()
                    .environmentObject(vm)
            }
            .tabItem { Label("Oyun", systemImage: "gamecontroller.fill") }
            .tag(Tab.play)

            WordGameDashboardView()
                .environmentObject(vm)
                .tabItem { Label("Skorboard", systemImage: "chart.bar.fill") }
                .tag(Tab.dashboard)
        }
        .onChange(of: tab) { oldValue, newValue in
            // Oyun aktifken (playing durumunda) tab değişikliğini engelle
            if vm.phase == .playing && newValue != .play {
                // Oyun aktifken sadece "Oyun" tab'ına dönüşe izin ver
                // Diğer tab'lara geçişi engelle
                DispatchQueue.main.async {
                    tab = oldValue
                    showTabChangeAlert = true
                }
            }
        }
        .onChange(of: vm.phase) { _, newPhase in
            // Oyun başladığında tab'ı "Oyun" tab'ına sabitle
            if newPhase == .playing {
                tab = .play
            }
        }
        .alert("Oyun Devam Ediyor", isPresented: $showTabChangeAlert) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text("Oyunu bitirmeden tab değiştiremezsiniz. Önce oyunu bitirin veya çıkın.")
        }
    }
}

// MARK: - Category

struct WordGameCategoryView: View {
    @EnvironmentObject private var vm: WordGameViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text(localized("wordquiz_title"))
                .font(.largeTitle.bold())

            Text(localized("wordquiz_subtitle"))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(spacing: 12) {
                ForEach(WordCategory.allCases) { cat in
                    NavigationLink {
                        DifficultySelectionView(category: cat)
                            .environmentObject(vm)
                    } label: {
                        HStack {
                            Text(cat.displayName)
                                .font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(.ultraThinMaterial)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            if let msg = vm.message, vm.phase == .idle {
                Text(msg)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
        }
        .padding()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                }
            }
        }
    }
}

// MARK: - Difficulty Step

struct DifficultySelectionView: View {
    @EnvironmentObject private var vm: WordGameViewModel
    let category: WordCategory

    @State private var goPlay = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Text(category.displayName)
                .font(.largeTitle.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            Text("Zorluk seç ve oyuna başla.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            DifficultyCardsPicker(selected: $vm.selectedDifficulty)
                .padding(.bottom, 8)

            Spacer()

            Button {
                vm.start(category: category)
                goPlay = true
            } label: {
                Text("Oyunu Başlat")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .controlSize(.large)

            // iOS16+ navigationDestination yerine isActive NavigationLink uyarısından kaçınmak için:
            .navigationDestination(isPresented: $goPlay) {
                WordGamePlayView(category: category)
                    .environmentObject(vm)
            }
        }
        .padding()
        .navigationTitle(localized("wordquiz_difficulty_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                }
            }
        }
    }
}

// MARK: - Play

struct WordGamePlayView: View {
    @EnvironmentObject private var vm: WordGameViewModel
    let category: WordCategory

    @State private var showResult: Bool = false
    @State private var showExitConfirm: Bool = false

    @State private var shakeTrigger: CGFloat = 0
    @State private var flashOpacity: Double = 0
    @State private var flashIsCorrect: Bool = false

    @State private var pendingContinue: Bool = false
    @State private var timePulse: Bool = false
    @State private var wrongPulse: Bool = false
    @State private var lastTimeWarning: Int = .max
    @State private var confettiTrigger: Int = 0


    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 16) {
                    header

                    Text(vm.promptText)
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(.ultraThinMaterial)
                        )

                    LetterBoxesView(slots: vm.answerSlots, activeIndex: vm.activeSlotIndex) { idx in
                        vm.revealedLetter(at: idx)
                    }
                    .modifier(ShakeEffect(animatableData: shakeTrigger))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(flashIsCorrect ? Color.green : Color.red)
                            .opacity(flashOpacity)
                            .allowsHitTesting(false)
                    }

                    HintBarView(
                        attemptsLeft: vm.attemptsLeft,
                        attemptsTotal: vm.attemptsTotal,
                        hintsLeft: vm.hintsLeft,
                        hintsTotal: vm.hintsTotal
                    )

                    if !vm.incorrectGuesses.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(localized("wordquiz_wrong_guesses"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Text(vm.incorrectGuesses.joined(separator: ", "))
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(.ultraThinMaterial)
                        )
                    }

                    Spacer(minLength: 8)
                }
                .padding()
            }

            // Konfeti overlay (doğru cevapta)
            if vm.showConfetti {
                ConfettiView()
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if vm.phase == .playing, vm.currentQuestion != nil {
                    guessArea
                } else if vm.currentQuestion != nil, vm.phase != .idle {
                    continueArea
                }
            }
            .padding([.horizontal, .bottom])
            .background(
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea()
            )
        }
        .navigationTitle(category.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showExitConfirm = true
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3.weight(.semibold))
                }
                .accessibilityLabel(localized("common_back"))
            }

        }
        .onAppear {
            // Aynı category ekranına tekrar girince yeniden başlasın
            if vm.selectedCategory != category || vm.phase == .idle {
                vm.start(category: category)
            }
        }
        .onChange(of: vm.phase) { _, newValue in
            switch newValue {
            case .roundWon, .roundMissed, .gameOver:
                showResult = true
            default:
                break
            }
        }
        .onChange(of: vm.feedbackNonce) { _, _ in
            flashIsCorrect = vm.lastGuessWasCorrect

            // Flash overlay
            flashOpacity = 0
            withAnimation(.easeOut(duration: 0.12)) { flashOpacity = 0.20 }
            withAnimation(.easeIn(duration: 0.22).delay(0.12)) { flashOpacity = 0 }

            // Shake only on wrong
            if !vm.lastGuessWasCorrect {
                withAnimation(.default) { shakeTrigger += 1 }
                withAnimation(.easeOut(duration: 0.25)) { wrongPulse = true }
                withAnimation(.easeIn(duration: 0.45).delay(0.25)) { wrongPulse = false }
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                confettiTrigger += 1
            }
        }
        .onChange(of: vm.timeRemaining) { oldValue, newValue in
            // Time warning haptics at 10 and 5
            if newValue <= 10, newValue > 0, newValue < oldValue, newValue != lastTimeWarning {
                lastTimeWarning = newValue
                let style: UIImpactFeedbackGenerator.FeedbackStyle = newValue <= 5 ? .heavy : .medium
                UIImpactFeedbackGenerator(style: style).impactOccurred()
                withAnimation(.easeInOut(duration: 0.35)) { timePulse = true }
                withAnimation(.easeInOut(duration: 0.45).delay(0.35)) { timePulse = false }
            }
        }
        .sheet(isPresented: $showResult, onDismiss: {
            if pendingContinue {
                vm.continueAfterResult()
                pendingContinue = false
            }
        }) {
            WordGameResultView(
                category: category,
                onNextAction: {
                    pendingContinue = true
                    showResult = false
                }
            )
            .environmentObject(vm)
        }
        .alert(
            "",
            isPresented: Binding(
                get: { vm.message != nil && vm.phase == .playing },
                set: { if !$0 { vm.message = nil } }
            )
        ) {
            Button(localized("common_ok")) { vm.message = nil }
        } message: {
            Text(vm.message ?? "")
        }
        .alert(localized("wordquiz_exit_title"), isPresented: $showExitConfirm) {
            Button(localized("common_cancel"), role: .cancel) {}
            Button(localized("wordquiz_exit_confirm"), role: .destructive) {
                vm.resetForExit()
                dismiss()
            }
        } message: {
            Text(localized("wordquiz_exit_message"))
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: localized("wordquiz_attempts_format"), vm.attemptsLeft))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(String(format: localized("wordquiz_hints_format"), vm.hintsLeft))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Label("Bu el +\(vm.lastGain)", systemImage: "plus.circle.fill")
                        .labelStyle(.titleAndIcon)
                    Label("Toplam \(vm.score)", systemImage: "star.fill")
                        .labelStyle(.titleAndIcon)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(vm.lastGain > 0 ? .green : .secondary)
            }

            Spacer()

            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Label("\(vm.score)", systemImage: "star.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                    Label("Streak \(vm.streak)", systemImage: "flame.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                    Label("\(vm.missedQuestions)/3", systemImage: "xmark.octagon.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)

                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                        Text("\(vm.timeRemaining)s")
                    }
                    .font(.caption)
                    .foregroundStyle(timerColor)
                    .scaleEffect(timePulse ? 1.08 : 1.0)

                    if vm.totalTime > 0 {
                        ProgressView(value: Double(vm.timeRemaining), total: Double(vm.totalTime))
                            .frame(width: 120)
                            .tint(timerColor)
                    }
                }
            }
        }
    }

    private var timerColor: Color {
        guard vm.totalTime > 0 else { return .primary }
        let ratio = Double(vm.timeRemaining) / Double(vm.totalTime)
        if ratio > 0.66 { return .green }
        if ratio > 0.33 { return .orange }
        return .red
    }

    private var guessArea: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    vm.useHint()
                } label: {
                    Image(systemName: "lightbulb.fill")
                        .font(.headline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(.ultraThinMaterial)
                        )
                }
                .buttonStyle(.plain)
                .disabled(vm.hintsLeft <= 0 || vm.phase != .playing)
                .accessibilityLabel(localized("wordquiz_hint"))

                Button {
                    vm.clearInput()
                } label: {
                    Image(systemName: "trash")
                        .font(.headline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(.ultraThinMaterial)
                        )
                }
                .buttonStyle(.plain)
                .disabled(vm.guessText.isEmpty || vm.phase != .playing)
                .accessibilityLabel(localized("wordquiz_clear"))

                Spacer()

                // typed/required indicator
                Text("\(vm.guessText.count)/\(vm.requiredInputCount)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            OnScreenKeyboardView(
                isEnabled: vm.phase == .playing,
                canTypeMore: vm.guessText.count < vm.requiredInputCount,
                canDelete: !vm.guessText.isEmpty,
                onLetter: { vm.appendLetter($0) },
                onDelete: { vm.deleteLastInput() }
            )

            Button {
                vm.submitGuess()
            } label: {
                Text(localized("wordquiz_submit"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .controlSize(.large)
            .disabled(vm.phase != .playing || vm.guessText.count != vm.requiredInputCount)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.red.opacity(wrongPulse ? 0.6 : 0.0), lineWidth: 2)
        )
    }
    
    private var continueArea: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Label("Skor \(vm.score)", systemImage: "star.fill")
                Label("Streak \(vm.streak)", systemImage: "flame.fill")
                Label("\(vm.missedQuestions)/3", systemImage: "xmark.octagon.fill")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            Button {
                vm.continueAfterResult()
            } label: {
                Text(vm.phase == .gameOver ? "Yeni Oyun" : "Sonraki Soru")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)

            Button {
                showExitConfirm = true
            } label: {
                Text(localized("wordquiz_close"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }
}
struct OnScreenKeyboardView: View {
    let isEnabled: Bool
    let canTypeMore: Bool
    let canDelete: Bool

    let onLetter: (String) -> Void
    let onDelete: () -> Void

    private let row1 = ["Q","W","E","R","T","Y","U","I","O","P"]
    private let row2 = ["A","S","D","F","G","H","J","K","L"]
    private let row3 = ["Z","X","C","V","B","N","M"]
    private let row0 = ["1","2","3","4","5","6","7","8","9","0"]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(row0, id: \.self) { k in
                    KeyButton(title: k) { onLetter(k) }
                        .disabled(!isEnabled || !canTypeMore)
                }
            }
            HStack(spacing: 6) {
                ForEach(row1, id: \.self) { k in
                    KeyButton(title: k) { onLetter(k) }
                        .disabled(!isEnabled || !canTypeMore)
                }
            }

            HStack(spacing: 6) {
                Spacer(minLength: 10)
                ForEach(row2, id: \.self) { k in
                    KeyButton(title: k) { onLetter(k) }
                        .disabled(!isEnabled || !canTypeMore)
                }
                Spacer(minLength: 10)
            }

            HStack(spacing: 6) {
                Spacer(minLength: 20)
                ForEach(row3, id: \.self) { k in
                    KeyButton(title: k) { onLetter(k) }
                        .disabled(!isEnabled || !canTypeMore)
                }

                KeyIconButton(systemImage: "delete.left") { onDelete() }
                    .disabled(!isEnabled || !canDelete)

                Spacer(minLength: 10)
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Color.blue.opacity(0.25), Color.purple.opacity(0.25)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 3)
        )
    }
}

private struct KeyButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(minWidth: 28)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(
                        colors: keyColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(color: .black.opacity(0.06), radius: 3, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }

    private var keyColors: [Color] {
        if colorScheme == .dark {
            return [Color.white.opacity(0.18), Color.white.opacity(0.06)]
        } else {
            return [Color.white.opacity(0.65), Color.white.opacity(0.35)]
        }
    }
}

private struct KeyIconButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.headline)
                .frame(minWidth: 44)
                .frame(height: 44)
                .background(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(color: .black.opacity(0.06), radius: 3, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Result

struct WordGameResultView: View {
    @EnvironmentObject private var vm: WordGameViewModel
    let category: WordCategory
    let onNextAction: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: vm.phase == .roundWon ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .font(.system(size: 56))
                    .symbolRenderingMode(.hierarchical)

                Text(titleText)
                    .font(.largeTitle.bold())

                VStack(spacing: 6) {
                    Text("Bu el: +\(vm.lastGain)")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Text("Toplam skor: \(vm.score)")
                        .font(.headline)
                    Text("En iyi skor: \(vm.bestScore)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Streak: \(vm.streak) · Kaçan soru: \(vm.missedQuestions)/3")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                // Aksiyonlar öne çekildi ki çok aşağıda kalmasın
                VStack(spacing: 10) {
                    Button {
                        onNextAction()
                    } label: {
                        Text(buttonTitle)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.accentColor)
                            )
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        dismiss()
                    } label: {
                        Text(localized("wordquiz_close"))
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(.ultraThinMaterial)
                            )
                    }
                    .buttonStyle(.plain)
                }

                if let q = vm.currentQuestion {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(localized("wordquiz_correct_answer"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Text(WordQuestion.normalize(q.answer).uppercased(with: Locale(identifier: "en_US_POSIX")))
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let exp = q.explanation?.trimmingCharacters(in: .whitespacesAndNewlines), !exp.isEmpty {
                            Divider().opacity(0.5)

                            Text(localized("wordquiz_explanation_title"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Text(exp)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(.ultraThinMaterial)
                    )
                }

                Spacer(minLength: 8)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var titleText: String {
        switch vm.phase {
        case .roundWon:
            return localized("wordquiz_won")
        case .roundMissed:
            return "Soru kaçtı"
        case .gameOver:
            return "Oyun bitti"
        default:
            return ""
        }
    }

    private var buttonTitle: String {
        vm.phase == .gameOver ? "Yeni Oyun" : "Sonraki Soru"
    }
}

// MARK: - Components

struct WordGameDashboardView: View {
    @EnvironmentObject private var vm: WordGameViewModel
    @State private var hasLoadedOnce = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                heroCard
                statsCard
                actions
                leaderboardSection
            }
            .padding(.vertical)
        }
        .task {
            if !hasLoadedOnce {
                hasLoadedOnce = true
                await vm.fetchLeaderboard()
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Skorboard")
                .font(.largeTitle.bold())
            Text("En iyi skorun ve mevcut oyun skorun. Global liste yakında.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    private var statsCard: some View {
        VStack(spacing: 12) {
            statRow(title: "En İyi Skor", value: "\(vm.bestScore)", icon: "crown.fill", color: .orange)
            statRow(title: "Mevcut Oyun Skoru", value: "\(vm.score)", icon: "star.fill", color: .yellow)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
        )
        .padding(.horizontal)
    }

    private var actions: some View {
        VStack(spacing: 12) {
        }
        .padding(.horizontal)
    }

    private var leaderboardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Global Skorboard")
                    .font(.title2.weight(.bold))
                Spacer()
                Button {
                    Task { await vm.fetchLeaderboard() }
                } label: {
                    Label("Yenile", systemImage: "arrow.clockwise")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(vm.isLoadingLeaderboard)
            }

            if vm.isLoadingLeaderboard {
                ProgressView("Yükleniyor…")
            } else if let err = vm.leaderboardError {
                Text(err)
                    .foregroundStyle(.red)
                    .font(.callout)
            } else if vm.leaderboard.isEmpty {
                Text("Henüz skor yok.")
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(vm.leaderboard.enumerated()), id: \.element.id) { idx, entry in
                        LeaderRow(
                            rank: idx + 1,
                            entry: entry,
                            isMe: entry.user_id == vm.currentUserId
                        )
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
        )
        .padding(.horizontal)
    }

    @ViewBuilder
    private func statRow(title: String, value: String, icon: String, color: Color) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .font(.headline)
            Spacer()
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.thinMaterial)
        )
    }

    private var timerColor: Color {
        guard vm.totalTime > 0 else { return .primary }
        let ratio = Double(vm.timeRemaining) / Double(vm.totalTime)
        if ratio > 0.66 { return .green }
        if ratio > 0.33 { return .orange }
        return .red
    }
}

private struct LeaderRow: View {
    let rank: Int
    let entry: WordGameViewModel.LeaderEntry
    let isMe: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text("#\(rank)")
                .font(.caption.weight(.bold))
                .frame(width: 38, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.display_name ?? "Bilinmiyor")
                    .font(isMe ? .headline.weight(.bold) : .headline)
                Text("En iyi skor: \(entry.best_score)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isMe ? Color.accentColor.opacity(0.12) : Color.clear)
        )
    }
}

struct DifficultyCardsPicker: View {
    @Binding var selected: WordGameViewModel.GameDifficulty

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                card(.easy, titleKey: "wordquiz_difficulty_easy", systemImage: "leaf")
                card(.medium, titleKey: "wordquiz_difficulty_medium", systemImage: "bolt")
                card(.hard, titleKey: "wordquiz_difficulty_hard", systemImage: "flame")
            }
            .padding(.vertical, 2)
        }
        .scrollTargetBehavior(.viewAligned)
        .animation(.snappy, value: selected)
    }

    @ViewBuilder
    private func card(_ diff: WordGameViewModel.GameDifficulty, titleKey: String, systemImage: String) -> some View {
        DifficultyCard(
            title: localized(titleKey),
            systemImage: systemImage,
            isSelected: selected == diff
        ) {
            selected = diff
        }
    }
}

struct DifficultyCard: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(width: 118, height: 70)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? Color.accentColor.opacity(0.9) : Color.secondary.opacity(0.20), lineWidth: isSelected ? 2 : 1)
            )
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct LetterBoxesView: View {
    let slots: [WordQuestion.AnswerSlot]
    let activeIndex: Int?
    let letterAt: (Int) -> String

    var body: some View {
        let count = slots.count
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: min(count, 10))

        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(0..<count, id: \.self) { idx in
                switch slots[idx] {
                case .space:
                    Color.clear
                        .frame(height: 44)

                case .letter:
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(.secondary.opacity(0.35), lineWidth: 1)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(.ultraThinMaterial)
                            )

                        if activeIndex == idx {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.accentColor.opacity(0.85), lineWidth: 2)
                                .shadow(color: Color.accentColor.opacity(0.18), radius: 6)
                        }

                        Text(letterAt(idx))
                            .font(.title3.bold())
                            .monospaced()
                    }
                    .frame(height: 44)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.ultraThinMaterial)
        )
    }
}

struct HintBarView: View {
    let attemptsLeft: Int
    let attemptsTotal: Int

    let hintsLeft: Int
    let hintsTotal: Int

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(0..<max(attemptsTotal, 1), id: \.self) { i in
                    Image(systemName: i < attemptsLeft ? "heart.fill" : "heart")
                        .symbolRenderingMode(.hierarchical)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                ForEach(0..<max(hintsTotal, 1), id: \.self) { i in
                    Image(systemName: i < hintsLeft ? "lightbulb.fill" : "lightbulb")
                        .symbolRenderingMode(.hierarchical)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.ultraThinMaterial)
        )
    }
}
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 10
    var shakesPerUnit: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * shakesPerUnit), y: 0))
    }
}

// MARK: - Previews

#Preview {
    WordGameRootView()
}
