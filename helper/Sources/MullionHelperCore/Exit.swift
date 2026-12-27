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
  /// EX_NOPERM: meetings has no Calendars access.
  public static let noPermission: Int32 = 77

  /// The code a child exited with, from a waitpid status: WIFEXITED and
  /// WEXITSTATUS, which Swift does not import. Nil after a signal or a
  /// stop.
  public static func code(waitStatus status: Int32) -> Int32? {
    status & 0x7F == 0 ? (status >> 8) & 0xFF : nil
  }

  /// Whether a waitpid status says the child exited with 0. A signal or a
  /// stop is not success.
  public static func succeeded(waitStatus status: Int32) -> Bool {
    code(waitStatus: status) == 0
  }
}
