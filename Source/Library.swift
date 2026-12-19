import AppKit

enum Library {
  static let directory = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/org.launchpadagain.launcher", isDirectory: true)
  static let layoutFile = directory.appendingPathComponent("layout.json")
  static let initialFile = directory.appendingPathComponent("initial.json")
  static func load(_ file: URL = layoutFile) throws -> Layout {
    let data = try Data(contentsOf: file)
    let result = try JSONDecoder().decode(Layout.self, from: data)
    guard result.valid else { throw CocoaError(.fileReadCorruptFile) }
    return result
  }
  static func save(_ snapshot: Layout, to file: URL = layoutFile) throws {
    guard snapshot.valid else { throw CocoaError(.fileWriteUnknown) }
    let fm = FileManager.default
    try fm.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    if fm.fileExists(atPath: file.path), let previous = try? load(file) {
      let url = file.deletingLastPathComponent().appendingPathComponent("previous.json")
      try JSONEncoder().encode(previous).write(to: url, options: .atomic)
    }
    try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
  }
  static func installed() -> [Icon] {
    let fm = FileManager.default
    var result = [Icon]()
    func visit(_ parent: URL, depth: Int) {
      guard depth < 4,
        let urls = try? fm.contentsOfDirectory(
          at: parent, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
          options: [.skipsHiddenFiles])
      else { return }
      for url in urls {
        if url.pathExtension.lowercased() == "app" {
          guard let b = Bundle(url: url), let id = b.bundleIdentifier, !id.isEmpty,
            id != "org.launchpadagain.launcher", id != "com.apple.launchpad.launcher",
            b.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool != true,
            b.object(forInfoDictionaryKey: "LSUIElement") as? Bool != true,
            b.executableURL != nil
          else { continue }
          let name = fm.displayName(atPath: url.path)
          result.append(
            Icon(
              name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name, bundle: id,
              path: url.path))
        } else if url.pathExtension.isEmpty || url.pathExtension == "localized",
          let props = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
          props.isDirectory == true, props.isSymbolicLink != true
        {
          visit(url, depth: depth + 1)
        }
      }
    }
    for base in [
      URL(fileURLWithPath: "/Applications"),
      fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
      URL(fileURLWithPath: "/System/Applications"),
    ] {
      visit(base, depth: 0)
    }
    return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
  static func url(_ icon: Icon) -> URL? {
    if let path = icon.path, FileManager.default.fileExists(atPath: path),
      path.lowercased().hasSuffix(".app")
    {
      return URL(fileURLWithPath: path)
    }
    guard let bundle = icon.bundle, !bundle.isEmpty else { return nil }
    return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
  }
}
