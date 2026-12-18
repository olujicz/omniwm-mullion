// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import Foundation
import Testing

@testable import MullionHelperCore

// Only the variables a child needs reach it: nothing in OmniWM's
// environment (USBMUXD_SOCKET_ADDRESS, OPENSSL_CONF…) points it elsewhere.
@Test func childEnvironmentKeepsOnlyWhatItNeeds() {
  let env = ChildSpawn.environment(from: [
    "HOME=/Users/a", "PATH=/tmp/evil:/usr/bin", "USBMUXD_SOCKET_ADDRESS=evil:27015",
    "OPENSSL_CONF=/tmp/x.cnf", "DYLD_INSERT_LIBRARIES=/tmp/x.dylib", "LANG=en_US.UTF-8",
    "LC_ALL=C", "OMNIWM_SOCKET=/tmp/s", "TMPDIR=/tmp/", "=odd", "noequals",
  ])
  #expect(
    env == [
      "PATH=/usr/bin:/bin:/usr/sbin:/sbin", "HOME=/Users/a", "LANG=en_US.UTF-8", "LC_ALL=C",
      "OMNIWM_SOCKET=/tmp/s", "TMPDIR=/tmp/",
    ])
}

// A started program gets neither this process's other variables nor its
// open files (a file opened with OmniWM's permissions must not get past
// the disclaim).
@Test func childGetsNoOpenFilesOrOtherVariables() throws {
  let dir = FileManager.default.temporaryDirectory.appending(path: "childspawn-\(getpid())")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let envOut = dir.appending(path: "env").path
  let fdOut = dir.appending(path: "fds").path
  setenv("MULLION_SPAWN_TEST_LEAK", "1", 1)
  defer { unsetenv("MULLION_SPAWN_TEST_LEAK") }
  let open = Darwin.open("/dev/null", O_RDONLY)  // no O_CLOEXEC
  #expect(open >= 0)
  let leaked = fcntl(open, F_DUPFD, 200)
  close(open)
  defer { close(leaked) }

  let (status, pid) = ChildSpawn.spawn(
    "/bin/sh", ["/bin/sh", "-c", "env > \"$0\"; ls /dev/fd > \"$1\"", envOut, fdOut], .quiet)
  #expect(status == 0)
  var wait: Int32 = 0
  #expect(waitpid(pid, &wait, 0) == pid)

  let env = try String(contentsOfFile: envOut, encoding: .utf8)
  #expect(!env.contains("MULLION_SPAWN_TEST_LEAK"))
  #expect(env.contains("PATH=/usr/bin:/bin:/usr/sbin:/sbin"))
  let fds = try String(contentsOfFile: fdOut, encoding: .utf8).split(separator: "\n")
  #expect(!fds.contains(Substring(String(leaked))))
}
