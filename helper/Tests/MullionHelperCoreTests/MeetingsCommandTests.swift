// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Foundation
import Testing

@testable import MullionHelperCore

@Test func parsesMeetingsRequests() {
  #expect(
    MeetingsCommand.request(["--from", "100", "--to", "200"])
      == .init(from: 100, to: 200, hidden: []))
  #expect(
    MeetingsCommand.request(["--hide", "A", "--to", "200", "--hide", "B", "--from", "100"])
      == .init(from: 100, to: 200, hidden: ["A", "B"]))
}

@Test(arguments: [
  [],
  ["--from", "100"],
  ["--from", "200", "--to", "100"],
  ["--from", "100", "--to", "100"],
  ["--from", "-1", "--to", "100"],
  ["--from", "+1", "--to", "100"],
  ["--from", "1.5", "--to", "100"],
  ["--from", "", "--to", "100"],
  ["--from", "1", "--to", "100", "--from", "2"],
  ["--from", "1", "--to", "100", "extra"],
  ["--from", "1", "--to", "100", "--hide"],
  ["--from", "0", "--to", "99999999999999999999999"],
])
func refusesBadMeetingsArguments(_ args: [String]) {
  #expect(MeetingsCommand.request(args) == nil)
}

@Test func keepsOnlyMeetings() {
  let request = MeetingsCommand.Request(from: 100, to: 200, hidden: ["H"])
  func keeps(
    start: Int = 150, calendar: String? = "W", allDay: Bool = false, cancelled: Bool = false,
    declined: Bool = false
  ) -> Bool {
    request.keeps(
      start: start, calendar: calendar, allDay: allDay, cancelled: cancelled, declined: declined)
  }
  #expect(keeps())
  #expect(keeps(calendar: nil))
  #expect(!keeps(calendar: "H"))
  #expect(!keeps(start: 99))
  #expect(!keeps(start: 201))
  #expect(!keeps(allDay: true))
  #expect(!keeps(cancelled: true))
  #expect(!keeps(declined: true))
}

// The rows meetings.jq reads, with every text escaped: an invite's title or
// notes cannot break the JSON.
@Test func meetingRowsAreJSON() throws {
  let row = MeetingsCommand.Row(
    start: 1, finish: 2, title: "Say \"hi\"\n", calendar: nil, item: "A-B",
    texts: ["https://zoom.us/j/1", nil, "notes\u{0}"])
  let line = MeetingsCommand.json([row, row])
  #expect(!line.contains("\n"))
  let parsed = try #require(
    try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [[String: Any]])
  #expect(parsed.count == 2)
  #expect(parsed[0]["start"] as? Int == 1)
  #expect(parsed[0]["finish"] as? Int == 2)
  #expect(parsed[0]["title"] as? String == "Say \"hi\"\n")
  #expect((parsed[0]["calendar"] as? String)?.isEmpty == true)
  #expect(parsed[0]["item"] as? String == "A-B")
  #expect(parsed[0]["text"] as? String == "https://zoom.us/j/1 notes\u{0}")
  #expect(MeetingsCommand.json([]) == "[]")
}
