import Foundation

struct Icon: Codable, Equatable {
  var id = UUID().uuidString
  var name: String
  var bundle: String?
  var path: String?
  var pages: [[Icon]]?
  var folder: Bool { pages != nil }
  var children: [Icon] { pages?.flatMap { $0 } ?? [] }
  var key: String { (bundle?.isEmpty == false ? bundle : path) ?? id }
  var searchText: String {
    let base =
      name + " " + (((path ?? "") as NSString).lastPathComponent as NSString).deletingPathExtension
    return base.folded + " " + (name.applyingTransform(.toLatin, reverse: false) ?? "").folded
  }
}
extension String {
  var folded: String {
    folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
      locale: Locale(identifier: "zh_CN")
    )
    .components(separatedBy: .whitespacesAndNewlines).joined().lowercased()
  }
}

struct Layout: Codable, Equatable {
  var pages: [[Icon]]
  var excluded = Set<String>()
  static let capacity = 35

  var top: [Icon] { pages.flatMap { $0 } }
  var all: [Icon] { top.flatMap { $0.folder ? $0.children : [$0] } }
  func contents(_ folder: String?) -> [[Icon]] {
    guard let id = folder else { return pages }
    return top.first { $0.id == id }?.pages ?? []
  }
  func item(_ id: String) -> Icon? {
    top.first { $0.id == id } ?? all.first { $0.id == id }
  }
  func parent(_ id: String) -> String? {
    top.first { f in f.children.contains { $0.id == id } }?.id
  }
  var valid: Bool {
    let ids = (top.filter { $0.folder } + all).map(\.id)
    return !pages.isEmpty && pages.allSatisfy { $0.count <= Self.capacity }
      && top.allSatisfy { icon in
        !icon.folder
          || (!icon.children.isEmpty && icon.pages!.allSatisfy { $0.count <= Self.capacity }
            && icon.children.allSatisfy { !$0.folder })
      } && Set(ids).count == ids.count
  }
  private mutating func update(_ folder: String?, _ edit: (inout [[Icon]]) -> Void) {
    guard let folder else {
      edit(&pages)
      return
    }
    for page in pages.indices {
      if let i = pages[page].firstIndex(where: { $0.id == folder && $0.folder }) {
        edit(&pages[page][i].pages!)
        return
      }
    }
  }
  mutating func rename(_ id: String, to name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    for p in pages.indices {
      if let i = pages[p].firstIndex(where: { $0.id == id && $0.folder }) {
        pages[p][i].name = trimmed
      }
    }
  }
  private mutating func detach(_ id: String) {
    let folder = parent(id)
    update(folder) { pp in
      for p in pp.indices { pp[p].removeAll { $0.id == id } }
    }
  }
  private mutating func compact() {
    for p in pages.indices {
      for i in pages[p].indices where pages[p][i].folder {
        pages[p][i].pages?.removeAll { $0.isEmpty }
      }
      pages[p].removeAll { $0.folder && $0.children.isEmpty }
    }
    pages.removeAll { $0.isEmpty }
    if pages.isEmpty { pages = [[]] }
  }
  mutating func remove(_ id: String) {
    guard let old = item(id), !old.folder else { return }
    excluded.insert(old.key)
    detach(id)
    compact()
  }
  static func insert(_ node: Icon, into pp: inout [[Icon]], page: Int, slot: Int) {
    var p = min(max(page, 0), pp.count)
    var index = slot
    var moving = node
    while true {
      if p == pp.count { pp.append([]) }
      pp[p].insert(moving, at: min(max(0, index), pp[p].count))
      guard pp[p].count > capacity else { break }
      moving = pp[p].removeLast()
      index = 0
      p += 1
    }
  }
  // Target slot is an absolute position in the destination after detaching.
  mutating func move(_ id: String, into folder: String?, page: Int, slot: Int) {
    guard let node = item(id), folder == nil || (!node.folder && item(folder!)?.folder == true)
    else { return }
    detach(id)
    update(folder) { Layout.insert(node, into: &$0, page: page, slot: slot) }
    compact()
  }
  mutating func merge(_ id: String, onto target: String) {
    guard id != target, let node = item(id), !node.folder,
      let dest = top.first(where: { $0.id == target })
    else { return }
    if let sub = dest.pages {
      if parent(id) == target { return }
      move(id, into: target, page: max(0, sub.count - 1), slot: sub.last?.count ?? 0)
      return
    }
    detach(id)
    for p in pages.indices {
      if let i = pages[p].firstIndex(where: { $0.id == target }) {
        pages[p][i] = Icon(name: text("文件夹", "Folder"), pages: [[dest, node]])
        break
      }
    }
    compact()
  }
  mutating func reconcile(_ installed: [Icon]) {
    var seen = Set(all.map(\.key)).union(excluded)
    for icon in installed where seen.insert(icon.key).inserted {
      Self.insert(icon, into: &pages, page: max(0, pages.count - 1), slot: pages.last?.count ?? 0)
    }
  }
}
