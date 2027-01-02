package com.asheesh8.tradejournal.data.floor

/** Where whys and links come from: ThePit's server, or made-up ones for trying the app out. */
interface ProfileDetailsService {
    /** Null when there is nobody there, or when one of the two blocked the other. */
    suspend fun loadDetails(person: String): ProfileDetails?

    /** Puts the why on the trader's own page. An empty one takes it off. */
    suspend fun showWhy(why: String)

    /** [position] is its place in the list, from 0. */
    suspend fun addLink(title: String, address: String, category: LinkCategory, position: Int)

    suspend fun removeLink(id: String)
}

class LiveProfileDetails(private val floor: LiveFloorService) : ProfileDetailsService {
    override suspend fun loadDetails(person: String) =
        floor.one("floor_extras", ProfileDetails.serializer(), "who" to floor.key(person))

    override suspend fun showWhy(why: String) =
        floor.write("profiles?id=eq.${floor.mine}", floor.row("goal_text" to why), "PATCH")

    override suspend fun addLink(
        title: String,
        address: String,
        category: LinkCategory,
        position: Int,
    ) {
        val row =
            floor.row(
                "user_id" to floor.mine,
                "title" to title,
                "url" to address,
                "category" to LinkCategory.serializer().descriptor.getElementName(category.ordinal),
                "sort_order" to position,
            )
        floor.write("resources", row)
    }

    override suspend fun removeLink(id: String) = floor.write("resources?id=eq.${floor.key(id)}", method = "DELETE")
}
