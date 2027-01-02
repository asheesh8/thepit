# How the phone apps are built

This covers the iPhone app (`ios/`, SwiftUI) and the Android app (`android/`, Kotlin and Compose). The website is separate.

Read this first, then [code-rules.md](code-rules.md). What is wrong today, and the order we fix it in, is in [cleanup-plan.md](cleanup-plan.md).

## The idea in one minute

A trader writes things down. The phone saves them at once. If they signed in, a copy travels to their account later.

Every screen asks the same question: given what the trader wrote, what should they see now? So we keep what they wrote, and work the rest out. We never save "$320 left today". We save the check-in and the trades, and calculate it.

## The parts

Arrows mean "is allowed to use". Nothing points back up.

```
App          Pit, RootView          where the trader is, and building everything once at launch
 |
Features     CheckIn, Today, Log, Review, Accounts, Playbook, Floor, Calls, ...
 |       \
 |        Design                    colors, type, page pieces, motion
 |
Sync         Sync, Website          what goes to the account, and what comes back
 |       \
 |        Server                    one request at a time. Knows addresses, not screens
 |
Stores       check-ins, Ledger, Playbook    the only code that changes saved things
 |
Rules        TradingDay, DayState, PropAccount, Trade, ...    plain calculations
```

| Part | It may | It may not |
| --- | --- | --- |
| Rules | take values and return values | read a file, a clock it wasn't given, the network, or a screen |
| Stores | hold one kind of thing, save it, change it through named actions | know about screens, sign-in or the server |
| Server | send a request, and turn a bad answer into one of our errors | decide what the trader sees |
| Sync | read stores, call the server, settle two versions of one thing | be needed for the app to work |
| Design | draw what it is given | know what a trade or an account is |
| Features | show stores, and call their actions | reach into another feature, or edit a store's data by hand |
| App | connect the parts and move between pages | hold trading rules |

On iPhone, the folder says which part a file is in: `ThePit/Rules`, then `ThePit/Data` for stores, sync and server, then a folder for each feature. `ios/test-rules.sh` builds the rules by themselves, so a rule that leans on a store or a screen fails on GitHub.

**One feature needs another?** It asks the app to open a page (`pit.page = .trade(id)`), or it uses a store or rule both may use. It doesn't use the other feature's views.

**What happens when a trade is logged**

1. `LogView` collects the answers and calls `ledger.add(trade, ...)`.
2. `LedgerBook` works out what the trade does to everything else, and `Ledger` saves the result to the phone.
3. Every screen that reads the book redraws. `DayState` works out what is left today.
4. `Sync` notices the change, waits two seconds for more, and sends it. Offline, it tries again later.

## Where the code isn't there yet

The picture above is the target. On January 2, 2027, these don't fit it:

- On iPhone, `Rules` is proven to stand alone, and `Rules` with `Data` to need no screen. Nothing yet stops one feature's screens from using another's.
- Android has a separate `rules` module, which is good. It also holds the stores, sync and server code.
- On iPhone, `Tally`, the counting number, reads `Pit`.

## The big choices, and the thinking behind them

Each one says what problem it solves, what else we looked at, why this one won, and what would change our mind.

### 1. Two native apps, with the rules written twice

- **Problem:** it should feel like a real iPhone app and a real Android app, with calls and notifications.
- **Also considered:** wrapping the website; one shared app in React Native or Flutter; native screens over one shared Kotlin rules library.
- **Why this:** Ashish asked for Swift and Kotlin. Native gives the best motion, calls and accessibility, and each app can be read on its own.
- **The price:** the daily stop exists in two languages and could drift apart. Today one file of saved iPhone entries is checked on Android. That proves the two can read each other, not that they calculate the same.
- **What we add:** one file of example days with the right answers, which both test suites run.
- **Change our mind if:** the two apps give a trader different numbers more than once after that. Then the rules move into one shared library.

### 2. The phone is saved first, the server second

- **Problem:** a trader logs a loss in seconds, perhaps with no signal. It can't wait for a server, and it can't get lost.
- **Also considered:** reading and writing straight to the server, as the website does.
- **Why this:** the app works with no account and no connection. A server problem can't stop someone checking in.
- **The price:** two phones can change the same thing, so we need rules for which one wins.
- **Change our mind if:** never for the journal. The Floor and chats already work the other way, because they are about other people.

### 3. When two phones disagree, the careful answer wins

- **Problem:** one account shows $700 left on one phone and $400 on the other.
- **Also considered:** last change wins; asking the trader; merging every field by itself.
- **Why this:** a wrong high number can cost someone their account, and a wrong low one costs a tap. So the smaller room wins, and the first signed check-in wins. Strategies are only words, so they merge line by line.
- **Change our mind if:** traders report numbers that are often too low.

### 4. No view model for every screen

- **Problem:** screens need state, and something has to own it.
- **Also considered:** a view model per screen, which [Google recommends for Android](https://developer.android.com/topic/architecture/recommendations); a framework such as The Composable Architecture on iPhone.
- **Why this:** most screens show the same few stores. A view model each would mostly copy values from a store to a view, and a copy can be out of date. `DayState` does the real work once and is tested without a screen.
- **The price:** logic can leak into views, and some has. The rule that only stores change data is what holds this together.
- **Change our mind if:** a screen has to load, retry and cancel by itself. Then that feature gets its own model. `Floor` already is one.

### 5. One `Pit` object at the top

- **Problem:** pages need to know where the trader is, and reach the stores.
- **Also considered:** passing each store down by hand; a navigation object per feature; a dependency injection library.
- **Why this:** one place to look, and tests build a whole app in one line.
- **The price:** every screen can reach everything, and each new feature wants a field on it. On the calls branch it also connects the phone's ringing.
- **The limit we set:** `Pit` holds where you are, and the stores. A feature's own pages go in its own list, as `PlaybookPage` does. A feature's setup goes in that feature.
- **Change our mind if:** `Pit` passes 200 lines, or two features keep clashing in it. Then each feature gets its own object and only the stores it needs.

### 6. Each store saves one file

- **Problem:** keep entries safe through app updates and phones that die halfway.
- **Also considered:** SwiftData on iPhone, Room on Android, or SQLite on both.
- **Why this:** a trader's journal is small, and a whole file is either saved or not. It is easy to read, back up and test, and the same on both phones. A file this version can't read is set aside, not overwritten. On iPhone every one of these files goes through `SavedFile`, which refuses to write a file it couldn't open. Nothing that holds saved data is made before the phone's first unlock after a restart; `Launch` waits for that. Check-ins move from the phone's settings storage (`UserDefaults`) to a file too, because `UserDefaults` gives no error when it can't be read.
- **The price:** every change writes the whole file, on the main thread.
- **Change our mind if:** saving gets slow enough to drop a frame on the oldest phone we support. Nobody has measured this yet. It should be tried with a few years of made-up trades.

### 7. Features talk to a protocol, not to the server

- **Problem:** testing the Floor shouldn't need a server and real people.
- **Also considered:** calling Supabase's own library from the screens.
- **Why this:** `Floor` asks for a `FloorService`. The live app gives it the real one, and tests give it made-up people. The database decides who may see or change a row, so the app is never the only guard.
- **Change our mind if:** a protocol has only ever had one version and no test uses it. Then it is just an extra file.

### 8. Saved things change on the main thread

- **Problem:** two threads changing one journal can lose an entry.
- **Also considered:** an actor for each store.
- **Why this:** screens read stores all the time, and the work is small. One thread is simple to reason about. Slow work such as network calls and pictures happens elsewhere and brings its result back.
- **How it is checked:** on iPhone, every store, `Sync`, `Floor` and `Pit` is marked `@MainActor`, so the compiler refuses a change from another thread. The rules belong to no thread.
- **Why not the newer setting:** Apple can make the main thread [the default for a whole app](https://developer.apple.com/videos/play/wwdc2025/268). It works on a whole module, and our rules are in the same one, so they would be tied to the main thread too.
- **The price:** each new store has to be marked by hand.

### 9. Walls between parts come after the features are joined

- **Problem:** only habit keeps the parts apart on iPhone.
- **Also considered:** splitting into packages today.
- **Why wait:** several branches are changing the same files. Moving them now would turn every join into a conflict, and could break the next phone version.
- **What we did:** rules first, then stores and sync, as folders that are also built by themselves on Linux. We planned real packages. In a package, every type, property and function another part uses has to be marked `public`, which adds hundreds of words that say nothing about trading. The separate build catches the same wrong arrows.
- **Change our mind if:** a second app or a widget needs the rules. Then they become a real package.
