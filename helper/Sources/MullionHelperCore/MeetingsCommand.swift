// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// `mullion-helper meetings`: the events that start in a window, read with
/// EventKit under the Calendars access of the app that runs it (OmniWM), for
/// when Mullion has no Full Disk Access to read Calendar's database. It
/// prints the same rows as the provider's query of that database, for
/// meetings.jq: [{start, finish, title, calendar, item, text}].
public enum MeetingsCommand {
  /// The arguments after `meetings`, as the usage shows them.
  public static let usageArguments =
    "--from <unix-seconds> --to <unix-seconds> [--hide <calendar-id>]..."

  /// What to read: the events that start from `from` to `to` (Unix
  /// seconds), except those in the calendars with the `hidden` identifiers.
  public struct Request: Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var hidden: Set<String>

    /// Whether an event can be a meeting: it starts in the window (EventKit
    /// also gives those already on by then) and is not all-day, cancelled or
    /// declined by you. `declined` comes last, and only when the rest holds:
    /// it loads the event's attendees.
    public func keeps(
      start: Int, allDay: Bool, cancelled: Bool, declined: @autoclosure () -> Bool
    ) -> Bool {
      (from...to).contains(start) && !allDay && !cancelled && !declined()
    }
  }

  /// The request in the arguments after `meetings`: --from and --to once
  /// each, in whole seconds, and any number of --hide, in any order. nil on
  /// a usage error.
  public static func request(_ args: [String]) -> Request? {
    var from: Int?
    var to: Int?
    var hidden: Set<String> = []
    var rest = args[...]
    while let flag = rest.popFirst() {
      guard let value = rest.popFirst(), !value.isEmpty else { return nil }
      switch flag {
      case "--from":
        guard from == nil, let seconds = seconds(value) else { return nil }
        from = seconds
      case "--to":
        guard to == nil, let seconds = seconds(value) else { return nil }
        to = seconds
      case "--hide": hidden.insert(value)
      default: return nil
      }
    }
    guard let from, let to, from < to else { return nil }
    return Request(from: from, to: to, hidden: hidden)
  }

  /// Digits only: Int also takes a sign.
  private static func seconds(_ text: String) -> Int? {
    text.allSatisfy { ("0"..."9").contains($0) } ? Int(text) : nil
  }

  /// A date's Unix time in whole seconds; nil for one an Int cannot hold (a
  /// broken event), which would otherwise end the whole reading.
  public static func seconds(_ time: Double) -> Int? {
    Int(exactly: time.rounded(.towardZero))
  }

  public struct Row: Sendable {
    var start: Int
    var finish: Int
    var title: String
    var calendar: String
    var item: String
    var text: String

    /// `texts`: where a call link may be, the likeliest place first.
    public init(
      start: Int, finish: Int, title: String?, calendar: String?, item: String, texts: [String?]
    ) {
      self.start = start
      self.finish = finish
      self.title = title ?? ""
      self.calendar = calendar ?? ""
      self.item = item
      self.text = texts.compactMap(\.self).joined(separator: " ")
    }

    var json: String {
      "{\"start\":\(start),\"finish\":\(finish),\"title\":\(JSONText.quote(title)),"
        + "\"calendar\":\(JSONText.quote(calendar)),\"item\":\(JSONText.quote(item)),"
        + "\"text\":\(JSONText.quote(text))}"
    }
  }

  /// The rows as one JSON array, on one line.
  public static func json(_ rows: [Row]) -> String {
    "[" + rows.map(\.json).joined(separator: ",") + "]"
  }
}
