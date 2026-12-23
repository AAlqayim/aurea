import SwiftUI

struct Article: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let color: Color
    let sections: [(String, String)]
}

enum Journal {
    static let articles: [Article] = [
        Article(id: "pyramid", title: "Reading the note pyramid", subtitle: "Why a scent changes over the day", symbol: "triangle.fill", color: Theme.gold, sections: [
            ("Top notes", "The lightest, most volatile materials (citrus, herbs, airy fruits) reach your nose first and fade within 15–30 minutes. They set the first impression, which is why testing on paper alone can mislead you."),
            ("Heart notes", "Once the sparkle settles, the core of the composition appears: florals, spices and green accords. This phase lasts a few hours and is what most people will smell on you."),
            ("Base notes", "Heavy molecules like woods, resins, vanilla and musks evaporate slowly. They anchor the lighter notes and form the trail that lingers on skin and clothes, sometimes into the next day."),
            ("Tip", "Give any fragrance at least an hour on skin before deciding. Many scents you dislike in the first minute become favourites by the drydown."),
        ]),
        Article(id: "concentration", title: "EDT, EDP, Parfum: what changes", subtitle: "Concentration explained", symbol: "drop.fill", color: Theme.copper, sections: [
            ("Cologne", "Roughly 2–5% aromatic oils. Bright and short-lived, made for splashing generously on hot days."),
            ("Eau de Toilette", "Around 5–15%. Usually fresher and lighter in the opening, often lasting four to six hours."),
            ("Eau de Parfum", "Around 15–20%. Rounder, warmer and longer-lasting; the most common concentration today."),
            ("Parfum / Extrait", "20% and above. Dense and close to the skin, with impressive longevity but often less projection."),
            ("Good to know", "The same name in different concentrations can be reformulated with a different balance of notes, not just a stronger dose. Treat them as related but separate scents."),
        ]),
        Article(id: "families", title: "A tour of fragrance families", subtitle: "From fresh citrus to dark oud", symbol: "circle.hexagongrid.fill", color: Theme.color(forAccord: "Floral"), sections: [
            ("Fresh", "Citrus, aquatic and green scents. Clean, energetic and easy to wear in heat or at the office."),
            ("Floral", "From a single rose to abstract bouquets of white flowers. The largest family, ranging from airy to opulent."),
            ("Amber (oriental)", "Resins, vanilla, spices and balsams. Warm, enveloping and well suited to cold evenings."),
            ("Woody", "Cedar, sandalwood, vetiver, patchouli and oud. Dry, grounding and often unisex."),
            ("Gourmand", "Edible notes such as caramel, praline, coffee and tonka. Sweet, comforting and attention-grabbing."),
            ("Fougère & chypre", "Two classical structures: fougère blends lavender, coumarin and moss; chypre contrasts bergamot with mossy, woody depth."),
        ]),
        Article(id: "wear", title: "How to make it last", subtitle: "Application habits that actually work", symbol: "sparkles", color: Theme.color(forAccord: "Amber"), sections: [
            ("Moisturise first", "Fragrance clings better to hydrated skin. An unscented lotion before spraying can noticeably extend longevity."),
            ("Pulse points, not rubbing", "Spray the neck, chest and inner elbows. Rubbing wrists together warms and breaks up the top notes faster."),
            ("Clothes hold scent", "Fabric keeps fragrance far longer than skin, but test on an inconspicuous spot since some oils can stain."),
            ("Storage", "Heat, light and air degrade perfume. Keep bottles in their boxes, away from bathrooms and windows."),
            ("Hot climates", "In strong heat, scents project more and fade faster. Fewer sprays of something fresh often beats many sprays of something heavy."),
        ]),
        Article(id: "layering", title: "The art of layering", subtitle: "Combine scents into something personal", symbol: "square.3.layers.3d", color: Theme.color(forAccord: "Woody"), sections: [
            ("Start simple", "Pair a simple, linear scent (a single musk, wood or vanilla) with something more complex. Two complex compositions tend to clash."),
            ("Heavy first", "Apply the richer, heavier scent first and the lighter one on top so the fresher notes are not buried."),
            ("Shared notes", "Scents that share a note, such as a rose perfume and a rose-oud, usually blend seamlessly. Use the note pages in Aurae to find matches."),
        ]),
    ]

    static func article(_ id: String) -> Article? { articles.first { $0.id == id } }
}

struct JournalView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(Array(Journal.articles.enumerated()), id: \.element.id) { i, a in
                    NavigationLink(value: Route.article(a.id)) {
                        HStack(spacing: 14) {
                            Image(systemName: a.symbol)
                                .font(.system(size: 24))
                                .foregroundStyle(.black.opacity(0.65))
                                .frame(width: 60, height: 60)
                                .background(a.color.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(a.title).font(Theme.display(18)).foregroundStyle(Theme.cream).multilineTextAlignment(.leading)
                                Text(a.subtitle).font(Theme.label(13)).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .card()
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                    .appearIn(Double(i) * 0.06)
                }
                TabBarSpacer()
            }
            .padding(20)
        }
        .background(AmbientBackground())
        .navigationTitle("Journal")
    }
}

struct ArticleView: View {
    let articleId: String
    var body: some View {
        if let a = Journal.article(articleId) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: a.symbol)
                        .font(.system(size: 44))
                        .foregroundStyle(.black.opacity(0.6))
                        .frame(width: 96, height: 96)
                        .background(a.color.gradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .shadow(color: a.color.opacity(0.6), radius: 24)
                        .appearIn()
                    VStack(alignment: .leading, spacing: 6) {
                        Text(a.title).font(Theme.display(34)).foregroundStyle(Theme.cream)
                        Text(a.subtitle).font(Theme.label(15)).foregroundStyle(Theme.muted)
                    }
                    .appearIn(0.05)
                    ForEach(Array(a.sections.enumerated()), id: \.offset) { i, s in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(s.0).font(Theme.display(20)).foregroundStyle(Theme.gold)
                            Text(s.1).font(.system(size: 17, design: .default)).foregroundStyle(Theme.cream.opacity(0.9)).lineSpacing(5)
                        }
                        .appearIn(0.1 + Double(i) * 0.06)
                    }
                    TabBarSpacer()
                }
                .padding(24)
            }
            .background(AmbientBackground(colors: [a.color, Theme.copper]))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
