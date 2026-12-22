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
        case .discover: "house"
        case .search: "magnifyingglass"
        case .notes: "leaf"
        case .collection: "books.vertical"
        case .more: "ellipsis"
        }
    }
}

struct RootView: View {
    @State private var tab: Tab = .discover
    @State private var paths: [Tab: NavigationPath] = [:]
    @ObservedObject private var browser = BrowserLoader.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            // A system TabView only renders the visible tab (keeping the others' state),
            // so hidden tabs no longer run their animations in the background.
            TabView(selection: $tab) {
                ForEach(Tab.allCases) { t in
                    NavigationStack(path: binding(for: t)) {
                        screen(for: t)
                            .environment(\.navigate, NavigateAction { route in
                                var p = paths[t] ?? NavigationPath()
                                p.append(route)
                                paths[t] = p
                            })
                            .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
                    }
                    .modifier(TabEntrance(active: tab == t))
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
        .onAppear {
            guard Demo.isOn else { return }
            if let t = Demo.tab { tab = t }
            if let r = Demo.route { var p = NavigationPath(); p.append(r); paths[.discover] = p }
        }
        .sheet(isPresented: $browser.verifying) {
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
            if ref.slug.hasPrefix("web:") {
                let key = String(ref.slug.dropFirst(4))
                WebPerfumeView(perfume: WebPerfume(fragranticaURL: key) ?? WebPerfume(parfumoURL: key) ?? WebPerfume(name: ref.name, house: ref.house))
            } else {
                LivePerfumeView(ref: ref)
            }
        case .web(let p): WebPerfumeView(perfume: p)
        case .top: TopChartsView()
        case .layering: LayeringView()
        case .similar(let name, let house): SimilarView(name: name, house: house)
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
                    VStack(spacing: 5) {
                        Image(systemName: t.symbol)
                            .font(.system(size: 17, weight: selection == t ? .medium : .light))
                            .frame(height: 22)
                        Text(t.title).font(.system(size: 10, weight: .medium))
                        ZStack {
                            if selection == t {
                                Capsule().fill(Theme.gold).frame(width: 14, height: 2)
                                    .matchedGeometryEffect(id: "tab", in: ns)
                            }
                        }
                        .frame(height: 2)
                    }
                    .foregroundStyle(selection == t ? Theme.cream : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.ink.opacity(0.82))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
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


/// Each tab fades and settles in when you switch to it, instead of cutting.
struct TabEntrance: ViewModifier {
    let active: Bool
    @State private var shown = true
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 6)
            .onChange(of: active) { _, isActive in
                guard isActive else { return }
                shown = false
                withAnimation(.smooth(duration: 0.32)) { shown = true }
            }
    }
}


/// Pushes a route onto the current tab's stack, for code that navigates without a NavigationLink.
struct NavigateAction {
    let push: (Route) -> Void
    init(_ push: @escaping (Route) -> Void) { self.push = push }
    func callAsFunction(_ route: Route) { push(route) }
}

private struct NavigateKey: EnvironmentKey {
    static let defaultValue = NavigateAction { _ in }
}

extension EnvironmentValues {
    var navigate: NavigateAction {
        get { self[NavigateKey.self] }
        set { self[NavigateKey.self] = newValue }
    }
}
