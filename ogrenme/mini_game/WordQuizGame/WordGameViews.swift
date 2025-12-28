//
//  WordGameViews.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 18.12.2025.
//

import SwiftUI

// MARK: - Root

struct WordGameRootView: View {
    @StateObject private var vm = WordGameViewModel()

    var body: some View {
        NavigationStack {
            WordGameCategoryView()
                .environmentObject(vm)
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

            VStack(alignment: .leading, spacing: 10) {
                Text(localized("wordquiz_difficulty_title"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                DifficultyCardsPicker(selected: $vm.selectedDifficulty)
            }
            .padding(.top, 4)

            VStack(spacing: 12) {
                ForEach(WordCategory.allCases) { cat in
                    NavigationLink {
                        WordGamePlayView(category: cat)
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
                .accessibilityLabel(localized("common_close"))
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

    @State private var pendingRestart: Bool = false


    @Environment(\.dismiss) private var dismiss

    var body: some View {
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
        .safeAreaInset(edge: .bottom) {
            guessArea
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

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showExitConfirm = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel(localized("common_close"))
            }
        }
        .onAppear {
            // Aynı category ekranına tekrar girince yeniden başlasın
            if vm.selectedCategory != category || vm.phase == .idle {
                vm.start(category: category)
            }
        }
        .onChange(of: vm.phase) { _, newValue in
            if newValue == .won || newValue == .lost {
                showResult = true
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
            }
        }
        .sheet(isPresented: $showResult, onDismiss: {
            if pendingRestart {
                vm.playAgain()
                pendingRestart = false
            }
        }) {
            WordGameResultView(
                category: category,
                onPlayAgain: {
                    // First dismiss the sheet, then restart in onDismiss to avoid UI flash
                    pendingRestart = true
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
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                    Text("\(vm.timeRemaining)s")
                }
                .font(.caption)
                .foregroundStyle(vm.timeRemaining <= 10 ? .red : .secondary)

                if vm.totalTime > 0 {
                    ProgressView(value: Double(vm.timeRemaining), total: Double(vm.totalTime))
                        .frame(width: 90)
                }
            }
        }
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

    var body: some View {
        VStack(spacing: 8) {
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
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.ultraThinMaterial)
        )
    }
}

private struct KeyButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(minWidth: 28)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(.ultraThinMaterial)
                )
        }
        .buttonStyle(.plain)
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
                    RoundedRectangle(cornerRadius: 10)
                        .fill(.ultraThinMaterial)
                )
        }
        .buttonStyle(.plain)
    }
}
}

// MARK: - Result

struct WordGameResultView: View {
    @EnvironmentObject private var vm: WordGameViewModel
    let category: WordCategory
    let onPlayAgain: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: vm.phase == .won ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .font(.system(size: 56))
                    .symbolRenderingMode(.hierarchical)

                Text(vm.phase == .won ? localized("wordquiz_won") : localized("wordquiz_lost"))
                    .font(.largeTitle.bold())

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

                HStack(spacing: 12) {
                    Button {
                        onPlayAgain()
                    } label: {
                        Text(localized("wordquiz_play_again"))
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
                        // kategori seçimine dönmek için sadece sheet'i kapatıyoruz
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

                Spacer(minLength: 8)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Components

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
