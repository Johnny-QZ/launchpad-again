import Foundation

enum Language {
  static let chinese = Bundle.preferredLocalizations(
    from: ["en", "zh-Hans", "zh-Hant"]
  ).first?.hasPrefix("zh") == true
  static var appName: String { text("启动台", "Launchpad Again") }
  static var quit: String { text("退出", "Quit ") + appName }
}

func text(_ zh: String, _ en: String) -> String {
  Language.chinese ? zh : en
}
