# Code review and cleanup plan

Reviewed January 1, 2027, by someone who didn't write the code. iPhone at `8085c8e`, Android at `33fef0c`. Branches not joined into those weren't reviewed, except where it says so.

**In short:** the thinking is good, and the writing is too tight. The trading rules are tested with the firms' own numbers, the apps work offline, and most comments say why. But names are often vague, too much is packed on one line, and screens change saved data by hand. That last one has already caused a real bug.

## Fix first: two bugs

Both were shown with a small test that fails on today's code and passes with the fix.

### 1. An iPhone that restarted could lose the journal

`Ledger.swift`, `Playbook.swift`, `Store.swift`, `Sync.swift`

After a restart, an iPhone keeps an app's files locked until it is unlocked once. If the app starts in that time, `Ledger` can't open its file and carries on with an empty book. The next change saves that empty book over the real one. `Sync` can also take it for a fresh install and sign the trader out.

Today nothing wakes the app on purpose that early. Incoming calls will: [Apple's engineers confirm](https://developer.apple.com/forums/thread/784473) that a call can start an app before the first unlock. **So this must be fixed before calls are joined.**

Fix, in three parts:

1. **One gate.** `Launch.swift` makes nothing that holds saved data until the phone can read its files. It replaces `Opening.swift`, which treats any locked phone as unreadable and would leave calls unanswered.
2. **One way to read and write.** `SavedFile` refuses to write a file it couldn't open. `Ledger`, `Playbook`, `Sync`, `Website`, check-ins and the notification choices use it. `Sync` clears the sign-in only if its file is missing, never if it is locked.
3. **Check-ins move to a file.** Developers report that on iOS 17 and older, `UserDefaults` [stays empty after the unlock](https://github.com/RevenueCat/purchases-ios/issues/4623) in an app that started before it. So the gate alone doesn't protect them. The old value is copied, and removed only after the file is saved.

The bug, the guard and `SavedFile` were tested on Linux with a file that can't be opened. None of it has been tried on a restarted iPhone that gets a call, and that test decides whether calls can go live.

### 2. A payout can end up on the wrong account

`Sync.swift`, `makeRoom`; Android `Sync.kt`, `makeRoom`

If two phones each have an account called "Apex", sync renames one to "Apex #2". Fees and payouts point to an account by name, and sync doesn't rename those. Deleting the payout later then puts the money back on the wrong account. In the test, a $500 payout moved from one account to the other.

The rename in the accounts screen gets this right. There are two copies of one rule, and one forgot something.

Fix: one `renameAccount` in `Ledger`, used by both. Android is fixed in `1f0422c`. Its tests found a second effect: the room taken for the day also stayed on the old name, so opening the check-in again gave the day's losses back. The iPhone needs a test for that too. Sync is switched off today, so nobody has been hit by this.

## What is hard to read or in the wrong place, worst first

| | What | Where | Why it matters |
| --- | --- | --- | --- |
| 3 | Screens edit saved data by hand | iPhone: `TodayView`, `LogView`, `AccountsView`, `AddAccountView`, `ReviewView`, `PlaybookView`. Android: `WeekView`, `LogView`, `AddAccountView`, `AccountsView` | The cause of bug 2. Rules in screens can't be tested without a screen |
| 4 | The same file code is written out in full in `Ledger` and `Playbook`, and partly in `Sync` and `Website` | iPhone | Bug 1 has to be fixed in each. Android has it once, in `Kept` |
| 5 | Vague names | `Sync`: `free`, `agree`, `round`, `turn`, `now`. Also `Store`, `Home`, `Kept`, `take` | You have to read the whole file to follow one function |
| 6 | Too much on a line | 752 iPhone lines and 1,146 Android lines are over 120 characters. The longest pass 300 | The eye skips the middle, and so does a reviewer |
| 7 | `Motion.swift` does four jobs in 802 lines | iPhone | It plans the movement, draws it, holds page pieces, and has a counting number that reaches up into `Pit` |
| 8 | `PlaybookSync.swift` reads the database by column name with `!` | iPhone | One misspelled column crashes the app in the middle of a sync. Its `round` is about 60 lines |
| 9 | The rule "stores change on the main thread" isn't checked | iPhone `Store`, `Ledger`, `Playbook`, `Pit` | Nothing warns us if a later change breaks it |
| 10 | `Pit` is growing | both, and most on the calls branch | Each feature adds fields and setup to it |
| 11 | The daily stop is written in Swift and Kotlin, with separate tests | `DayState` | They could slowly drift apart |
| 12 | `DayState` needs the whole `Ledger`. `Ledger` also shrinks chart pictures | iPhone | Testing a rule on Linux takes a script that cuts pieces out of the file |
| 13 | Android's `rules` module also holds stores, sync and server. All its shared screens sit in one folder | Android | The name promises less than what is inside. iPhone has a folder per feature |
| 14 | Yes/no values that should be a named choice: `Pit.days`, `Pit.money` | Android | `days = false` means "show trades" |
| 15 | Errors by number: `Failure.broken(0)`, `.broken(200)`, `.broken(423)` | iPhone | 0 means "couldn't save" and 200 means "couldn't read the answer". Nobody would guess |
| 16 | Leftovers from before the tabs: `Floor.Scope.chatsHaveTab` looks for a tab by its title | iPhone | It is always true now. Changing the word "Chats" would bring old behavior back |
| 17 | `CheckInView` signs with the phone's real time, not the app's `Clock` | iPhone | A test that moves the clock gets a wrong signing time |
| 18 | Firm rules checked on a date sit next to the sums | `PropAccount.swift`, `Plan` | They go out of date. They should be easy to find and recheck |

Worth keeping as it is: `TradingDay`, `PropAccount`'s sums, the tests with firm numbers, `FloorHome` with its made-up people, and setting aside files the app can't read.

## Better names

Only types and functions. Names that are saved or sent stay as they are.

| Now | Becomes | Because |
| --- | --- | --- |
| `Store` | `CheckInStore` | It only holds check-ins, and there are two other stores |
| `Home` | `ServerSettings` | It holds the server's address and key |
| `FloorHome`, `LiveFloor` | `FloorService`, `LiveFloorService` | It is where the Floor gets its posts |
| `Journal` (in Sync) | `SyncedItems` | Journal is a tab |
| `Kept` (Android), new on iPhone | `SavedFile` | It is one saved file |
| `Sync.free()` / `alone` | `waitUntilIdle()` / `oneAtATime` | |
| `Sync.agree()` | `syncUntilSettled()` | |
| `Sync.round(_:)` | `exchange(_:)` | It sends changes and takes changes |
| `Sync.turn` | `accountSession` | It goes up when someone signs in or out |
| `Ledger.take(_: Account)` | `useRoomFromCheckIn(_:)` | |
| `Ledger.take(_: pieces)` | `apply(_:)` | |
| `Sift` (Android) | `TradeFilter` | |

## The plan

Steps A and B can start now. The rest waits until the features are joined. Each step is its own branch and pull request, and is read by someone else. Tests pass before the next one starts. Except for the bug fixes, **nobody using the app should notice any of it**.

| Step | What | How we know it is safe |
| --- | --- | --- |
| **A. Bugs** | Fix 1 and 2, in the branches that own those files | The two new tests, then a try on a restarted iPhone |
| **B. New code follows the rules** | Every thread writing code reads [code-rules.md](code-rules.md) | Review before joining |
| **1. Safety net** | Save real entries from today's version as test files. Write one file of example days with the right answers, and run it on both phones | It passes on both apps before anything moves |
| **2. Named actions** | Move data changes out of screens, one store at a time. Clear 3, 14, 16 and 17 | Every new action gets a test. Screen tests stay unchanged |
| **3. Names** | The table above, one name per commit, nothing else in it | The compiler, and the old entries from step 1 |
| **4. Layout** | One statement a line, 120 characters. A formatter does it in one commit per app, and a check keeps it that way. The check runs on Linux, so it doesn't use the shared Macs | No change in what the code does |
| **5. Large files** | Split `Motion.swift` into plan, stage and page pieces. Split `Sync.swift` into sign-in and syncing. Give `PlaybookSync` typed rows. Split the large pages | Motion is looked at on a real phone. Sync runs its local server tests |
| **6. Rules package** | iPhone rules move into their own Swift package with no screens, files or server. `DayState` takes values. On Android, rules and data become two modules | The compiler now refuses a wrong arrow. Rule tests run on Linux in seconds |
| **7. Sync package** | Stores, sync and server move out of the iPhone app the same way. The script that cuts files apart for Linux tests goes | The local server tests, without the script |
| **8. Main thread by default** | Turn it on for the iPhone app, off for rules | The compiler. Warnings first, then errors |
| **9. Smaller `Pit`** | Each feature owns its pages and setup | Screen tests |

### How far it is

The iPhone cleanup started on January 1, 2027, from `a134b60`, the first version with every feature joined.

- **A and B:** done. Nobody has tried a restarted iPhone that gets a call yet.
- **1. Safety net:** done on the iPhone. The days are in [shared/example-days.json](../../shared/example-days.json), worked out by hand, and `ExampleDaysTests` plays them. Entries from the older versions are in `OldJournalTests`. The same file has a Kotlin test that isn't on the Android branch yet.
- **2. Named actions:** done on the iPhone, with `StoreActionsTests`. That clears 3, 4, 16 and 17 there. Android still has 3 and 14.
- **3. Names:** done on the iPhone. `take` is two functions now, and each says what it does.
- **4. Layout:** done on the iPhone. [ios/layout.sh](../../ios/layout.sh) lays out the code with Apple's formatter, and GitHub checks every push on Linux. The same check stops a screen from changing saved data by hand.
- **5. Large files:** done on the iPhone. `Motion` is now when, what (`MotionPlan`, with tests) and how it is drawn (`MotionStage`). `AccountAccess` holds the sign-in, apart from `Sync`. The columns of a strategy's rows have names the compiler checks, which clears 7 and 8. Motion still has to be looked at on a real phone.
- **6. Rules, and 7. Sync:** done on the iPhone, as folders instead of packages. [architecture.md](architecture.md), choice 9, says why. What a change does to the journal is in `LedgerBook`, and `Ledger` only saves it. `DayState` takes values, and chart pictures have their own file. That clears 12. The script that cut files apart for Linux tests is gone, and 95 rule tests now run there.
- **8. Main thread:** done on the iPhone. The stores are marked, and the compiler refuses a wrong thread. [architecture.md](architecture.md), choice 8, says why it isn't the default for the whole app. That clears 9.
- **9. Smaller `Pit`:** done on the iPhone. `WaysBack` decides where Back goes, with its own tests. The counting number no longer reaches into `Pit`. That clears 10.
- **Also cleared:** 15, because a failed request now says what went wrong by name, and 18, because the firms' rules and the date they were checked are alone in `Rules/Plan.swift`.
- **Android:** the same steps are done on its own branch, at `eb41c2f`, with the iPhone's names and a folder for each feature. `rules`, `data` and `app` are three modules. `Pit.kt` is still over the 200 lines we set in [architecture.md](architecture.md), choice 5.
- **Left:** a look at the motion on a real iPhone.

Order matters. The safety net comes first because everything after it moves code. Layout comes before splitting, so a split shows only what moved. Packages come late, because names and wrong arrows are cheaper to fix inside one module.

While this runs, one thread at a time changes a file. A new feature waits for the step that touches its files, or goes first.
