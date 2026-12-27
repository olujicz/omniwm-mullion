// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Darwin
import EventKit
import Foundation
import MullionHelperCore

/// `mullion-helper meetings`: prints the requested events as MeetingsCommand
/// rows. It uses the Calendars access of the app that ran it (OmniWM, the
/// responsible process) and never asks for it: without full access it exits
/// 77, and the provider says so on the bar.
func readMeetings(_ request: MeetingsCommand.Request) -> Never {
  guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
    printProblem(
      "meetings needs full Calendars access for OmniWM "
        + "(System Settings > Privacy & Security > Calendars)")
    exit(Exit.noPermission)
  }
  let store = EKEventStore()
  let events = store.events(
    matching: store.predicateForEvents(
      withStart: Date(timeIntervalSince1970: TimeInterval(request.from)),
      end: Date(timeIntervalSince1970: TimeInterval(request.to)),
      calendars: nil))
  let rows = events.compactMap { event -> MeetingsCommand.Row? in
    // Imported as never nil, but null in Objective-C for a broken event.
    let startDate: Date? = event.startDate
    let endDate: Date? = event.endDate
    guard let startDate else { return nil }
    let start = Int(startDate.timeIntervalSince1970)
    let declined =
      event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    guard
      request.keeps(
        start: start, calendar: event.calendar?.calendarIdentifier, allDay: event.isAllDay,
        cancelled: event.status == .canceled, declined: declined)
    else { return nil }
    return MeetingsCommand.Row(
      start: start,
      finish: endDate.map { Int($0.timeIntervalSince1970) } ?? start,
      title: event.title,
      calendar: event.calendar?.title,
      item: event.calendarItemIdentifier,
      texts: [event.url?.absoluteString, event.location, event.notes])
  }
  print(MeetingsCommand.json(rows))
  exit(Exit.ok)
}
