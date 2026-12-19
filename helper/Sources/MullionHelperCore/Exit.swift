// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Exit codes shared by every command of both executables.
public enum Exit {
  public static let ok: Int32 = 0
  /// EX_USAGE: the arguments are wrong.
  public static let usage: Int32 = 64
  /// EX_UNAVAILABLE: a library or program is missing or untrusted.
  public static let unavailable: Int32 = 69
  /// EX_OSFILE: mullion-helper idevices cannot find or start
  /// mullion-helper-idevices, which belongs next to it: reinstall.
  public static let incomplete: Int32 = 72

  /// Whether a waitpid status says the child exited with 0: WIFEXITED
  /// and WEXITSTATUS, which Swift does not import. A signal or a stop is
  /// not success.
  public static func succeeded(waitStatus status: Int32) -> Bool {
    status & 0x7F == 0 && (status >> 8) & 0xFF == 0
  }
}
