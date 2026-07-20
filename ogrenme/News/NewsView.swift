import SwiftUI
import SafariServices

//
//  NewsView.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 13.09.2025.
//

struct NewsView: View {
    @State private var articles: [Article] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var filter = NewsFilter()
    @State private var showFilters = false
    @State private var loadTask: Task<Void, Never>? = nil
    @State private var hasLoadedOnce = false
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme

    private var displayedArticles: [Article] {
        NewsService.applyFilter(articles, filter: filter)
    }
    

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if isLoading {
                    ProgressView().tint(DS.Color.accent1)
                } else if let error {
                    Text(error).foregroundStyle(.red)
                } else {
                    if showFilters {
                        filterCard
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    List(displayedArticles) { a in
                        ArticleRow(article: a)
                            .listRowBackground(DS.Color.bg)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(DS.Color.bg)
            .navigationTitle("News")
            .toolbarTitleDisplayMode(.inline)
            .tint(DS.Color.accent1)
            .toolbarColorScheme(colorSchemeForToolbar, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .preferredColorScheme(preferredColorScheme)
            .searchable(text: $filter.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Başlık ara")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        withAnimation(.easeInOut) { showFilters.toggle() }
                    } label: {
                        Label("Filtre", systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
            }
        }
        .onAppear {
            // Only load once when view first appears
            if !hasLoadedOnce && !isLoading {
                loadTask?.cancel()
                loadTask = Task {
                    await load()
                    await MainActor.run { hasLoadedOnce = true }
                }
            }
        }
        .onDisappear {
            loadTask?.cancel()
            loadTask = nil
        }
        .refreshable { 
            loadTask?.cancel()
            loadTask = nil
            await load() 
        }
    }
    
    // MARK: - Filter Card
    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Başlık ara", text: $filter.query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(DS.Color.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(DS.Color.stroke)
            )

            // Source locale (TR / Foreign / All)
            HStack(spacing: 8) {
                ForEach(NewsFilter.SourceLocale.allCases, id: \.self) { locale in
                    Button {
                        filter.sourceLocale = locale
                    } label: {
                        Text(labelFor(locale))
                            .font(.footnote.weight(.semibold))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(filter.sourceLocale == locale ? DS.Color.accent1 : DS.Color.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(filter.sourceLocale == locale ? DS.Color.accent1 : DS.Color.stroke, lineWidth: 1)
                            )
                            .foregroundStyle(filter.sourceLocale == locale ? SwiftUI.Color(light: .white, dark: .black) : DS.Color.text)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Sort buttons
            HStack(spacing: 8) {
                sortButton(title: "En yeni", systemImage: "arrow.down.circle", order: .newestFirst)
                sortButton(title: "En eski", systemImage: "arrow.up.circle", order: .oldestFirst)
            }

            // Topics (Web3 Gaming hariç)
            VStack(alignment: .leading, spacing: 8) {
                Text("Konu seç").font(.caption).foregroundStyle(.secondary)
                let topics = NewsTopic.allCases.filter { $0 != .web3Gaming }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                    ForEach(topics, id: \.self) { t in
                        TopicChip(
                            topic: t,
                            isSelected: filter.allowedTopics.contains(t)
                        ) {
                            if filter.allowedTopics.contains(t) {
                                filter.allowedTopics.remove(t)
                            } else {
                                filter.allowedTopics.insert(t)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(DS.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke))
        .shadow(color: SwiftUI.Color(light: .black.opacity(0.05), dark: .black.opacity(0.3)),
                radius: DS.Metric.shadow, x: 0, y: 4)
        .padding(.horizontal)
    }

    private func sortButton(title: String, systemImage: String, order: NewsFilter.SortOrder) -> some View {
        Button {
            filter.sort = order
        } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.footnote.weight(.semibold))
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(filter.sort == order ? DS.Color.accent1 : DS.Color.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(filter.sort == order ? DS.Color.accent1 : DS.Color.stroke, lineWidth: 1)
            )
            .foregroundStyle(filter.sort == order ? SwiftUI.Color(light: .white, dark: .black) : DS.Color.text)
        }
        .buttonStyle(.plain)
    }

    private func labelFor(_ locale: NewsFilter.SourceLocale) -> String {
        switch locale {
        case .all: return "Hepsi"
        case .turkish: return "Türkçe"
        case .foreign: return "Yabancı"
        }
    }

    // MARK: - Color Scheme Helpers
    private var preferredColorScheme: ColorScheme? {
        switch userPreferredColorScheme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
    
    private var colorSchemeForToolbar: ColorScheme {
        if let preferred = preferredColorScheme {
            return preferred
        }
        return systemColorScheme
    }

    private func load() async {
        // Guard: Prevent double-loading with stronger check
        let shouldLoad = await MainActor.run { !isLoading }
        guard shouldLoad else { 
            #if DEBUG
            print("⚠️ NewsView: Load already in progress, skipping...")
            #endif
            return 
        }
        
        #if DEBUG
        print("📰 NewsView: Starting load...")
        let startTime = Date()
        #endif
        
        await MainActor.run { 
            isLoading = true
            error = nil
        }
        
        // Check if task was cancelled before starting heavy work
        if Task.isCancelled {
            await MainActor.run { isLoading = false }
            return
        }
        
        // Fetch articles (no timeout needed - RSS feeds are fast!)
        let all = await NewsService.fetchAll()
        
        #if DEBUG
        let elapsed = Date().timeIntervalSince(startTime)
        print("📰 NewsView: Loaded \(all.count) articles in \(String(format: "%.2f", elapsed))s")
        #endif
        
        // Check cancellation before updating UI
        if Task.isCancelled {
            await MainActor.run { isLoading = false }
            return
        }
        
        await MainActor.run {
            self.articles = all
            self.error = nil
            self.isLoading = false
        }
    }
}

struct ArticleRow: View {
    let article: Article
    @State private var open = false
    var body: some View {
        Button {
            open = true
        } label: {
            ArkCard {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(article.title)
                            .font(.arkBody(16).weight(.semibold))
                            .foregroundStyle(DS.Color.text)
                            .multilineTextAlignment(.leading)
                        Text(article.source + " • " + RelativeDateTimeFormatter.abbreviated.localizedString(for: article.date, relativeTo: Date()))
                            .font(.arkBody(12))
                            .foregroundStyle(DS.Color.subtext)
                        if let s = article.summary, !s.isEmpty {
                            Text(s.replacingOccurrences(of: "&amp;", with: "&"))
                                .font(.arkBody(12))
                                .foregroundStyle(DS.Color.subtext)
                                .lineLimit(3)
                        }
                    }
                    Spacer()
                    if let img = article.imageURL {
                        AsyncImage(url: img) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                Color.clear
                            }
                        }
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DS.Color.stroke))
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) {
            SafariWebView(url: article.link)
                .ignoresSafeArea()
        }
    }
}

extension RelativeDateTimeFormatter {
    static let abbreviated: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()
}

struct SafariWebView: UIViewControllerRepresentable {
    let url: URL
    @Environment(\.colorScheme) var colorScheme
    
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredBarTintColor = colorScheme == .dark ? UIColor(white: 0.12, alpha: 1) : UIColor.white
        vc.preferredControlTintColor = colorScheme == .dark ? UIColor.white : UIColor.black
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

struct TopicChip: View {
    let topic: NewsTopic
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(topic.rawValue)
                .font(.arkBody(13).weight(.semibold))
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .frame(minWidth: 0)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isSelected ? DS.Color.accent1 : DS.Color.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? DS.Color.accent1 : DS.Color.stroke, lineWidth: isSelected ? 2 : 1)
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? SwiftUI.Color(light: .white, dark: .black) : DS.Color.text)
    }
}
