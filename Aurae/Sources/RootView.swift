import UIKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case discover, search, notes, collection, more
    var id: String { rawValue }
    var title: String {
        switch self {
        case .discover: "Discover"
        case .search: "Search"
        case .notes: "Notes"
        case .collection: "Shelf"
        case .more: "More"
        }
    }
    var symbol: String {
        switch self {
        case .discover: "sparkles"
        case .search: "magnifyingglass"
        case .notes: "leaf"
        case .collection: "square.stack.3d.up"
        case .more: "circle.grid.2x2"
        }
    }
}

struct RootView: View {
    @State private var tab: Tab = .discover
    @State private var paths: [Tab: NavigationPath] = [:]
    @ObservedObject private var engine = FragranticaEngine.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            // A system TabView only renders the visible tab (keeping the others' state),
            // so hidden tabs no longer run their animations in the background.
            TabView(selection: $tab) {
                ForEach(Tab.allCases) { t in
                    NavigationStack(path: binding(for: t)) {
                        screen(for: t)
                            .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                    }
                    .tag(t)
                    .toolbar(.hidden, for: .tabBar)
                }
            }
            AuraeTabBar(selection: $tab) { tapped in
                // Tapping the current tab pops to root.
                if tapped == tab { withAnimation(Theme.spring) { paths[tapped] = NavigationPath() } }
            }
        }
        .ignoresSafeArea(.keyboard)
        .background(FragranticaHost().frame(width: 1, height: 1))
        .sheet(isPresented: $engine.verifying) {
            VerificationSheet()
                .presentationDetents([.large])
                .interactiveDismissDisabled(false)
        }
    }

    private func binding(for t: Tab) -> Binding<NavigationPath> {
        Binding(get: { paths[t] ?? NavigationPath() }, set: { paths[t] = $0 })
    }

    @ViewBuilder
    private func screen(for t: Tab) -> some View {
        switch t {
        case .discover: DiscoverView()
        case .search: SearchView()
        case .notes: NotesView()
        case .collection: CollectionView()
        case .more: MoreView()
        }
    }

}


struct RouteDestination: View {
    let route: Route
    var body: some View {
        switch route {

        case .perfume(let id): PerfumeDetailView(perfumeId: id)
        case .brand(let id): BrandDetailView(brandId: id)
        case .perfumer(let id): PerfumerDetailView(perfumerId: id)
        case .note(let id): NoteDetailView(noteId: id)
        case .accord(let name): AccordView(accord: name)
        case .family(let name): FamilyView(family: name)
        case .article(let id): ArticleView(articleId: id)
        case .live(let ref):
            if ref.slug.hasPrefix("frag:"), let f = FragranticaRef(url: String(ref.slug.dropFirst(5))) {
                FragranticaPerfumeView(ref: f)
            } else {
                LivePerfumeView(ref: ref)
            }
        case .fragrantica(let ref): FragranticaPerfumeView(ref: ref)
        case .liveHouse(let name): LiveHouseView(name: name)
        case .liveFamily(let id): LiveFamilyView(familyId: id)
        case .liveNote(let name): LiveNoteView(name: name)
        case .compare: CompareView()
        case .brands: BrandsView()
        case .perfumers: PerfumersView()
        case .journal: JournalView()
        }
    }
}

struct AuraeTabBar: View {
    @Binding var selection: Tab
    var onTap: (Tab) -> Void
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases) { t in
                Button {
                    onTap(t)
                    withAnimation(Theme.bouncy) { selection = t }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .symbolEffect(.bounce.down, value: selection == t)
                        Text(t.title).font(Theme.label(10, .semibold))
                    }
                    .foregroundStyle(selection == t ? Theme.ink : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if selection == t {
                            Capsule()
                                .fill(Theme.accent)
                                .matchedGeometryEffect(id: "tab", in: ns)
                                .shadow(color: Theme.gold.opacity(0.45), radius: 10, y: 4)
                        }
                    }
                }
                .buttonStyle(PressableStyle(scale: 0.9))
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Bottom spacer so content clears the floating tab bar.
struct TabBarSpacer: View {
    var body: some View { Color.clear.frame(height: 96) }
}

/// Keeps the edge-swipe back gesture working on screens with a custom (hidden) navigation bar.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
