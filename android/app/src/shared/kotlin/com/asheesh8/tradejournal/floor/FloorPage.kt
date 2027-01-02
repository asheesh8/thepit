package com.asheesh8.tradejournal.floor

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.Reported

sealed interface FloorPage {
    data class Item(val ref: FloorItem.Ref) : FloorPage

    data class CallOut(val trade: String, val name: String) : FloorPage

    data class Person(val id: String) : FloorPage

    data object People : FloorPage

    /** Changing what others see of this trader. */
    data object Edit : FloorPage

    /** What this trader shared, the way it stands in the feed. */
    data object MyPosts : FloorPage

    data class Chat(val id: String) : FloorPage

    /** What a group wrote down together. */
    data class SharedNotes(val chat: String) : FloorPage

    data object NewChat : FloorPage

    data object Write : FloorPage

    data class Share(val trade: String) : FloorPage

    data class Report(val what: Reported) : FloorPage

    data class Request(val id: String) : FloorPage

    data object AskForFeature : FloorPage

    /** Why somebody trades, and what shaped how. */
    data class ResourceLinks(val person: String, val name: String) : FloorPage

    data object AddResourceLink : FloorPage
}
