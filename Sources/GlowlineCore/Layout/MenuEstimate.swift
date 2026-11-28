import Foundation

public enum MenuEstimate {
    public static let appleMenuEnd: Double = 43
    public static let titlePadding: Double = 21
    public static let unknownAllowance: Double = 70
    public static let edgeSafetyMargin: Double = 16
    public static let exactStatusMargin: Double = 6

    public static let generic = ["File", "Edit", "View", "Window", "Help"]

    public static let known: [String: [String]] = [
        "com.google.Chrome": ["File", "Edit", "View", "History", "Bookmarks", "Profiles", "Tab", "Window", "Help"],
        "com.google.Chrome.canary": ["File", "Edit", "View", "History", "Bookmarks", "Profiles", "Tab", "Window", "Help"],
        "com.brave.Browser": ["File", "Edit", "View", "History", "Bookmarks", "Profiles", "Tab", "Window", "Help"],
        "com.microsoft.edgemac": ["File", "Edit", "View", "History", "Favorites", "Tools", "Profiles", "Tab", "Window", "Help"],
        "company.thebrowser.Browser": ["File", "Edit", "View", "Spaces", "Tabs", "Archive", "Extensions", "Window", "Help"],
        "org.mozilla.firefox": ["File", "Edit", "View", "History", "Bookmarks", "Tools", "Window", "Help"],
        "com.apple.Safari": ["File", "Edit", "View", "History", "Bookmarks", "Develop", "Window", "Help"],
        "com.apple.finder": ["File", "Edit", "View", "Go", "Window", "Help"],
        "com.apple.Terminal": ["Shell", "Edit", "View", "Window", "Help"],
        "com.googlecode.iterm2": ["Shell", "Edit", "View", "Session", "Scripts", "Profiles", "Window", "Help"],
        "com.apple.dt.Xcode": ["File", "Edit", "View", "Find", "Navigate", "Editor", "Product", "Debug", "Integrate", "Window", "Help"],
        "com.microsoft.VSCode": ["File", "Edit", "Selection", "View", "Go", "Run", "Terminal", "Window", "Help"],
        "com.todesktop.230313mzl4w4u92": ["File", "Edit", "Selection", "View", "Go", "Run", "Terminal", "Window", "Help"],
        "dev.zed.Zed": ["File", "Edit", "Selection", "View", "Go", "Run", "Window", "Help"],
        "com.tinyspeck.slackmacgap": ["File", "Edit", "View", "Go", "History", "Window", "Help"],
        "com.apple.mail": ["File", "Edit", "View", "Mailbox", "Message", "Format", "Window", "Help"],
        "com.apple.MobileSMS": ["File", "Edit", "View", "Conversation", "Window", "Help"],
        "com.apple.Notes": ["File", "Edit", "Format", "View", "Window", "Help"],
        "com.apple.iCal": ["File", "Edit", "View", "Window", "Help"],
        "com.apple.Music": ["File", "Edit", "Song", "View", "Controls", "Account", "Window", "Help"],
        "com.apple.Preview": ["File", "Edit", "View", "Go", "Tools", "Window", "Help"],
        "com.apple.systempreferences": ["File", "Edit", "View", "Window", "Help"],
        "com.figma.Desktop": ["File", "Edit", "View", "Object", "Text", "Arrange", "Vector", "Plugins", "Widgets", "Window", "Help"],
        "com.spotify.client": ["File", "Edit", "View", "Playback", "Window", "Help"],
        "com.microsoft.teams2": ["Edit", "View", "Window", "Help"],
        "us.zoom.xos": ["Meeting", "View", "Edit", "Window", "Help"],
        "notion.id": ["File", "Edit", "View", "History", "Window", "Help"],
        "com.openai.chat": ["File", "Edit", "View", "Window", "Help"],
        "com.anthropic.claudefordesktop": ["File", "Edit", "View", "Window", "Help"],
    ]

    public static func titles(bundleID: String?) -> (titles: [String], known: Bool) {
        if let id = bundleID, let t = known[id] { return (t, true) }
        return (generic, false)
    }

    public static func end(appNameWidth: Double, titleWidths: [Double], known: Bool) -> Double {
        let menus = titleWidths.reduce(0) { $0 + $1 + titlePadding }
        return appleMenuEnd + appNameWidth + titlePadding + menus + (known ? 0 : unknownAllowance)
    }

    public static func statusWidth(edgeX: Double, screenWidth: Double, exact: Bool) -> Double {
        guard screenWidth > 0 else { return 0 }
        let pad = exact ? exactStatusMargin : edgeSafetyMargin
        return min(screenWidth, max(0, screenWidth - edgeX) + pad)
    }
}
