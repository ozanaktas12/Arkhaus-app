//
//  WordGameViewModel.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 18.12.2025.
//

import Foundation
import AudioToolbox
import Supabase

@MainActor
final class WordGameViewModel: ObservableObject {

    // MARK: - Types

    enum Phase: Equatable {
        case idle          // henüz başlamadı
        case playing       // aktif soru
        case roundWon      // soru doğru bitti
        case roundMissed   // soru kaçırıldı (oyun devam)
        case gameOver      // 3 soru kaçtı
    }

    enum GameDifficulty: Int, CaseIterable, Equatable {
        case easy = 1
        case medium = 2
        case hard = 3
    }

    typealias LeaderEntry = SupabaseManager.LeaderboardRow

    // MARK: - Published UI State

    @Published var phase: Phase = .idle

    /// Ses efektleri açık/kapalı (UI toggle'ını sonra bağlayacağız)
    @Published var isSoundEnabled: Bool = true

    /// UI animasyonlarını tetiklemek için (shake/flash)
    @Published var feedbackNonce: Int = 0
    @Published var lastGuessWasCorrect: Bool = false

    @Published var selectedCategory: WordCategory? = nil
    @Published var selectedDifficulty: GameDifficulty = .medium
    @Published var currentQuestion: WordQuestion? = nil

    @Published var attemptsLeft: Int = 3
    @Published var hintsLeft: Int = 0

    /// Skor ve oyun istatistikleri
    @Published var score: Int = 0
    @Published var bestScore: Int = 0
    @Published var streak: Int = 0
    @Published var missedQuestions: Int = 0
    @Published var questionsPlayed: Int = 0
    @Published var lastGain: Int = 0

    /// Leaderboard
    @Published var leaderboard: [LeaderEntry] = []
    @Published var isLoadingLeaderboard: Bool = false
    @Published var leaderboardError: String? = nil
    @Published var showConfetti: Bool = false

    var currentUserId: UUID? { supabase.client.auth.currentUser?.id }

    /// Kullanıcı inputu
    @Published var guessText: String = ""

    /// Hangi kutucuklar (index) hint ile açıldı?
    @Published var revealedIndices: Set<Int> = []

    /// UI'da toast/uyarı gibi göstermek için
    @Published var message: String? = nil

    /// İstersen UI'da eski yanlış tahminleri gösterebilirsin
    @Published var incorrectGuesses: [String] = []

    // MARK: - Timer (Timed Mode)

    /// Kalan süre (saniye)
    @Published var timeRemaining: Int = 0

    /// O round için toplam süre (UI'da progress için)
    @Published var totalTime: Int = 0

    // MARK: - Private

    private let maxAttempts = 3
    private let maxMissedQuestions = 3
    private let bestScoreKey = "wordquiz.bestScore"
    private var allQuestions: [WordQuestion] = []

    private var timer: Timer?
    private var wrongAttemptsThisQuestion: Int = 0
    private let supabase = SupabaseManager.shared

    // MARK: - Sound (System)

    // Not: SystemSoundID'ler Apple tarafından resmi olarak dokümante edilmez; çalışmayan bir cihaz/versiyon olursa ID'leri değiştiririz.
    private enum SystemSFX {
        static let success: SystemSoundID = 1109 // "Tock" benzeri kısa onay sesi
        static let error: SystemSoundID = 1073   // "error/alert" benzeri kısa ses (cihaza göre değişebilir)
    }

    private func playSystemSound(_ id: SystemSoundID) {
        guard isSoundEnabled else { return }
        AudioServicesPlaySystemSound(id)
    }

    // MARK: - Question Cycling (No immediate repeats)

    /// Key = "category|difficulty". Value = remaining questions in current shuffled cycle.
    private var questionQueues: [String: [WordQuestion]] = [:]

    /// Son soruyu hatırlayıp yeni cycle başında aynı sorunun gelmesini engellemek için.
    private var lastQuestionIdByKey: [String: String] = [:]

    private func queueKey(category: WordCategory, difficulty: GameDifficulty) -> String {
        "\(category.rawValue)|\(difficulty.rawValue)"
    }

    // MARK: - Init

    init() {
        self.allQuestions = Self.loadQuestionsFromBundle()
        self.bestScore = UserDefaults.standard.integer(forKey: bestScoreKeyForCurrentUser())
        // İstersen burada otomatik idle mesajı koyabiliriz
        if allQuestions.isEmpty {
            self.message = "Soru bankası yüklenemedi (word_questions.json)."
        }
    }

    // MARK: - Public API

    /// Kategori ekranına geri dönerken (çıkış onayıyla) oyunu temizler.
    func resetForExit() {
        stopTimer()
        phase = .idle
        selectedCategory = nil
        currentQuestion = nil

        attemptsLeft = maxAttempts
        hintsLeft = 0
        guessText = ""
        revealedIndices = []
        incorrectGuesses = []
        message = nil

        timeRemaining = 0
        totalTime = 0

        score = 0
        streak = 0
        missedQuestions = 0
        questionsPlayed = 0
        wrongAttemptsThisQuestion = 0
        lastGain = 0
    }

    func start(category: WordCategory) {
        // Yeni oturum: tüm sayaçları sıfırla
        selectedCategory = category
        guard let q = pickRandomQuestion(for: category, difficulty: selectedDifficulty) else {
            phase = .idle
            currentQuestion = nil
            message = "Bu kategoride soru bulunamadı."
            return
        }
        score = 0
        streak = 0
        missedQuestions = 0
        questionsPlayed = 0
        wrongAttemptsThisQuestion = 0
        lastGain = 0
        startRound(with: q, keepScore: true)
    }

    /// Sonraki soruya geç veya oyun bitti ise yeni oturumu başlat.
    func continueAfterResult() {
        guard let cat = selectedCategory else { return }

        if phase == .gameOver {
            start(category: cat) // yeni oturum
            return
        }

        guard let next = pickRandomQuestion(for: cat, difficulty: selectedDifficulty) else {
            phase = .idle
            message = "Yeni soru bulunamadı."
            return
        }
        startRound(with: next, keepScore: true)
    }

    /// Mini bar aksiyonları
    func deleteLastInput() {
        guard !guessText.isEmpty else { return }
        guessText.removeLast()
    }

    func clearInput() {
        guessText = ""
    }

    /// Ekran içi klavyeden harf ekleme (sistem klavyesi kullanmadan)
    func appendLetter(_ letter: String) {
        guard phase == .playing, currentQuestion != nil else { return }
        guard let ch = letter.first else { return }

        // Limit: kullanıcı sadece kalan boş harf slotları kadar yazabilsin
        if typedLettersOnly().count >= requiredInputCount { return }

        // Büyük/küçük İ sorunlarını azaltmak için POSIX upper
        let s = String(ch).uppercased(with: Locale(identifier: "en_US_POSIX"))
        guessText.append(contentsOf: s)
        message = nil
    }

    func submitGuess() {
        guard phase == .playing, let q = currentQuestion else { return }

        let typed = typedLettersOnly()
        let requiredLetters = requiredInputCount

        // boş tahmin
        if typed.isEmpty {
            message = "Tahmin boş olamaz."
            return
        }

        // uzunluk kontrolü (yanlışsa denemeyi yakmıyoruz)
        if typed.count != requiredLetters {
            message = "Tahmin \(requiredLetters) harf olmalı."
            return
        }

        // Kullanıcının boşluksuz inputunu, cevabın slotlarına göre boşluklu hale getir
        // Hint ile açılan harfler doğru harf ile doldurulur.
        let reconstructed = buildGuessFromTypedLetters(typed, slots: q.answerSlots, correctAnswer: q.normalizedAnswer)

        // doğru mu?
        if q.isCorrect(guess: reconstructed) {
            playSystemSound(SystemSFX.success)
            lastGuessWasCorrect = true
            feedbackNonce += 1

            handleCorrectAnswer(for: q)
            return
        }

        // yanlışsa feedback
        playSystemSound(SystemSFX.error)
        lastGuessWasCorrect = false
        feedbackNonce += 1

        // yanlışsa deneme düşür
        wrongAttemptsThisQuestion += 1
        attemptsLeft = max(0, maxAttempts - wrongAttemptsThisQuestion)
        incorrectGuesses.append(reconstructed)
        message = "Yanlış. Kalan deneme: \(attemptsLeft)"

        if wrongAttemptsThisQuestion >= maxAttempts {
            handleMissedQuestion(
                answer: q.normalizedAnswer,
                reason: "Bu soruyu bilemedin. Doğru cevap: \(q.normalizedAnswer)"
            )
        }
    }

    /// Hint = rastgele bir harfi aç (daha önce açılmamış bir index)
    func useHint() {
        guard phase == .playing, let q = currentQuestion else { return }
        guard hintsLeft > 0 else {
            message = "Hint hakkın kalmadı."
            return
        }

        let slots = q.answerSlots
        guard !slots.isEmpty else {
            message = "Cevap geçersiz."
            return
        }

        // Kullanıcının hali hazırda doldurduğu (açık olmayan) slotları bul;
        // Hint bu slotlardan seçilirse yazılan harfler kayar. Bunu engelliyoruz.
        let letterSlotIndices = slots.enumerated().compactMap { idx, slot -> Int? in
            if case .letter = slot { return idx }
            return nil
        }
        let openLetterSlots = letterSlotIndices.filter { !revealedIndices.contains($0) }
        let typedCount = typedLettersOnly().count
        let filledSlots = Set(openLetterSlots.prefix(typedCount))

        let candidates = openLetterSlots.filter { idx in
            !filledSlots.contains(idx)
        }

        guard let randomIndex = candidates.randomElement() else {
            message = "Tüm harfler zaten açık."
            return
        }

        revealedIndices.insert(randomIndex)
        hintsLeft -= 1
        // Başarılı hintte mesaj göstermiyoruz (alert çıkmasın)
        message = nil
    }

    /// UI yardımcıları
    var promptText: String { currentQuestion?.prompt ?? "" }

    /// Eski akışlarda kullanılan (sadece harf sayısı)
    var answerLength: Int { currentQuestion?.answerLength ?? 0 }

    /// Multi-word UI için: harfler + boşluklar dahil toplam slot sayısı
    var answerSlotCount: Int { currentQuestion?.answerSlotCount ?? 0 }
    
    /// Multi-word UI için slot dizisi (harf + boşluk)
    var answerSlots: [WordQuestion.AnswerSlot] { currentQuestion?.answerSlots ?? [] }

    /// Kalp göstergesi için toplam deneme
    var attemptsTotal: Int { maxAttempts }

    /// Ampul göstergesi için bu sorudaki toplam ipucu hakkı
    var hintsTotal: Int { currentQuestion?.hintAllowance ?? 0 }

    /// Kullanıcının bu turda yazması gereken harf sayısı (hint ile açılanlar hariç)
    var requiredInputCount: Int {
        guard let q = currentQuestion else { return 0 }
        return max(0, q.answerLetterCount - revealedIndices.count)
    }

    /// Caret (aktif kutu) için: sıradaki doldurulacak slot index'i
    var activeSlotIndex: Int? {
        guard let q = currentQuestion else { return nil }
        let slots = q.answerSlots

        let letterSlotIndices = slots.enumerated().compactMap { idx, slot -> Int? in
            if case .letter = slot { return idx }
            return nil
        }
        let openLetterSlots = letterSlotIndices.filter { !revealedIndices.contains($0) }

        let typedCount = typedLettersOnly().count
        guard typedCount < openLetterSlots.count else { return nil }
        return openLetterSlots[typedCount]
    }
    
    /// Kutucuk view'ında her index için harfi döndürmek için
    func revealedLetter(at index: Int) -> String {
        guard let q = currentQuestion else { return "" }

        let slots = q.answerSlots
        guard index >= 0, index < slots.count else { return "" }

        // space slot: render as empty (the View already creates a gap)
        if case .space = slots[index] { return "" }

        let answerChars = Array(q.normalizedAnswer)
        if revealedIndices.contains(index), index < answerChars.count {
            let ch = answerChars[index]
            return ch == " " ? "" : String(ch).uppercased(with: Locale(identifier: "en_US_POSIX"))
        }

        // Typed letters map only into non-revealed letter slots
        let typed = typedLettersOnly()

        let letterSlotIndices = slots.enumerated().compactMap { idx, slot -> Int? in
            if case .letter = slot { return idx }
            return nil
        }
        let openLetterSlots = letterSlotIndices.filter { !revealedIndices.contains($0) }

        guard let pos = openLetterSlots.firstIndex(of: index), pos < typed.count else { return "" }
        return String(typed[pos]).uppercased(with: Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - Internals

    // MARK: - Multi-word typing helpers

    /// User input -> letters only (spaces/tabs/newlines removed). We keep it simple: normalize whitespace then remove spaces.
    private func typedLettersOnly() -> [Character] {
        // On-screen keyboard input: we keep only A-Z style letters; also strip spaces just in case.
        let s = WordQuestion.normalize(guessText)
        return Array(s.filter { $0 != " " })
    }

    /// Builds a spaced guess string by flowing typed letters into the answer slots,
    /// while filling hinted letters with the correct answer.
    private func buildGuessFromTypedLetters(_ typed: [Character], slots: [WordQuestion.AnswerSlot], correctAnswer: String) -> String {
        let answerChars = Array(correctAnswer)
        var out: [Character] = []
        var ti = 0

        for (idx, slot) in slots.enumerated() {
            switch slot {
            case .space:
                out.append(" ")

            case .letter:
                // hinted letter -> use correct char
                if revealedIndices.contains(idx), idx < answerChars.count {
                    out.append(answerChars[idx])
                    continue
                }

                if ti < typed.count {
                    out.append(typed[ti])
                    ti += 1
                } else {
                    // should not happen due to validation; keep length consistent
                    out.append("_")
                }
            }
        }

        return String(out)
    }

    private func roundTimeSeconds(for answerLength: Int) -> Int {
        // İstersen daha sonra ayarlarla değiştirilebilir.
        if answerLength <= 5 { return 30 }
        if answerLength <= 8 { return 45 }
        return 60
    }

    private func startTimer(for q: WordQuestion) {
        stopTimer()

        let seconds = roundTimeSeconds(for: q.answerLength)
        totalTime = seconds
        timeRemaining = seconds

        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }

            // Timer closure actor-izole değildir; UI state değişikliklerini MainActor'a taşıyoruz.
            Task { @MainActor in
                guard self.phase == .playing else {
                    self.stopTimer()
                    return
                }

                self.timeRemaining -= 1
                if self.timeRemaining <= 0 {
                    self.timeRemaining = 0
                    self.handleMissedQuestion(
                        answer: WordQuestion.normalize(q.answer),
                        reason: "Süre bitti. Doğru cevap: \(WordQuestion.normalize(q.answer).uppercased(with: Locale(identifier: "en_US_POSIX")))"
                    )
                }
            }
        }

        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func startRound(with q: WordQuestion, keepScore: Bool = false) {
        currentQuestion = q
        phase = .playing

        attemptsLeft = maxAttempts
        hintsLeft = q.hintAllowance
        wrongAttemptsThisQuestion = 0
        if !keepScore {
            score = 0
            streak = 0
            missedQuestions = 0
            questionsPlayed = 0
        }

        guessText = ""
        revealedIndices = []
        incorrectGuesses = []
        message = nil

        startTimer(for: q)
    }

    // MARK: - Scoring & Round Outcome

    private func handleCorrectAnswer(for q: WordQuestion) {
        stopTimer()
        streak += 1
        let gained = pointsForCorrectAnswer(question: q)
        score += gained
        lastGain = gained
        updateBestScoreIfNeeded()
        showConfetti = true

        questionsPlayed += 1
        phase = .roundWon
        message = "Doğru! +\(gained) puan"
        wrongAttemptsThisQuestion = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.showConfetti = false
        }
        Task { await PointsService.claimDailyGamePoints() }
    }

    private func handleMissedQuestion(answer: String, reason: String) {
        stopTimer()
        streak = 0
        wrongAttemptsThisQuestion = 0
        questionsPlayed += 1
        missedQuestions += 1
        attemptsLeft = 0
        lastGain = 0

        let normalized = WordQuestion.normalize(answer).uppercased(with: Locale(identifier: "en_US_POSIX"))
        let msg = reason.isEmpty ? "Soru kaçtı. Doğru cevap: \(normalized)" : reason
        message = msg

        if missedQuestions >= maxMissedQuestions {
            phase = .gameOver
            updateBestScoreIfNeeded()
        } else {
            phase = .roundMissed
        }
    }

    private func pointsForCorrectAnswer(question: WordQuestion) -> Int {
        // Daha büyük sayılar: kelime uzunluğu ve zorluk ile ölçeklenir.
        let base = 500 + (question.answerLetterCount * 120) + (selectedDifficulty.rawValue * 150)

        // Yanlış deneme azaltması (negatif yok). 0 hata = 1.0, 1 hata = 0.8, 2 hata = 0.6
        let attemptPenalty = max(0.5, 1.0 - (Double(wrongAttemptsThisQuestion) * 0.20))

        // Süreye bağlı: kalan süre oranına göre 0.6 - 1.2 arası
        let timeRatio: Double
        if totalTime > 0 {
            timeRatio = max(0.0, min(1.0, Double(timeRemaining) / Double(totalTime)))
        } else {
            timeRatio = 1.0
        }
        let timeFactor = 0.6 + (0.6 * timeRatio)

        // Streak bonus: her ekstra doğru +10% çarpan
        let streakFactor = 1.0 + (Double(max(0, streak - 1)) * 0.10)

        let raw = Double(base) * attemptPenalty * timeFactor * streakFactor
        return max(100, Int(raw.rounded()))
    }

    private func updateBestScoreIfNeeded() {
        let key = bestScoreKeyForCurrentUser()
        if score > bestScore {
            bestScore = score
            UserDefaults.standard.set(score, forKey: key)
            Task { await submitBestScoreToLeaderboard(newScore: score) }
        }
    }

    // MARK: - Leaderboard (Supabase)

    private func currentDisplayName() -> String {
        // Eğer profilde display_name yoksa email ya da kısa user id'yi kullan
        if let session = supabase.session {
            if let fullNameJSON = session.user.userMetadata["full_name"],
               let name = fullNameJSON.stringValue,
               !name.isEmpty { return name }
            if let email = session.user.email { return email }
            return session.user.id.uuidString.prefix(8) + "…"
        }
        return "Guest"
    }

    private func bestScoreKeyForCurrentUser() -> String {
        if let uid = supabase.client.auth.currentUser?.id.uuidString {
            return "\(bestScoreKey).\(uid)"
        }
        return bestScoreKey // fallback (anon)
    }

    private func submitBestScoreToLeaderboard(newScore: Int) async {
        guard supabase.client.auth.currentUser != nil else { return }
        let name = currentDisplayName()

        // Sunucu tarafında en güvenlisi: leaderboard tablosunda ON CONFLICT ile greatest() kullanmak.
        // Bu çağrı yalnızca local best'i aşınca gidiyor; yine de backend'de greatest ile korunmalı.
        do {
            try await supabase.upsertLeaderboard(bestScore: newScore, displayName: name)
        } catch {
            // Sessizce yut; UI'ya mesaj basmıyoruz
            #if DEBUG
            print("❌ leaderboard upsert:", error)
            #endif
        }
    }

    func fetchLeaderboard(limit: Int = 50) async {
        await MainActor.run {
            isLoadingLeaderboard = true
            leaderboardError = nil
        }

        do {
            let rows = try await supabase.fetchLeaderboard(limit: limit)

            await MainActor.run {
                self.leaderboard = rows
                self.isLoadingLeaderboard = false
            }
        } catch {
            await MainActor.run {
                self.leaderboardError = error.localizedDescription
                self.isLoadingLeaderboard = false
            }
        }
    }

    private func pickRandomQuestion(for category: WordCategory, difficulty: GameDifficulty) -> WordQuestion? {
        let categoryPool = allQuestions.filter { $0.category == category }

        // difficulty nil ise medium kabul ediyoruz
        let filtered = categoryPool.filter { ($0.difficulty ?? GameDifficulty.medium.rawValue) == difficulty.rawValue }

        // Eğer o zorlukta soru yoksa kategori havuzunu kullan
        let pool = filtered.isEmpty ? categoryPool : filtered
        guard !pool.isEmpty else { return nil }

        let key = queueKey(category: category, difficulty: difficulty)

        // Mevcut queue (kalan sorular) veya yeni cycle
        var queue = questionQueues[key] ?? pool.shuffled()

        // Queue bitti -> yeni cycle başlat
        if queue.isEmpty {
            queue = pool.shuffled()

            // Yeni cycle'ın ilk sorusu bir öncekiyle aynı olmasın (mümkünse)
            if let lastId = lastQuestionIdByKey[key], queue.count > 1, queue.first?.id == lastId {
                // first ile random bir elemanı swapla
                let swapIndex = Int.random(in: 1..<queue.count)
                queue.swapAt(0, swapIndex)
            }
        }

        // Sıradaki soruyu al
        let next = queue.removeFirst()
        questionQueues[key] = queue
        lastQuestionIdByKey[key] = next.id
        return next
    }

    // MARK: - Loading

    private static func loadQuestionsFromBundle(filename: String = "word_questions") -> [WordQuestion] {
        guard let url = Bundle.main.url(forResource: filename, withExtension: "json") else {
            return []
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            return try decoder.decode([WordQuestion].self, from: data)
        } catch {
            // Xcode console'da hata görmek için
            print("[WordGame] JSON decode failed:", error)
            return []
        }
    }

    deinit {
        timer?.invalidate()
    }
}
