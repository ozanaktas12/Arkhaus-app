//
//  NewsService.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 13.09.2025.
//

import Foundation

// MARK: - News Topics (top level)
enum NewsTopic: String, CaseIterable, Identifiable {
    case ai = "AI"
    case blockchain = "Blockchain"
    case gaming = "Gaming"
    case web3Gaming = "Web3 Gaming"
    case startup = "Startup"
    case investment = "Investment"
    case tech = "Tech"
    case business = "Business"

    var id: String { rawValue }

    /// Lowercased keywords used for very light‑weight classification
    var keywords: [String] {
        switch self {
        case .ai:
            return [
                "ai","artificial intelligence","machine learning","ml","llm",
                "gpt","openai","anthropic","deepmind","stable diffusion",
                "genai","generative ai","multimodal","vision-language","agent",
                "rag","rlhf","transformer","lora","finetune","chatgpt","claude",
                "midjourney","dall-e","gemini","copilot","neural network"
            ]
        case .blockchain:
            return [
                "blockchain","crypto","web3","ethereum","bitcoin","solana",
                "polygon","defi","nft","layer 2","l2","staking","airdrops",
                "smart contract","evm","on-chain","onchain","rollup","dapp",
                "metamask","wallet","token","coin","altcoin","btc","eth"
            ]
        case .gaming:
            return [
                "game","gaming","xbox","playstation","ps5","nintendo",
                "switch","steam","dlss","ray tracing","fps","patch notes",
                "unreal","unity","godot","esports","tournament","gamer",
                "console","pc gaming","multiplayer","rpg","mmorpg"
            ]
        case .web3Gaming:
            return [
                "play-to-earn","p2e","web3 game","blockchain game","nft game",
                "gamefi","gaming nft","in-game token","metaverse game",
                "axie","stepn","illuvium","sandbox","decentraland"
            ]
        case .startup:
            return [
                "startup","founder","entrepreneur","y combinator","yc",
                "accelerator","incubator","seed round","series a","series b",
                "pivot","mvp","product-market fit","launch","bootstrapped",
                "unicorn","exit","acquihire"
            ]
        case .investment:
            return [
                "funding","valuation","venture capital","vc","angel investor",
                "investment","raise","round","equity","cap table","dilution",
                "term sheet","due diligence","investor","portfolio","fund"
            ]
        case .tech:
            return [
                "technology","innovation","hardware","software","saas","paas",
                "cloud","api","platform","framework","developer","engineering",
                "opensource","github","techcrunch","verge","wired"
            ]
        case .business:
            return [
                "acquire","acquisition","merger","m&a","ipo","partnership",
                "revenue","earnings","profit","growth","market","ceo","cfo",
                "strategy","competition","market share","enterprise","b2b","b2c"
            ]
        }
    }
}

// MARK: - Subtopics (second level for finer filtering)
enum NewsSubtopic: String, CaseIterable, Identifiable, Hashable {
    // AI
    case aiGenAI = "AI · GenAI"
    case aiLLMs = "AI · LLMs"
    case aiAgents = "AI · Agents"
    case aiResearch = "AI · Research"

    // Blockchain
    case chainDeFi = "Blockchain · DeFi"
    case chainNFT = "Blockchain · NFT"
    case chainLayer2 = "Blockchain · Layer2"
    case chainSecurity = "Blockchain · Security"
    case chainRegulation = "Blockchain · Regulation"

    // Gaming
    case gameEsports = "Gaming · Esports"
    case gameAAA = "Gaming · AAA Titles"
    case gameIndie = "Gaming · Indie"
    
    // Web3 Gaming
    case web3P2E = "Web3 Gaming · P2E"
    case web3Metaverse = "Web3 Gaming · Metaverse"
    
    // Startup
    case startupFunding = "Startup · Funding"
    case startupLaunch = "Startup · Launch"
    case startupGrowth = "Startup · Growth"
    
    // Investment
    case investVC = "Investment · VC"
    case investIPO = "Investment · IPO/Exit"

    var id: String { rawValue }

    /// parent top-level topic mapping
    var parent: NewsTopic {
        switch self {
        case .aiGenAI, .aiLLMs, .aiAgents, .aiResearch: 
            return .ai
        case .chainDeFi, .chainNFT, .chainLayer2, .chainSecurity, .chainRegulation: 
            return .blockchain
        case .gameEsports, .gameAAA, .gameIndie: 
            return .gaming
        case .web3P2E, .web3Metaverse:
            return .web3Gaming
        case .startupFunding, .startupLaunch, .startupGrowth:
            return .startup
        case .investVC, .investIPO:
            return .investment
        }
    }

    /// keyword list for subtopic classification (lowercased)
    var keywords: [String] {
        switch self {
        // AI
        case .aiGenAI:      
            return ["genai","generative ai","image generation","text-to-image","text-to-video","diffusion","midjourney","dall-e","stable diffusion"]
        case .aiLLMs:       
            return ["llm","gpt","claude","mistral","llama","gemini","chatgpt","instruct","token","context length","function calling"]
        case .aiAgents:     
            return ["agent","autonomous","tool use","function calling","langchain","autogpt","multi-agent","agentic"]
        case .aiResearch:   
            return ["arxiv","benchmark","sota","dataset","preprint","research","paper","neurips","icml","iclr","cvpr"]

        // Blockchain
        case .chainDeFi:        
            return ["defi","amm","dex","liquidity","yield","staking","lending","uniswap","aave","compound"]
        case .chainNFT:         
            return ["nft","ordinal","digital collectible","mint","marketplace","opensea","blur","magic eden"]
        case .chainLayer2:      
            return ["layer 2","l2","rollup","optimistic","zk","arbitrum","optimism","base","polygon","zkSync"]
        case .chainSecurity:    
            return ["hack","exploit","rug","breach","vulnerability","audit","security","attack","phishing"]
        case .chainRegulation:  
            return ["sec","cftc","regulation","regulator","approval","etf","compliance","license","lawsuit"]

        // Gaming
        case .gameEsports:  
            return ["esports","tournament","league","championship","competitive","pro player","team"]
        case .gameAAA:      
            return ["aaa","call of duty","gta","assassin's creed","fifa","elden ring","zelda","god of war"]
        case .gameIndie:    
            return ["indie","independent","small studio","kickstarter","early access","steam indie"]
        
        // Web3 Gaming
        case .web3P2E:
            return ["play-to-earn","p2e","earn","reward","in-game token","gamefi","axie","stepn"]
        case .web3Metaverse:
            return ["metaverse","virtual world","sandbox","decentraland","roblox","vr","avatar"]
        
        // Startup
        case .startupFunding:
            return ["seed","series a","series b","round","raise","funding","investment","capital"]
        case .startupLaunch:
            return ["launch","launched","debut","announce","unveil","introduce","beta","public release"]
        case .startupGrowth:
            return ["growth","scale","expansion","user","customer","revenue","milestone","unicorn"]
        
        // Investment
        case .investVC:
            return ["venture capital","vc","sequoia","a16z","kleiner","accel","investor","portfolio"]
        case .investIPO:
            return ["ipo","spac","exit","acquisition","merger","valuation","public offering","acquired"]
        }
    }
}

/// Helpers for classification
private func _normalized(_ s: String) -> String {
    s.lowercased()
}

// MARK: - News filtering
struct NewsFilter: Equatable {
    enum SortOrder: String, CaseIterable, Identifiable {
        case newestFirst = "Newest"
        case oldestFirst = "Oldest"
        var id: String { rawValue }
    }

    enum SourceLocale: String, CaseIterable, Identifiable {
        case all = "All"
        case turkish = "Turkish"
        case foreign = "Foreign"
        var id: String { rawValue }
    }

    /// Free‑text search across title and summary
    var query: String = ""

    /// If empty, accept all topics. Otherwise require intersection.
    var allowedTopics: Set<NewsTopic> = []

    /// (NEW) If empty, accept all subtopics. Otherwise require intersection.
    var allowedSubtopics: Set<NewsSubtopic> = []

    /// If set, only include items on/after this date
    var since: Date?

    /// If true, require an image/enclosure
    var imagesOnly: Bool = false

    /// Optional per-source cap to reduce dominance (0 = unlimited)
    var maxPerSource: Int = 0

    /// Sorting mode
    var sort: SortOrder = .newestFirst

    /// Source locale filter
    var sourceLocale: SourceLocale = .all
}

// MARK: - News aggregation service
enum NewsService {
    // In-memory cache for last results
    private static var _cache: [Article] = []
    private static var _cacheAt: Date? = nil
    private static let _cacheTTL: TimeInterval = 300 // 5 minutes
    /// Enhanced topic classifier (source-based + keyword-based)
    static func classifyTopics(for a: Article) -> Set<NewsTopic> {
        var hits: Set<NewsTopic> = []
        
        // 1. GUARANTEED TOPICS from source (100% reliable)
        hits.formUnion(a.guaranteedTopics)
        
        // 2. KEYWORD DETECTION (only if source allows it)
        if a.feedSource?.allowsSecondaryDetection ?? true {
            let text = (a.title + " " + (a.summary ?? "")).lowercased()
            for t in NewsTopic.allCases {
                // Only add if at least 2 keywords match (more strict)
                let matchCount = t.keywords.filter { text.contains($0) }.count
                if matchCount >= 2 {
                    hits.insert(t)
                }
            }
        }
        
        return hits
    }

    /// Subtopic classifier (title + summary keyword scan)
    static func classifySubtopics(for a: Article) -> Set<NewsSubtopic> {
        let text = _normalized((a.title + " " + (a.summary ?? "")))
        var hits: Set<NewsSubtopic> = []
        for st in NewsSubtopic.allCases {
            if st.keywords.contains(where: { text.contains($0) }) {
                hits.insert(st)
            }
        }
        return hits
    }

    /// Apply `NewsFilter` to a list of articles (pure function, UI can reuse)
    static func applyFilter(_ articles: [Article], filter: NewsFilter) -> [Article] {
        var result = articles

        // 1) Text query (title + summary)
        let q = filter.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            result = result.filter { a in
                let hay1 = a.title.lowercased()
                let hay2 = (a.summary ?? "").lowercased()
                return hay1.contains(q) || hay2.contains(q)
            }
        }

        // 2) Topic allow‑list (STRICT: must have at least one selected topic)
        if !filter.allowedTopics.isEmpty {
            result = result.filter { article in
                let articleTopics = classifyTopics(for: article)
                // STRICT MODE: Article must have at least one of the selected topics
                let hasSelectedTopic = !articleTopics.isDisjoint(with: filter.allowedTopics)
                
                // If article has no detected topics, exclude it (strict filtering)
                let hasAnyTopic = !articleTopics.isEmpty
                
                return hasSelectedTopic && hasAnyTopic
            }
        }

        // 2.5) Subtopic allow‑list (intersection)
        if !filter.allowedSubtopics.isEmpty {
            result = result.filter { article in
                let subs = classifySubtopics(for: article)
                return !subs.isDisjoint(with: filter.allowedSubtopics)
            }
        }

        // 2.7) Source locale (Turkish / Foreign / All)
        switch filter.sourceLocale {
        case .all:
            break
        case .turkish:
            result = result.filter { isTurkishArticle($0) }
        case .foreign:
            result = result.filter { !isTurkishArticle($0) }
        }

        // 3) Date threshold
        if let since = filter.since {
            result = result.filter { $0.date >= since }
        }

        // 4) Require image
        if filter.imagesOnly {
            result = result.filter { $0.imageURL != nil }
        }

        // 5) Sort
        switch filter.sort {
        case .newestFirst:
            result = result.sorted { $0.date > $1.date }
        case .oldestFirst:
            result = result.sorted { $0.date < $1.date }
        }

        // 6) Optional per-source cap to prevent dominance
        if filter.maxPerSource > 0 {
            var perSource: [String: Int] = [:]
            var capped: [Article] = []
            for a in result {
                let count = perSource[a.source, default: 0]
                if count < filter.maxPerSource {
                    capped.append(a)
                    perSource[a.source] = count + 1
                }
            }
            result = capped
        }

        return result
    }

    static func fetchAll() async -> [Article] {
        // If we have recent cache, return it immediately
        if let ts = _cacheAt, Date().timeIntervalSince(ts) < _cacheTTL, !_cache.isEmpty {
            // Return cached data instantly, skip background refresh for stability
            return _cache
        }
        
        // No cache or stale -> fetch fresh
        let fresh = await _fetchAllFresh()
        
        // Update cache
        _cache = fresh
        _cacheAt = Date()
        
        return fresh
    }

    static func fetchAll(filter: NewsFilter) async -> [Article] {
        let all = await fetchAll()
        return applyFilter(all, filter: filter)
    }

    // Helper to fetch all feeds fresh, parallel, deduped and sorted
    private static func _fetchAllFresh() async -> [Article] {
        #if DEBUG
        let overallStart = Date()
        print("📰 NewsService: Fetching all feeds...")
        #endif
        
        let result = await withTaskGroup(of: [Article].self) { group in
            for src in FeedSource.allCases {
                group.addTask { await fetchFeed(src) }
            }
            var all: [Article] = []
            for await chunk in group { 
                all.append(contentsOf: chunk) 
            }
            // Sort newest first and de-duplicate by link
            let sorted = all.sorted(by: { $0.date > $1.date })
            var seen = Set<String>()
            var unique: [Article] = []
            for a in sorted {
                let key = a.link.absoluteString
                if !seen.contains(key) { seen.insert(key); unique.append(a) }
            }
            return unique
        }
        
        #if DEBUG
        let totalTime = Date().timeIntervalSince(overallStart)
        print("📰 NewsService: TOTAL \(result.count) articles in \(String(format: "%.2f", totalTime))s")
        #endif
        
        return result
    }

    static func fetchFeed(_ src: FeedSource) async -> [Article] {
        #if DEBUG
        let start = Date()
        print("📡 Fetching: \(src.label)...")
        #endif
        
        do {
            var req = URLRequest(url: src.url)
            req.timeoutInterval = 10 // seconds
            req.cachePolicy = .reloadIgnoringLocalCacheData // Force fresh data
            
            let (data, _) = try await URLSession.shared.data(for: req)
            
            // ✅ Parse in BACKGROUND thread to avoid blocking UI
            let articles = await Task.detached(priority: .userInitiated) {
                RSSParser.parse(data: data, source: src.label, feedSource: src)
            }.value
            
            #if DEBUG
            let elapsed = Date().timeIntervalSince(start)
            print("✅ \(src.label): \(articles.count) articles in \(String(format: "%.2f", elapsed))s")
            #endif
            
            return articles
        } catch {
            #if DEBUG
            let elapsed = Date().timeIntervalSince(start)
            print("❌ \(src.label) FAILED after \(String(format: "%.2f", elapsed))s: \(error.localizedDescription)")
            #endif
            return []
        }
    }

    // Heuristic: Turkish if feed source is tr_* OR title/summary has Turkish-specific chars
    private static func isTurkishArticle(_ article: Article) -> Bool {
        if article.feedSource?.rawValue.hasPrefix("tr_") == true { return true }
        let text = (article.title + " " + (article.summary ?? "")).lowercased()
        let turkishChars = ["ç","ğ","ı","i̇","ö","ş","ü"]
        return turkishChars.contains(where: { text.contains($0) })
    }
}

// MARK: - Minimal RSS parser
enum RSSParser {
    struct Item {
        var title: String = ""
        var link: String = ""
        var pubDate: String = ""
        var description: String = ""
        var enclosureURL: String?
        var thumbnailURL: String?
        var contentHTML: String?
    }

    private static func firstImageURL(in html: String) -> URL? {
        let html = String(html.prefix(12000)) // scan only the first 12KB
        // very lightweight src/srcset matcher
        let pattern = #"<img[^>]+(?:src|data-src)\s*=\s*\"([^\"]+)\""#
        if let range = html.range(of: pattern, options: .regularExpression) {
            let tag = String(html[range])
            let srcPattern = #"(?:src|data-src)\s*=\s*\"([^\"]+)\""#
            if let sr = tag.range(of: srcPattern, options: .regularExpression) {
                let attr = String(tag[sr])
                if let q = attr.firstIndex(of: "\"") {
                    let rest = attr[attr.index(after: q)...]
                    if let q2 = rest.firstIndex(of: "\"") {
                        let urlStr = String(rest[..<q2])
                        return URL(string: urlStr)
                    }
                }
            }
        }
        return nil
    }

    static func parse(data: Data, source: String, feedSource: FeedSource) -> [Article] {
        let parser = XMLParser(data: data)
        let delegate = RSSDelegate(source: source)
        parser.delegate = delegate
        parser.parse()
        return delegate.items.compactMap { it in
            guard
                let linkURL = URL(string: it.link.trimmingCharacters(in: .whitespacesAndNewlines)),
                let date = (DateFormatter.rfc822.date(from: it.pubDate)
                            ?? ISO8601DateFormatter().date(from: it.pubDate))
            else { return nil }
            let img: URL? = {
                if let e = it.enclosureURL, let u = URL(string: e) { return u }
                if let t = it.thumbnailURL, let u = URL(string: t) { return u }
                if let html = it.contentHTML, let u = firstImageURL(in: html) { return u }
                if let u = firstImageURL(in: it.description) { return u }
                return nil
            }()
            let cleanTitle = it.title.trimmingCharacters(in: .whitespacesAndNewlines).htmlStripped()
            let cleanSummaryRaw = it.description.isEmpty ? nil : it.description.htmlStripped()
            return Article(
                title: cleanTitle,
                link: linkURL,
                date: date,
                summary: cleanSummaryRaw,
                imageURL: img,
                source: source,
                feedSource: feedSource  // Track the feed source
            )
        }
    }

    // Inner XML delegate
    private final class RSSDelegate: NSObject, XMLParserDelegate {
        let source: String
        init(source: String) { self.source = source }

        var items: [Item] = []
        private var current = Item()
        private var currentElement: String = ""
        private var buffer: String = ""

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
            currentElement = elementName.lowercased()
            buffer = ""
            if currentElement == "item" || currentElement == "entry" {
                current = Item()
            }
            // Atom style link with href
            if currentElement == "link", let href = attributeDict["href"], current.link.isEmpty {
                current.link = href
            }
            // Media RSS thumbnails
            if currentElement == "media:content" || currentElement == "media:thumbnail" {
                if let url = attributeDict["url"], current.thumbnailURL == nil {
                    current.thumbnailURL = url
                }
            }
            // Enclosure (keep as-is)
            if currentElement == "enclosure", let url = attributeDict["url"] {
                current.enclosureURL = url
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            buffer += string
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            let name = elementName.lowercased()
            let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)

            switch name {
            case "title": current.title += text
            case "link":
                if let href = extractHref(from: text) {
                    current.link = href
                } else if current.link.isEmpty {
                    current.link = text
                }
            case "pubdate", "updated", "published":
                current.pubDate = text
            case "description", "summary":
                if current.description.isEmpty { current.description = text }
            case "content", "content:encoded":
                // Keep a textual fallback; also store raw HTML for image extraction
                if current.description.isEmpty { current.description = text }
                if current.contentHTML == nil { current.contentHTML = buffer }
            case "item", "entry":
                if !current.title.isEmpty, !current.link.isEmpty {
                    items.append(current)
                }
            default: break
            }
            buffer = ""
        }

        private func extractHref(from s: String) -> String? {
            if s.contains("http") { return s }
            return nil
        }
    }
}

extension String {
    /// Convert simple HTML to plain text and collapse whitespace.
    /// ✅ OPTIMIZED: Uses lightweight regex instead of heavy NSAttributedString
    func htmlStripped() -> String {
        // Cheap early-exit: if there are no obvious HTML markers, just normalize whitespace
        if !self.contains("<") && !self.contains("&") {
            return self
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        // Cap to prevent excessive processing
        let capped = String(self.prefix(10000))
        
        // ✅ FAST: Use lightweight regex (skip NSAttributedString - it's VERY slow!)
        return capped
            // Remove HTML tags
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            // Decode common HTML entities
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            // Collapse whitespace
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Date helpers
extension DateFormatter {
    static let rfc822: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return f
    }()
}
