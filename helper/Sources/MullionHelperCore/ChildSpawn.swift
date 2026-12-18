// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin

/// How mullion-helper starts another program (mullion-helper-idevices,
/// omniwmctl): responsible for itself, so it holds none of OmniWM's
/// permissions; with no descriptor but stdin, stdout and stderr; and with
/// only the environment it needs (environment(from:)).
public enum ChildSpawn {
  /// replace: this process becomes the program (POSIX_SPAWN_SETEXEC, same
  /// pid), keeping its stdin, stdout and stderr. quiet: a child with those
  /// on /dev/null and SIGPIPE back to its default.
  public enum Mode: Sendable {
    case replace
    case quiet
  }

  /// Variables a child keeps: home, temporary files, the user, the
  /// language, and OmniWM's socket (omniwmctl reads OMNIWM_SOCKET). Nothing
  /// else in OmniWM's environment (USBMUXD_SOCKET_ADDRESS, OPENSSL_CONF…)
  /// can point a child somewhere else. PATH is the system's folders.
  static let kept: Set<String> = ["HOME", "TMPDIR", "USER", "LOGNAME", "LANG", "OMNIWM_SOCKET"]
  static let path = "PATH=/usr/bin:/bin:/usr/sbin:/sbin"

  /// The child's environment from this one's NAME=value entries.
  public static func environment(from entries: [String]) -> [String] {
    [path]
      + entries.filter { entry in
        guard let eq = entry.firstIndex(of: "="), eq != entry.startIndex else { return false }
        let name = entry[..<eq]
        return kept.contains(String(name)) || name.hasPrefix("LC_")
      }
  }

  /// This process's environment, as NAME=value entries.
  public static func currentEnvironment() -> [String] {
    var entries: [String] = []
    var cursor = unsafe environ
    while let entry = unsafe cursor.pointee {
      entries.append(unsafe String(cString: entry))
      unsafe cursor += 1
    }
    return entries
  }

  /// Starts `path` with `args` (argv[0] included). posix_spawn's status
  /// (0: started; with .replace it returns only when it failed) and the
  /// child's pid. ENOTSUP when macOS cannot disclaim responsibility: then
  /// nothing runs, rather than run with OmniWM's permissions.
  public static func spawn(_ path: String, _ args: [String], _ mode: Mode) -> (
    status: Int32, pid: Int32
  ) {
    var actions: posix_spawn_file_actions_t?
    guard unsafe posix_spawn_file_actions_init(&actions) == 0 else { return (ENOMEM, 0) }
    defer { unsafe posix_spawn_file_actions_destroy(&actions) }
    var attr: posix_spawnattr_t?
    guard unsafe posix_spawnattr_init(&attr) == 0 else { return (ENOMEM, 0) }
    defer { unsafe posix_spawnattr_destroy(&attr) }

    // CLOEXEC_DEFAULT: only the three descriptors set up here reach the
    // program, so none opened with OmniWM's permissions gets past the
    // disclaim.
    var flags = Int32(POSIX_SPAWN_CLOEXEC_DEFAULT)
    var status: Int32 = 0
    switch mode {
    case .replace:
      flags |= Int32(POSIX_SPAWN_SETEXEC)
      for fd in [STDIN_FILENO, STDOUT_FILENO, STDERR_FILENO] where status == 0 {
        status = unsafe posix_spawn_file_actions_addinherit_np(&actions, fd)
      }
    case .quiet:
      flags |= Int32(POSIX_SPAWN_SETSIGDEF)
      let files = [(STDIN_FILENO, O_RDONLY), (STDOUT_FILENO, O_WRONLY), (STDERR_FILENO, O_WRONLY)]
      for (fd, oflag) in files where status == 0 {
        status = unsafe posix_spawn_file_actions_addopen(&actions, fd, "/dev/null", oflag, 0)
      }
      var defaults = sigset_t()
      unsafe sigemptyset(&defaults)
      unsafe sigaddset(&defaults, SIGPIPE)
      if status == 0 { status = unsafe posix_spawnattr_setsigdefault(&attr, &defaults) }
    }
    if status == 0 { status = unsafe posix_spawnattr_setflags(&attr, Int16(flags)) }
    if status == 0 { status = unsafe disclaimResponsibility(&attr) }
    guard status == 0 else { return (status, 0) }

    var pid: Int32 = 0
    status = unsafe withCArgv(args) { argv in
      unsafe withCArgv(environment(from: currentEnvironment())) { envp in
        unsafe posix_spawn(&pid, path, &actions, &attr, argv, envp)
      }
    }
    return (status, status == 0 ? pid : 0)
  }

  /// responsibility_spawnattrs_setdisclaim(attr, 1): the program is
  /// responsible for itself, so TCC checks its own (absent) permissions,
  /// not those of the app that started this one. In libSystem since macOS
  /// 10.14 but in no public header, so it is looked up; ENOTSUP when gone.
  private static func disclaimResponsibility(_ attr: inout posix_spawnattr_t?) -> Int32 {
    typealias Disclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32
    let rtldDefault = unsafe UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
    guard let symbol = unsafe dlsym(rtldDefault, "responsibility_spawnattrs_setdisclaim") else {
      return ENOTSUP
    }
    return unsafe unsafeBitCast(symbol, to: Disclaim.self)(&attr, 1)
  }
}
