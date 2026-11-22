/// Text typed in a field that's saved when the field is left. It remembers what the field started from, so only what
/// was actually typed is sent: a change someone else made meanwhile isn't undone by a field nobody touched, and it
/// shows as soon as it comes, unless something has been typed since.
struct Draft: Equatable {
  /// What the field shows.
  var text: String
  /// What it was loaded with, or last saved.
  private(set) var base: String

  init(_ value: String = "") {
    text = value
    base = value
  }

  /// Something was typed since it was loaded or saved.
  var edited: Bool { text != base }

  /// A new value from the space (someone else's change, or this one coming back).
  mutating func update(_ value: String) {
    if !edited { text = value }
    base = value
  }

  /// What was typed was sent: it's the new starting point.
  mutating func saved(_ value: String) {
    text = value
    base = value
  }

  /// Back to what it was: an empty name isn't kept.
  mutating func revert() { text = base }
}
