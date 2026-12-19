// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// What both executables share on the command line: messages on stderr,
// exit codes (Exit) and --version.

import Darwin

/// Writes `message` to stderr and exits with `code`.
public func fail(_ message: String, _ code: Int32) -> Never {
  unsafe fputs(message, stderr)
  exit(code)
}

/// Writes "mullion-helper: `problem`" to stderr, as a line.
public func printProblem(_ problem: String) {
  unsafe fputs("mullion-helper: \(problem)\n", stderr)
}

/// `--version` handling shared by both executables: alone, prints the
/// version and exits 0; with anything after it, a usage error. Returns
/// when the first argument is not `--version`.
public func handleVersion(_ args: [String], usage: String) {
  guard args.first == "--version" else { return }
  guard args.count == 1 else { fail(usage, Exit.usage) }
  print(Capabilities.version)
  exit(Exit.ok)
}
