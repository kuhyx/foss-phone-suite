package com.kuhy.phone.sms

/** Finds one-time codes. `lib/sms/text/spans.dart` has the same patterns: keep them the same. */
object Codes {
    private const val WORD =
        """(?<![\p{L}\d])(?:kod(?:u|em|y)?|has[łl][oa]|(?:pass)?codes?|password|otp|pin)""" +
            """(?![\p{L}\d])"""
    private const val NUMBER =
        """(?<![\p{L}\d.+*-])(?<!\d[.,:/ -])(?:G-)?(\d{3}[ -]\d{3}|\d{4,8})""" +
            """(?![\p{L}\d]|[.,:/ -]\d| ?(?:pln|zł|zl|eur|usd|gbp|€|\$))"""
    private val after = Regex("""$WORD[\s\S]{0,60}?$NUMBER""", RegexOption.IGNORE_CASE)
    private val before = Regex("""$NUMBER\D{0,60}?$WORD""", RegexOption.IGNORE_CASE)

    fun find(text: String): String? =
        (after.find(text) ?: before.find(text))?.groupValues?.get(1)?.filter(Char::isDigit)
}
