# How we write code here

For both phone apps. The test for every rule: could Ashish open this file in six months and change it without asking anyone?

New code follows these now. Old code is changed in the order in [cleanup-plan.md](cleanup-plan.md), not whenever someone passes by.

## What we take from Ashish's own code

The first version of the website, March 10, 2026, is the closest thing we have to Ashish's own style. Those commits carry no sign of an AI tool, but the history can't prove who typed them. Later commits were mostly made with Codex or Claude.

**Keep:**

- **Names that say what happens:** `loadEntries`, `submitComment`, `handleUnfollow`, `alreadyFollowing`.
- **Leave early:** `if (!file) return`, then the real work.
- **The same order in every file:** what it remembers, what it can do, what it shows.
- **Short comments in a normal voice:** `// people who follow me`, `// don't show posts on winning/losing filters`.
- **One screen or card in each file, with the file named after it.**

**Do differently:**

- **Errors were often ignored.** A failed request looked the same as an empty list. Here, every failure is shown, retried, or explained in a comment.
- **Screens did everything:** server calls, sums and layout in one function. Here those are separate, so the sums can be tested.
- **Styles were copied from place to place.** Here they come from the shared pieces.

## 1. Names

Use the word a trader or a new developer would use. If a name needs a comment to say what it is, change the name.

Android, `Pit.kt`, before:

```kotlin
/** Which part of Journal is open: trades or days. */
var days by mutableStateOf(false)
```

After:

```kotlin
enum class JournalPart { Trades, Days }

var journalPart by mutableStateOf(JournalPart.Trades)
```

- Functions start with a verb: `waitUntilIdle()`, not `free()`.
- Yes or no values read as a question: `isLocked`, `hasChart`, `needsReply`.
- One word, one meaning. `Journal` is the tab, so what sync sends is `SyncedItems`.
- Short names are fine when they live for two or three lines: `i`, `a`, `b`.
- Keep the app's own words: Ledger, Playbook, Floor, check-in, room, stop. Explain each once, where its type is declared.
- In Compose, give a button `{ go() }`, not `::go`, when `go` is a function inside the same composable. Compose can take two of those references for the same one, and the button keeps acting on old values. It happened once, in the forgotten password link.
- Kotlin enum cases are written `LikeThis`. If the saved name has to differ, say so with `@SerialName`.

**Saved names are promises.** A property or enum case that is written to the phone or sent to the account can't simply be renamed, or old entries stop opening. Keep the old name with `CodingKeys` or `@SerialName`, and add a test that opens an old entry. Types and functions can be renamed freely.

## 2. Shape

- One statement on a line. No `;` to save space.
- Lines stop at 120 characters.
- On iPhone, run `ios/layout.sh` before you commit. GitHub checks it.
- A function does one thing and fits on a screen, about 40 lines.
- A file has one subject. At about 300 lines, ask what the second subject is.
- Files are ordered: what it holds, how it starts, what it does, private helpers.
- Don't put `if`, `?:` and `map` inside each other. Name the middle step.

iPhone, `PlaybookSync.swift`, before:

```swift
new.tests = cells["sample_size"]!.number.map { Int($0) }; new.lesson = cells["lesson"]!.text
```

After:

```swift
new.tests = row.sampleSize
new.lesson = row.lesson
```

The column names move into one small type that reads the row. A misspelled column then fails in one tested place, not as a crash in the middle of a sync.

## 3. Only a store changes its data

Screens call a named action. They don't edit `book` by hand.

iPhone, `TodayView.swift`, before:

```swift
private func stop() { pit.motion.cross(); pit.ledger.change { $0.hold = nil; $0.doneDay = pit.day; $0.doneCount = pit.ledger.trades(on: pit.day).count } }
```

After, in the screen:

```swift
private func stopForToday() {
    pit.motion.cross()
    pit.ledger.stopTrading(on: pit.day)
}
```

And in `Ledger.swift`:

```swift
/// Ends the day early because the trader chose to.
func stopTrading(on day: TradingDay) {
    // The count tells a later trade apart: "I chose to stop, then traded again."
    let tradeCount = trades(on: day).count
    change { book in
        book.hold = nil
        book.doneDay = day
        book.doneCount = tradeCount
    }
}
```

This isn't only about looks. Renaming an account was written once in a screen and again, shorter, in sync. The sync copy forgot fees and payouts, so they could end up on the wrong account. One named action can't disagree with itself.

## 4. Comments

Write what the reader can't see: why it is like this, which firm's rule it follows, what breaks if it changes. Write it as you would say it to a friend.

Good, from `Sync.swift`:

```swift
/// A sign-in can be renewed only once, so two askers share one renewal.
```

Not useful, because it repeats the code:

```swift
// Set the trade count to zero
tradeCount = 0
```

Hiding a bad name, from `Root.swift`:

```swift
/// What Today last said they can still lose, so the next number can count from it.
var shown: Int?
```

Better:

```swift
/// The next number counts up or down from this one.
var lastAmountLeftShown: Int?
```

- Every type gets one or two lines on what it is for. So does any function whose name can't say it all.
- A number from outside gets its source and date: `// Topstep help page, read January 1, 2027`.
- A workaround says what it works around, and when it can go.
- Wrong comments are worse than none. Change the code, change the comment.
- In a long screen, short labels such as `// MARK: Not trading` are welcome.

## 5. When something goes wrong

Ask three things: can the trader lose something, do they need to know, and can we try again?

- `try?` and an empty `catch` need a comment saying why it is safe to ignore.
- "Nothing there" and "couldn't read it" are different answers. Never treat the second as the first.
- No `!` on anything that came from a file, a server or the trader.
- Errors have names. `Failure.broken(0)` tells the next reader nothing. `Failure.couldNotSave` does.
- Words for the trader say what happened and what to do, in the app's own voice.

iPhone, `Ledger.swift`, before:

```swift
guard let file, let data = try? Data(contentsOf: file) else { book = Book(); return }
```

After:

```swift
guard let data = file.read() else {
    // Missing on a first launch, or locked. `SavedFile` knows which, and won't write over a locked one.
    return
}
```

`SavedFile` is the only code that opens the app's own files, so no store can forget the difference.

## 6. Tests

- Every trading rule has a test, with the firm's own numbers where the firm publishes them.
- A test's name says what should be true: `testTopstepLocksAtTheStart`.
- A bug gets a failing test first, then the fix.
- The same rule gets the same examples on both phones.
- Use the app's `Clock`, never the real time, in anything a test looks at.
- Screen tests check what a trader can do. They don't check how it is built.

## 7. Before code is joined

Someone who didn't write it reads it, and asks:

1. Can I say what each file is for after one read?
2. Does every arrow point the right way in [architecture.md](architecture.md)?
3. Is any trading rule in a screen, or written twice?
4. What happens offline, signed out, on a full phone, and with an old entry?
5. Is there a test that would fail if this broke?
6. Did this change do one thing? Cleaning up and changing behavior are separate commits.
