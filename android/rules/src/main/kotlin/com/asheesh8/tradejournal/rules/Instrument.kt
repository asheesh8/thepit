package com.asheesh8.tradejournal.rules

/** What a future is on. The micro and the full contract are the same market, so they look the same in the app. */
enum class Instrument(val title: String, val micro: String, val full: String) {
    Nasdaq("Nasdaq", "MNQ", "NQ"),
    SAndP("S&P", "MES", "ES"),
    Dow("Dow", "MYM", "YM"),
    Russell("Russell", "M2K", "RTY"),
    Gold("gold", "MGC", "GC"),
    Silver("silver", "SIL", "SI"),
    Oil("oil", "MCL", "CL"),
    Gas("gas", "MNG", "NG");

    companion object {
        /**
         * A month and a year after the symbol, such as the H7 in "MNQH7", or the 1! some charts use for the nearest.
         */
        private val contract = Regex("([FGHJKMNQUVXZ]\\d{1,2}|1!)$")

        /** Null for a market this app has no picture of. */
        fun of(symbol: String): Instrument? = find(symbol)?.first

        /** "Micro Nasdaq" for MNQ and "Nasdaq" for NQ. Null for a market this app doesn't know by name. */
        fun nameOf(symbol: String): String? {
            val (instrument, isMicro) = find(symbol) ?: return null
            return if (isMicro) "Micro ${instrument.title}" else instrument.title.replaceFirstChar(Char::uppercase)
        }

        private fun find(symbol: String): Pair<Instrument, Boolean>? {
            val typed = symbol.trim().uppercase().removePrefix("/")
            for (name in listOf(typed, typed.replace(contract, ""))) {
                entries
                    .firstOrNull { it.micro == name }
                    ?.let {
                        return it to true
                    }
                entries
                    .firstOrNull { it.full == name }
                    ?.let {
                        return it to false
                    }
            }
            return null
        }
    }
}
