package com.asheesh8.tradejournal.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.floor.Typed
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Bold
import com.asheesh8.tradejournal.shared.Chevron
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.Tap
import com.asheesh8.tradejournal.shared.Words

private class Lesson(val who: String, val what: String, val kind: String, val link: String)

private val lessons =
    listOf(
        Lesson(
            "PB Trading",
            "What to write before, during and after a trade.",
            "19 minute video",
            "https://www.youtube.com/watch?v=V9TZfY2Okn0",
        ),
        Lesson(
            "Brett Steenbarger",
            "Five ways journals go wrong.",
            "Article",
            "https://traderfeed.blogspot.com/2019/05/trading-psychology-techniques-1-keeping.html",
        ),
        Lesson(
            "Jared Tendler",
            "Three questions for a blank page.",
            "Article",
            "https://jaredtendler.com/effective-journaling",
        ),
        Lesson(
            "ICT",
            "Marking up a Nasdaq chart, from the month down.",
            "Video",
            "https://www.youtube.com/watch?v=FQqwmDJOtxk",
        ),
        Lesson(
            "ICT",
            "Write every day, even with no trade.",
            "58 minute video",
            "https://www.youtube.com/watch?v=QSqIeu9tjek",
        ),
        Lesson(
            "Brett Steenbarger",
            "Plan for being wrong first.",
            "Short video",
            "https://www.youtube.com/watch?v=Zac73JRW4oI",
        ),
        Lesson(
            "Brett Steenbarger",
            "Turn a grade into tomorrow’s plan.",
            "Webinar",
            "https://www.youtube.com/watch?v=nW5EfXCkqKI",
        ),
    )

/** People who teach journaling well, and what each one is good for. */
@Composable
fun LearnView() {
    val platform = LocalPlatform.current
    BlocksPage("Learn to journal") {
        Words(
            listOf(app("Start with"), mine("one line a day.")),
            34,
            Modifier.padding(horizontal = 2.dp, vertical = 4.dp),
        )
        Block {
            lessons.forEachIndexed { i, lesson ->
                if (i > 0) Hair()
                Tap(
                    { platform.open(lesson.link) },
                    Modifier.fillMaxWidth(),
                    says = "${lesson.what} ${lesson.who}. ${lesson.kind}. Opens outside the app.",
                ) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp),
                        Arrangement.spacedBy(10.dp),
                        Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                            Typed(lesson.what, 19, weight = Bold)
                            Ink(LocalSurface.current.soft) { Label("${lesson.who}. ${lesson.kind}.", 15) }
                        }
                        Chevron()
                    }
                }
            }
        }
        Ink(LocalSurface.current.soft) {
            Label(
                "These open outside the app. ${platform.appName} isn’t connected to any of these people.",
                15,
                Modifier.padding(horizontal = 2.dp),
            )
        }
    }
}
