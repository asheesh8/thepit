package com.asheesh8.tradejournal.data.sync

import java.util.Locale

/** What can go wrong with an account. */
sealed interface SignInProblem {
    data object Wrong : SignInProblem

    data object Offline : SignInProblem

    /** This phone holds another trader's journal. */
    data class SomeoneElse(val email: String) : SignInProblem

    data object Broken : SignInProblem

    data object Unconfirmed : SignInProblem

    data object Taken : SignInProblem

    data object EmailTaken : SignInProblem

    data object EasyPassword : SignInProblem

    data object BadEmail : SignInProblem

    data object TooMany : SignInProblem

    /** Words from the server itself. */
    data class Said(val words: String) : SignInProblem
}

sealed interface SignUp {
    data object SignedIn : SignUp

    data object CheckEmail : SignUp

    data class Failed(val why: SignInProblem) : SignUp
}

internal fun explain(failure: Server.Failure): SignInProblem =
    when (failure) {
        is Server.Failure.Refused -> SignInProblem.Wrong
        is Server.Failure.Unreachable -> SignInProblem.Offline
        is Server.Failure.Said -> SignInProblem.Said(failure.words)
        is Server.Failure.TurnedDown ->
            when (failure.code) {
                "email_not_confirmed" -> SignInProblem.Unconfirmed
                "weak_password" -> SignInProblem.EasyPassword
                "user_already_exists",
                "email_exists" -> SignInProblem.EmailTaken
                "email_address_invalid",
                "validation_failed" -> SignInProblem.BadEmail
                "over_email_send_rate_limit",
                "over_request_rate_limit" -> SignInProblem.TooMany
                else -> SignInProblem.Broken
            }
        is Server.Failure.NotThere,
        is Server.Failure.Unreadable,
        is Server.Failure.NotSaved -> SignInProblem.Broken
    }

/** The website's own rule: letters, numbers and _, 3 to 15 of them. */
fun cleanUsername(typed: String) =
    typed.lowercase(Locale.ROOT).filter { it in 'a'..'z' || it in '0'..'9' || it == '_' }.take(15)
