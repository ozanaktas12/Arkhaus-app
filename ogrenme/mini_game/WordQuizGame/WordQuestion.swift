//
//  WordQuestion.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 18.12.2025.
//

import Foundation

// MARK: - Categories

enum WordCategory: String, Codable, CaseIterable, Identifiable {
    case blockchainWeb3 = "blockchain_web3"
    case ai = "ai"
    case gaming = "gaming"
    case startup = "startup"
    case finance = "finans"

    var id: String { rawValue }

    /// UI'da göstereceğimiz isim
    var displayName: String {
        switch self {
        case .blockchainWeb3: return "Blockchain / Web3"
        case .ai: return "AI"
        case .gaming: return "Gaming"
        case .startup: return "Startup"
        case .finance: return "Finans"
        }
    }
}

// MARK: - Question Model

struct WordQuestion: Identifiable, Codable, Hashable {
    /// JSON içinde string id kullanacağız ("b1", "ai_03" gibi)
    let id: String
    let category: WordCategory
    let prompt: String
    let answer: String
    /// Metin ipuçları (isteğe bağlı). Bizim "harf açma" hint sistemimiz ayrı çalışacak.
    let hints: [String]

    /// Doğru/yanlış sonrası kısa öğrenme açıklaması (isteğe bağlı)
    let explanation: String?

    let difficulty: Int?

    init(
        id: String,
        category: WordCategory,
        prompt: String,
        answer: String,
        hints: [String] = [],
        explanation: String? = nil,
        difficulty: Int? = nil
    ) {
        self.id = id
        self.category = category
        self.prompt = prompt
        self.answer = answer
        self.hints = hints
        self.explanation = explanation
        self.difficulty = difficulty
    }

    /// Cevabın normalize edilmiş hali (boşluklar tek boşluk olacak şekilde korunur)
    var normalizedAnswer: String { Self.normalize(answer) }

    /// UI'da toplam slot sayısı (harfler + boşluk slotları)
    var answerSlotCount: Int { answerSlots.count }

    /// Hint hesaplamak için sadece harf/rakam sayısı (boşluklar hariç)
    var answerLetterCount: Int {
        normalizedAnswer.filter { $0 != " " }.count
    }

    /// Cevabı UI slotlarına çevirir (boşluklar kutu değil aralık olarak render edilecek)
    var answerSlots: [AnswerSlot] { Self.slots(from: answer) }

    /// Eski akışlarda kullanılan uzunluk (şimdilik harf/rakam sayısı).
    /// Not: Multi-word UI'a geçtiğimizde Play ekranında `answerSlotCount` / `answerSlots` kullanılacak.
    var answerLength: Int { answerLetterCount }

    /// Hint hakkı: <=5 -> 1, 6-8 -> 2, >=9 -> 3
    var hintAllowance: Int {
        let n = answerLetterCount
        if n <= 5 { return 1 }
        if (6...8).contains(n) { return 2 }
        return 3
    }

    /// Guess ile answer'ı aynı formatta karşılaştırmak için
    func isCorrect(guess: String) -> Bool {
        Self.canonical(guess) == Self.canonical(answer)
    }

    /// UI'da göstermek için (nil ise boş döner)
    var explanationText: String { explanation ?? "" }

    /// Normalize (DISPLAY):
    /// - trim
    /// - whitespace'i tek boşluğa indir (\t, \n, çoklu boşluklar)
    /// - boşlukları KORUR (multi-word cevaplar için)
    static func normalize(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    /// Canonical (COMPARE):
    /// - normalize eder (boşluklar tek boşluk)
    /// - en_US_POSIX ile lowercased (Türkçe İ/ı sürprizlerini azaltmak için)
    /// Not: Boşluklar KALIR; kullanıcı boşluğu yazmazsa yanlış sayılır.
    static func canonical(_ s: String) -> String {
        let posix = Locale(identifier: "en_US_POSIX")
        return normalize(s).lowercased(with: posix)
    }

    enum AnswerSlot: Equatable {
        case letter(Character)
        case space
    }

    /// Cevabı UI slotlarına böler: boşluklar `.space` olur.
    static func slots(from answer: String) -> [AnswerSlot] {
        Array(normalize(answer)).map { ch in
            ch == " " ? .space : .letter(ch)
        }
    }
}
