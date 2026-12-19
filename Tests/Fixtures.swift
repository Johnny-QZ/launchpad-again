import Foundation

// Synthetic apps exercise folder overflow and pinyin search on a clean machine.
enum Fixtures {
  static let secondPageCount = 12

  static func layout(extraPage: Bool = false) -> Layout {
    var number = 0
    func icons(_ count: Int) -> [Icon] {
      (0..<count).map { _ in
        number += 1
        return Icon(name: number == 1 ? "备忘录" : "Example \(number)",
                    bundle: "invalid.example.fixture-\(number)")
      }
    }

    var front = icons(32)
    front.insert(Icon(name: "创作", pages: [icons(21), icons(secondPageCount)]), at: 2)
    front.insert(Icon(name: "工具", pages: [icons(Layout.capacity)]), at: 8)
    front.insert(Icon(name: "阅读", pages: [icons(4)]), at: 14)
    var pages = [front, icons(24)]
    if extraPage { pages.append(icons(6)) }
    return Layout(pages: pages)
  }
}
