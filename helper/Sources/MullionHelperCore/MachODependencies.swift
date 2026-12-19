// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// The libraries a Mach-O file loads, read from its load commands, so they
/// can be checked before dlopen runs any of their code.
public enum MachODependencies {
  private static let magic64: UInt32 = 0xFEED_FACF  // MH_MAGIC_64
  private static let fatMagic: UInt32 = 0xCAFE_BABE  // FAT_MAGIC (big-endian)
  private static let fatMagic64: UInt32 = 0xCAFE_BABF  // FAT_MAGIC_64 (big-endian)
  public static let arm64: UInt32 = 0x0100_000C  // CPU_TYPE_ARM64
  // swift-format-ignore: AlwaysUseLowerCamelCase
  // Named as the architecture is everywhere else (arch(x86_64), lipo).
  public static let x86_64: UInt32 = 0x0100_0007  // CPU_TYPE_X86_64
  /// LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB,
  /// LC_LAZY_LOAD_DYLIB, LC_LOAD_UPWARD_DYLIB.
  private static let dylibCommands: Set<UInt32> = [
    0xC, 0x8000_0018, 0x8000_001F, 0x20, 0x8000_0023,
  ]
  private static let headerSize = 32  // mach_header_64
  private static let loadCommandSize = 8  // load_command: cmd, cmdsize
  private static let dylibCommandSize = 24  // dylib_command, before its name
  /// More slices than any real fat file has: a larger count is malformed.
  private static let maxFatSlices = 64
  private static let maxCommandsSize: UInt32 = 1 << 20

  /// The libraries the file loads (their install names, as written:
  /// absolute, or starting with @), for the slice of `cpu`; nil when it is
  /// not a 64-bit Mach-O with that slice, or is malformed. `read(offset,
  /// count)` returns exactly `count` bytes from the file, or nil.
  static func dependencies(cpu: UInt32, read: (Int, Int) -> [UInt8]?) -> [String]? {
    guard let base = sliceOffset(cpu: cpu, read: read) else { return nil }
    // The load commands start right after the header; an offset so
    // large that this overflows is malformed.
    let (commandsAt, overflow) = base.addingReportingOverflow(headerSize)
    guard !overflow, let header = read(base, headerSize), le32(header, 0) == magic64,
      le32(header, 4) == cpu
    else {
      return nil
    }
    let commandCount = Int(le32(header, 16))
    let commandsSize = le32(header, 20)
    guard commandsSize <= maxCommandsSize, let commands = read(commandsAt, Int(commandsSize)) else {
      return nil
    }
    return dylibCommands(commands, count: commandCount)
  }

  /// Where the slice for `cpu` starts: 0 in a thin file, its offset from
  /// the table of a fat one; nil when a fat file has no such slice or is
  /// malformed. A thin file of another CPU is left to the header check.
  private static func sliceOffset(cpu: UInt32, read: (Int, Int) -> [UInt8]?) -> Int? {
    guard let head = read(0, 8) else { return nil }
    let big = be32(head, 0)
    guard big == fatMagic || big == fatMagic64 else { return 0 }
    let entrySize = big == fatMagic ? 20 : 32
    let count = Int(be32(head, 4))
    guard count > 0, count < maxFatSlices, let table = read(8, count * entrySize) else {
      return nil
    }
    for i in 0..<count {
      let entry = i * entrySize
      guard be32(table, entry) == cpu else { continue }
      // A 64-bit offset past Int.max is malformed, not a crash.
      return big == fatMagic ? Int(be32(table, entry + 8)) : Int(exactly: be64(table, entry + 8))
    }
    return nil
  }

  /// The libraries in `count` load commands, or nil when one is
  /// malformed.
  private static func dylibCommands(_ commands: [UInt8], count commandCount: Int) -> [String]? {
    var names: [String] = []
    var at = 0
    for _ in 0..<commandCount {
      guard at + loadCommandSize <= commands.count else { return nil }
      let cmd = le32(commands, at)
      let size = Int(le32(commands, at + 4))
      guard size >= loadCommandSize, at + size <= commands.count else { return nil }
      if dylibCommands.contains(cmd) {
        guard size >= dylibCommandSize else { return nil }
        let nameStart = at + Int(le32(commands, at + 8))
        guard nameStart >= at + dylibCommandSize, nameStart < at + size else { return nil }
        let bytes = commands[nameStart..<(at + size)].prefix { $0 != 0 }
        guard let name = String(validating: Array(bytes), as: UTF8.self), !name.isEmpty else {
          return nil
        }
        names.append(name)
      }
      at += size
    }
    return names
  }

  /// Where an install name points, for a library loaded from `loader` (a
  /// resolved absolute path): absolute names as they are, @loader_path
  /// relative to the loader's folder; nil for @rpath and
  /// @executable_path, which cannot be resolved before loading.
  static func path(of name: String, loader: String) -> String? {
    if name.hasPrefix("/") { return name }
    let prefix = "@loader_path/"
    guard name.hasPrefix(prefix) else { return nil }
    let folder = LibraryPaths.parents(of: loader).first ?? "/"
    return (folder == "/" ? "" : folder) + "/" + name.dropFirst(prefix.count)
  }

  /// Why one of `roots` or a library any of them loads, at any depth,
  /// must not be loaded, or nil when all pass. System images
  /// (LibraryPaths.isSystemImage) are not followed. A weak dependency is
  /// checked like any other, and refused when it does not resolve. `resolve` is
  /// realpath (nil: missing), `links` LibraryPaths.linkProblem for a
  /// path as named, before it is resolved (dyld follows its symlinks),
  /// `problem` LibraryPaths.problem for a resolved path, and
  /// `dependencies` dependencies(cpu:read:) for a resolved path.
  public static func problem(
    roots: [String],
    resolve: (String) -> String?,
    links: (String) -> String?,
    problem: (String) -> String?,
    dependencies: (String) -> [String]?
  ) -> String? {
    var named: Set<String> = []
    var seen: Set<String> = []
    var queue = roots
    while let next = queue.popLast() {
      if named.contains(next) { continue }
      if let reason = links(next) { return reason }
      // A weak library that is missing is refused too: dyld would then
      // search its fallback folders, which this walk does not check, and
      // another account could create it between this check and dlopen.
      guard let path = resolve(next) else { return "\(next) cannot be resolved" }
      named.insert(next)
      guard seen.insert(path).inserted else { continue }
      if let reason = problem(path) { return reason }
      do {
        queue += try targets(of: path, dependencies: dependencies)
      } catch {
        return error.reason
      }
    }
    return nil
  }

  /// Why one of `images`, the images dyld has loaded (as it names them),
  /// must not stay loaded, or nil: problem(roots:…) for each one outside
  /// the system (LibraryPaths.isSystemImage), without following what it
  /// loads, since dyld has loaded that too and it is among `images`.
  public static func loadedProblem(
    images: [String],
    resolve: (String) -> String?,
    links: (String) -> String?,
    problem: (String) -> String?
  ) -> String? {
    // problem(roots:) takes the last root first: reversed, so the images
    // are checked in dyld's order.
    Self.problem(
      roots: images.filter { !LibraryPaths.isSystemImage($0) }.reversed(),
      resolve: resolve, links: links, problem: problem, dependencies: { _ in [] })
  }

  /// Why a library's dependencies cannot be followed.
  private struct Refusal: Error {
    var reason: String
  }

  /// The libraries outside the system that the library at `path` loads,
  /// as paths to check, or why they cannot be found before loading.
  private static func targets(of path: String, dependencies: (String) -> [String]?)
    throws(Refusal) -> [String]
  {
    guard let names = dependencies(path) else {
      throw Refusal(reason: "\(path) is not a readable Mach-O library")
    }
    var out: [String] = []
    for name in names {
      if LibraryPaths.isSystemImage(name) { continue }
      guard let target = Self.path(of: name, loader: path) else {
        throw Refusal(reason: "\(path) loads \(name), which cannot be checked before loading")
      }
      out.append(target)
    }
    return out
  }

  private static func le32(_ b: [UInt8], _ i: Int) -> UInt32 {
    UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
  }

  private static func be32(_ b: [UInt8], _ i: Int) -> UInt32 {
    UInt32(b[i]) << 24 | UInt32(b[i + 1]) << 16 | UInt32(b[i + 2]) << 8 | UInt32(b[i + 3])
  }

  private static func be64(_ b: [UInt8], _ i: Int) -> UInt64 {
    UInt64(be32(b, i)) << 32 | UInt64(be32(b, i + 4))
  }
}
