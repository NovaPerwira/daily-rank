package com.example.flutter_application_1.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AmountParserTest {
    private fun id(s: String) = AmountParser.parseMinor(s, NumberFormat.ID)
    private fun en(s: String) = AmountParser.parseMinor(s, NumberFormat.EN)

    @Test fun indonesianFormats() {
        assertEquals(125_000_050L, id("1.250.000,50"))
        assertEquals(50_000_000L, id("500.000"))
        assertEquals(1_250_000_00L, id("1250000"))
        assertEquals(50L, id("0,50"))
        assertEquals(5L, id("0,05"))
        assertEquals(100_00L, id("100"))
        assertEquals(12_345_67L, id("12.345,67"))
    }

    @Test fun englishFormats() {
        assertEquals(125_000_050L, en("1,250,000.50"))
        assertEquals(50_000_000L, en("500,000"))
        assertEquals(1_250_000_00L, en("1250000"))
        assertEquals(50L, en("0.50"))
    }

    @Test fun wrongLocaleIsRejectedNotReinterpreted() {
        assertNull(id("1,250,000.50"))
        assertNull(en("1.250.000,50"))
        assertNull(id("1.25")) // not a 3-digit group, not a valid ID decimal
        assertNull(id("1,250")) // 3 decimals
        assertNull(en("1.250.000"))
    }

    @Test fun malformedGroupingIsRejected() {
        for (s in listOf("1.25.000", "1..000", ".500", "500.", "1.2345", "12.34.567,00")) assertNull(s, id(s))
        for (s in listOf("1,25,000", "1,,000", ",500", "500,", "1,2345")) assertNull(s, en(s))
    }

    @Test fun zeroNegativeAndJunkAreRejected() {
        for (s in listOf("0", "0,00", "-5.000", "+5.000", "", " ", "abc", "1e6", "Rp1.000", "1 000", "007", "٣٤٥")) assertNull(s, id(s))
        assertNull(en("0.00"))
    }

    @Test fun surroundingWhitespaceIsTrimmed() {
        assertEquals(1_000_00L, id(" 1.000 "))
    }

    @Test fun amountsAboveTheLimitAreRejected() {
        assertEquals(AmountParser.MAX_MAJOR * 100, id("9.999.999.999.999"))
        assertNull(id("10.000.000.000.000"))
        assertNull(id("99999999999999999999"))
    }
}
