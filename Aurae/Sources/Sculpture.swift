import SwiftUI

/// 3D still lifes for scent families and individual notes, modelled and rendered in Blender for Aurae.
enum Sculpture {
    private static let families: [String: String] = [
        "citrus": "citrus", "floral": "floral", "white floral": "jasmine", "rose": "rose", "powdery": "iris", "yellow floral": "ylang", "iris": "iris",
        "fruity": "fruity", "cherry": "fruity", "spicy": "spicy", "warm spicy": "cinnamon", "fresh spicy": "pinkpepper", "soft spicy": "cardamom", "cinnamon": "cinnamon",
        "aromatic": "aromatic", "lavender": "aromatic", "herbal": "rosemary", "green": "green", "marine": "marine", "aquatic": "marine", "ozonic": "fresh", "salty": "seasalt",
        "fresh": "fresh", "woody": "woody", "oud": "oud", "amber": "amber", "balsamic": "benzoin", "gourmand": "gourmand", "vanilla": "gourmand", "sweet": "caramel", "caramel": "caramel",
        "musk": "musk", "musky": "musk", "leather": "leather", "smoky": "incense", "incense": "incense", "boozy": "cognac", "rum": "rum", "patchouli": "patchouli",
        "almond": "almond", "nutty": "almond", "tobacco": "tobacco", "earthy": "vetiver", "mossy": "oakmoss", "aldehydic": "aldehydes", "honey": "honey", "coffee": "coffee",
        "chocolate": "cacao", "cacao": "cacao", "coconut": "coconut", "tropical": "pineapple", "violet": "violet", "tuberose": "tuberose", "conifer": "pine", "animalic": "civet",
        "anis": "spicy", "tea": "greentea",
    ]
    private static let notes: [String: String] = [
        "aldehydes": "aldehydes", "almond": "almond", "amber": "amber", "ambergris": "ambergris", "ambroxan": "ambroxan", "ambrox": "ambroxan", "apple": "apple", "red apple": "apple",
        "green apple": "greenapple", "granny smith": "greenapple", "artemisia": "artemisia", "wormwood": "artemisia", "bamboo": "bamboo", "benzoin": "benzoin", "bergamot": "bergamot",
        "birch": "birch", "black pepper": "blackpepper", "pepper": "blackpepper", "pink pepper": "pinkpepper", "sichuan pepper": "sichuan", "szechuan pepper": "sichuan",
        "black tea": "blacktea", "green tea": "greentea", "tea": "greentea", "matcha": "greentea", "blackcurrant": "blackcurrant", "black currant": "blackcurrant", "cassis": "blackcurrant",
        "cacao": "cacao", "cocoa": "cacao", "chocolate": "cacao", "dark chocolate": "cacao", "calone": "calone", "caramel": "caramel", "toffee": "caramel", "cardamom": "cardamom",
        "carnation": "carnation", "cashmeran": "cashmeran", "cedar": "cedar", "cedarwood": "cedar", "cherry": "fruity", "cherries": "fruity", "cinnamon": "cinnamon", "civet": "civet",
        "clary sage": "clarysage", "clove": "clove", "cloves": "clove", "coconut": "coconut", "coffee": "coffee", "cognac": "cognac", "whiskey": "cognac", "whisky": "cognac", "brandy": "cognac",
        "cumin": "cumin", "cypress": "cypress", "fig": "fig", "freesia": "freesia", "geranium": "geranium", "ginger": "ginger", "grapefruit": "grapefruit", "guaiac wood": "guaiac", "guaiac": "guaiac",
        "honey": "honey", "honeysuckle": "honeysuckle", "incense": "incense", "iris": "iris", "iso e super": "isoesuper", "jasmine": "jasmine", "jasmine sambac": "jasmine", "labdanum": "labdanum",
        "cistus": "labdanum", "lavender": "aromatic", "lavandin": "aromatic", "leather": "leather", "suede": "leather", "lemon": "lemon", "licorice": "licorice", "lily of the valley": "lilyvalley",
        "muguet": "lilyvalley", "lime": "lime", "lotus": "floral", "water lily": "floral", "lychee": "lychee", "litchi": "lychee", "vanilla": "gourmand", "magnolia": "magnolia",
        "mandarin": "citrus", "mandarin orange": "citrus", "tangerine": "citrus", "clementine": "citrus", "orange": "citrus", "blood orange": "citrus", "melon": "melon", "cantaloupe": "melon",
        "mint": "mint", "peppermint": "mint", "spearmint": "mint", "musk": "musk", "musks": "musk", "myrrh": "myrrh", "opoponax": "myrrh", "neroli": "neroli", "nutmeg": "nutmeg",
        "oakmoss": "oakmoss", "oak moss": "oakmoss", "moss": "oakmoss", "olibanum": "olibanum", "frankincense": "olibanum", "orange blossom": "orangeblossom", "orris": "orris", "orris root": "orris",
        "oud": "oud", "agarwood": "oud", "agarwood oud": "oud", "papyrus": "papyrus", "patchouli": "patchouli", "peach": "peach", "pear": "pear", "peony": "peony", "petitgrain": "petitgrain", "pine": "pine",
        "pine needles": "pine", "pineapple": "pineapple", "plum": "plum", "praline": "praline", "red berries": "redberries", "raspberry": "redberries", "raspberries": "redberries", "rose": "rose",
        "turkish rose": "turkishrose", "damask rose": "turkishrose", "may rose": "turkishrose", "rosemary": "rosemary", "rum": "rum", "saffron": "saffron", "sage": "sage", "sandalwood": "sandalwood",
        "sea notes": "marine", "sea water": "marine", "seawater": "marine", "marine notes": "marine", "sea salt": "seasalt", "salt": "seasalt", "thyme": "thyme", "tobacco": "tobacco", "tobacco leaf": "tobaccoleaf",
        "tonka bean": "tonka", "tonka": "tonka", "tuberose": "tuberose", "vetiver": "vetiver", "violet": "violet", "violet leaf": "violetleaf", "violet leaves": "violetleaf", "woody notes": "woody",
        "ylang ylang": "ylang", "yuzu": "yuzu", "star anise": "spicy", "anise": "spicy", "water notes": "fresh", "watery notes": "fresh", "green notes": "green",
    ]
    /// Words that turn one plant into a different material: a fig leaf isn't a fig.
    private static let changers: Set<String> = ["blossom", "flower", "flowers", "leaf", "leaves", "tree", "wood", "woods", "milk", "seed", "seeds", "root", "bark", "grass", "verbena", "water", "sugar", "cream", "liqueur"]
    private static let extra: Set<String> = ["sicilian", "calabrian", "italian", "bulgarian", "moroccan", "egyptian", "indian", "haitian", "madagascar", "virginia", "virginian", "atlas", "texas", "mysore", "australian", "indonesian",
                                              "white", "red", "pink", "black", "yellow", "dark", "sweet", "bitter", "fresh", "juicy", "wild", "absolute", "oil", "accord", "essence", "co2", "extract", "sambac", "tunisian", "brazilian",
                                              "java", "peruvian", "french", "english", "spanish", "burmese", "laotian", "cambodian", "ceylon", "blue", "golden", "green", "candied", "roasted", "smoked", "smoky", "bourbon", "amalfi", "nectar", "petals", "zest", "peel", "essential"]

    static func family(_ s: String) -> String? { families[s.lowercased()] }

    static func note(_ s: String) -> String? {
        let w = Normal.words(s)
        if let hit = notes[w] { return hit }
        // "Sicilian Lemon", "Rose Absolute", "Virginia Cedar": the same thing with a place or a finish.
        let words = w.split(separator: " ").map(String.init)
        let core = words.filter { !extra.contains($0) }
        if !core.isEmpty, core.count < words.count, let hit = notes[core.joined(separator: " ")] { return hit }
        guard Set(words).isDisjoint(with: changers) else { return nil }
        return notes.filter { k, _ in k.count >= 4 && (" " + w + " ").contains(" " + k + " ") }.max { $0.key.count < $1.key.count }?.value
    }

    /// A family for notes outside the built-in list, so at least the colour is right.
    static func guessFamily(_ s: String) -> String {
        let w = Normal.words(s)
        for (keys, f) in [(["wood", "cedar", "root", "bark", "moss", "earth"], "Woody"), (["blossom", "flower", "lily", "orchid", "petal", "rose", "floral", "mimosa", "heliotrope", "gardenia"], "Floral"),
                          (["leaf", "leaves", "grass", "green", "tea"], "Green"), (["pepper", "spice", "saffron"], "Spicy"), (["berr", "fruit", "mango", "apricot", "grape", "currant", "banana"], "Fruity"),
                          (["sea", "water", "marine", "ocean", "aqua"], "Marine"), (["musk"], "Musk"), (["amber", "resin", "balsam"], "Amber"), (["sugar", "cream", "milk", "vanill", "nut", "cake", "candy"], "Gourmand"),
                          (["lemon", "citr", "orange", "citron", "kumquat"], "Citrus"), (["sage", "herb", "basil", "lavand"], "Aromatic"), (["suede", "leather"], "Leather")]
            where keys.contains(where: { w.contains($0) }) { return f }
        return "Other"
    }

    private static let cache = NSCache<NSString, UIImage>()
    static func image(_ art: String) -> UIImage? {
        if let c = cache.object(forKey: art as NSString) { return c }
        guard let u = Bundle.main.url(forResource: "art-" + art, withExtension: "webp"), let raw = UIImage(contentsOfFile: u.path) else { return nil }
        let img = raw.preparingForDisplay() ?? raw
        cache.setObject(img, forKey: art as NSString)
        return img
    }
}

/// A sculpture where there is one, otherwise the colour as an orb.
struct ScentObject: View {
    let art: String?
    let color: Color
    var size: CGFloat
    /// Drifts up and down, for the top of a page.
    var floating = false
    @AppStorage(Look.motion) private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var up = false

    var body: some View {
        Group {
            if let art, let ui = Sculpture.image(art) {
                Image(uiImage: ui).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size)
                    .shadow(color: .black.opacity(size > 40 ? 0.35 : 0), radius: size * 0.07, y: size * 0.06)
            } else {
                AuraOrb(color: color).frame(width: size * 0.82).frame(width: size, height: size)
            }
        }
        .rotationEffect(.degrees(floating ? (up ? 3 : -3) : 0))
        .offset(y: floating ? (up ? -size * 0.035 : size * 0.035) : 0)
        .onAppear {
            guard floating, motion, !reduce else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { up = true }
        }
        .accessibilityHidden(true)
    }
}
