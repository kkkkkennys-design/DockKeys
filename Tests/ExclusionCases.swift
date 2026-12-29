import Foundation

func runExclusionCases() {
    var rules = ExclusionRules()
    precondition(rules.games && rules.remote && rules.manual.isEmpty)
    precondition(!rules.hides(nil, category: nil))
    precondition(!rules.hides("com.valvesoftware.steam", category: nil))
    precondition(!rules.hides("com.game.example", category: "public.app-category.developer-tools"))
    precondition(!rules.hides("com.example.arcade", category: "example.action-games"))
    precondition(!rules.hides("com.roblox.RobloxPlayer.Helper", category: nil))
    precondition(!rules.hides("com.netease.uuremote.helper", category: nil))
    precondition(rules.hides("com.example.game", category: "public.app-category.games"))
    precondition(rules.hides("com.example.arcade", category: "public.app-category.arcade-games"))

    var reads = 0
    func readGameCategory() -> String {
        reads += 1
        return "public.app-category.games"
    }
    precondition(!rules.hides("com.Roblox.RobloxStudio", category: readGameCategory()))
    precondition(!rules.hides("org.blenderfoundation.blender", category: readGameCategory()))
    precondition(rules.hides("com.roblox.RobloxPlayer", category: readGameCategory()))
    for id in ["tv.parsec.www", "com.netease.uuremote", "com.apple.ScreenSharing"] {
        precondition(rules.hides(id, category: readGameCategory()))
    }
    rules.remote = false
    precondition(!rules.hides("TV.PARSEC.WWW", category: readGameCategory()))
    precondition(rules.hides("com.roblox.RobloxPlayer", category: nil))
    rules.games = false
    precondition(!rules.hides("com.roblox.robloxplayer", category: readGameCategory()))
    precondition(!rules.hides("com.example.arcade", category: readGameCategory()))
    precondition(reads == 0)

    rules.add("com.apple.Safari")
    rules.add("com.apple.safari")
    rules.add("  ")
    rules.add("tv.parsec.www")
    precondition(rules.manual == ["com.apple.Safari", "tv.parsec.www"])
    precondition(rules.hides("TV.PARSEC.WWW", category: nil))
    precondition(rules.hides("com.apple.safari", category: nil))
    precondition(ExclusionRules(rules.record) == rules)
    rules.remove("TV.PARSEC.WWW")
    rules.remove("com.apple.safari")
    precondition(rules.manual.isEmpty && !rules.hides("com.apple.Safari", category: nil))
    rules.remote = true
    precondition(rules.hides("com.netease.uuremote", category: nil))
    precondition(!rules.hides("com.roblox.RobloxPlayer", category: nil))
    print("应用黑名单、游戏分类、远程桌面、开发工具例外及独立开关检查通过")
}
