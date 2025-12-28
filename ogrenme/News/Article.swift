import Foundation

// MARK: - Article model
struct Article: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let link: URL
    let date: Date
    let summary: String?
    let imageURL: URL?
    let source: String
    let feedSource: FeedSource?  // Track which feed this came from
    
    // Computed: guaranteed topics from source
    var guaranteedTopics: Set<NewsTopic> {
        feedSource?.guaranteedTopics ?? []
    }
}

// MARK: - Feed sources (AI • Blockchain • Gaming • Startup • Business)
enum FeedSource: String, CaseIterable {
    // AI & Tech
    case ai_verge        = "https://www.theverge.com/ai-artificial-intelligence/rss"
    case ai_mit          = "https://news.mit.edu/topic/artificial-intelligence2.xml"
    case ai_venturebeat  = "https://venturebeat.com/category/ai/feed/"
    case tech_techcrunch = "https://techcrunch.com/feed/"
    
    // Blockchain & Crypto
    case chain_coindesk  = "https://www.coindesk.com/arc/outboundfeeds/rss/"
    case chain_cointele  = "https://cointelegraph.com/rss"
    case chain_theblock  = "https://www.theblock.co/rss.xml"
    case chain_decrypt   = "https://decrypt.co/feed"
    
    // Gaming
    case gaming_polygon  = "https://www.polygon.com/rss/index.xml"
    case gaming_ign      = "https://feeds.ign.com/ign/all"
    case gaming_pcgamer  = "https://www.pcgamer.com/feed/"
    
    // Startup & Business
    case startup_tc      = "https://techcrunch.com/category/startups/feed/"
    case business_forbes = "https://www.forbes.com/innovation/feed/"
    case business_wired  = "https://www.wired.com/feed/category/business/latest/rss"
    
    // Turkish Tech
    case tr_webrazzi     = "https://webrazzi.com/feed/"
    case tr_shiftdelete  = "https://shiftdelete.net/feed"

    var label: String {
        switch self {
        // AI & Tech
        case .ai_verge: return "The Verge (AI)"
        case .ai_mit: return "MIT News (AI)"
        case .ai_venturebeat: return "VentureBeat (AI)"
        case .tech_techcrunch: return "TechCrunch"
        
        // Blockchain
        case .chain_coindesk: return "CoinDesk"
        case .chain_cointele: return "CoinTelegraph"
        case .chain_theblock: return "The Block"
        case .chain_decrypt: return "Decrypt"
        
        // Gaming
        case .gaming_polygon: return "Polygon"
        case .gaming_ign: return "IGN"
        case .gaming_pcgamer: return "PC Gamer"
        
        // Startup & Business
        case .startup_tc: return "TechCrunch (Startups)"
        case .business_forbes: return "Forbes Innovation"
        case .business_wired: return "WIRED Business"
        
        // Turkish
        case .tr_webrazzi: return "Webrazzi"
        case .tr_shiftdelete: return "ShiftDelete"
        }
    }
    
    /// Guaranteed topics for this feed source (100% reliable)
    var guaranteedTopics: Set<NewsTopic> {
        switch self {
        // AI & Tech
        case .ai_verge: return [.ai, .tech]
        case .ai_mit: return [.ai]
        case .ai_venturebeat: return [.ai, .tech]
        case .tech_techcrunch: return [.tech]
        
        // Blockchain
        case .chain_coindesk: return [.blockchain]
        case .chain_cointele: return [.blockchain]
        case .chain_theblock: return [.blockchain]
        case .chain_decrypt: return [.blockchain]
        
        // Gaming
        case .gaming_polygon: return [.gaming]
        case .gaming_ign: return [.gaming]
        case .gaming_pcgamer: return [.gaming]
        
        // Startup & Business
        case .startup_tc: return [.startup, .investment, .tech]
        case .business_forbes: return [.business, .investment, .tech]
        case .business_wired: return [.business, .tech]
        
        // Turkish - Mixed content
        case .tr_webrazzi: return [.tech, .startup]
        case .tr_shiftdelete: return [.tech]
        }
    }
    
    /// Whether this source allows secondary keyword-based detection
    var allowsSecondaryDetection: Bool {
        switch self {
        // Narrow sources - no secondary detection needed
        case .ai_mit, .ai_venturebeat: return false
        case .chain_coindesk, .chain_cointele, .chain_theblock, .chain_decrypt: return false
        case .gaming_polygon, .gaming_ign, .gaming_pcgamer: return false
        
        // Broad sources - allow secondary detection
        case .ai_verge, .tech_techcrunch, .startup_tc: return true
        case .business_forbes, .business_wired: return true
        case .tr_webrazzi, .tr_shiftdelete: return true
        }
    }

    var url: URL { URL(string: rawValue)! }
}
