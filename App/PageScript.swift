import Foundation

/// The main page's script: `Web/winnow.js`, with `window.__winnowBoot` before it (the settings,
/// `Web/winnow.css` and the seen posts).
enum PageScript {
    static func source(settings: FilterSettings, seen: SeenPosts) -> String? {
        guard let (script, styleLiteral) = bundled else {
            return nil
        }
        let seenLiteral = String(bytes: seen.json(), encoding: .utf8) ?? "{}"
        return "window.__winnowBoot = { config: \(settings.javaScriptLiteral()), css: \(styleLiteral), "
            + "seen: \(seenLiteral) };\n" + script
    }

    /// `Web/winnow.js` and `Web/winnow.css` (as a JSON string), read once.
    private static let bundled: (script: String, styleLiteral: String)? = {
        guard let scriptURL = Bundle.main.url(forResource: "winnow", withExtension: "js"),
            let styleURL = Bundle.main.url(forResource: "winnow", withExtension: "css"),
            let script = try? String(contentsOf: scriptURL, encoding: .utf8),
            let style = try? String(contentsOf: styleURL, encoding: .utf8),
            let styleData = try? JSONEncoder().encode(style),
            let styleLiteral = String(data: styleData, encoding: .utf8)
        else {
            return nil
        }
        return (script, styleLiteral)
    }()
}
