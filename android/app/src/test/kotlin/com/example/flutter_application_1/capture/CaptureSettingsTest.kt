package com.example.flutter_application_1.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class CaptureSettingsTest {
    // Byte-for-byte what the Dart side writes for the defaults (AutoCaptureSettings.defaults().encode()).
    private val dartDefaults = """{"schemaVersion":2,"enabled":true,"sources":["bank","wallet","commerce"],"mode":"hybrid","privacy":"local","apps":[]}"""

    private fun json(
        version: String = "2",
        enabled: String = "true",
        sources: String = """["bank"]""",
        mode: String = "\"hybrid\"",
        privacy: String = "\"local\"",
        apps: String = """["a.b"]""",
    ) = """{"schemaVersion":$version,"enabled":$enabled,"sources":$sources,"mode":$mode,"privacy":$privacy,"apps":$apps}"""

    @Test fun parsesWhatDartWritesForDefaults() {
        val s = CaptureSettings.parse(dartDefaults)!!
        assertEquals(true, s.enabled)
        assertEquals(setOf(SourceCategory.BANK, SourceCategory.WALLET, SourceCategory.COMMERCE), s.sources)
        assertEquals(CaptureMode.HYBRID, s.mode)
        assertEquals(emptySet<String>(), s.apps)
    }

    @Test fun pickedAppsParse() {
        assertEquals(setOf("a.b", "c.d"), CaptureSettings.parse(json(apps = """["a.b","c.d"]"""))!!.apps)
    }

    @Test fun everyModeParses() {
        assertEquals(CaptureMode.AUTOMATIC, CaptureSettings.parse(json(mode = "\"automatic\""))!!.mode)
        assertEquals(CaptureMode.HYBRID, CaptureSettings.parse(json(mode = "\"hybrid\""))!!.mode)
        assertEquals(CaptureMode.MANUAL_REVIEW, CaptureSettings.parse(json(mode = "\"manualReview\""))!!.mode)
    }

    @Test fun disabledAndEmptySourcesAreValid() {
        assertEquals(false, CaptureSettings.parse(json(enabled = "false"))!!.enabled)
        assertEquals(emptySet<SourceCategory>(), CaptureSettings.parse(json(sources = "[]"))!!.sources)
    }

    @Test fun anythingElseIsNullSoTheListenerDoesNothing() {
        val bad = listOf(
            null, "", "not json", "[]", "null",
            json(version = "0"), json(version = "1"), json(version = "3"), json(version = "\"2\""),
            json(apps = "null"), json(apps = "\"a.b\""), json(apps = """["a.b","a.b"]"""), json(apps = """[""]"""), json(apps = "[1]"),
            // schema 1 (no apps): migrated by Dart on its next start, ignored natively until then
            """{"schemaVersion":1,"enabled":true,"sources":["bank"],"mode":"hybrid","privacy":"local"}""",
            json(sources = """["crypto"]"""), json(sources = """["bank","bank"]"""), json(sources = """["Bank"]"""), json(sources = "\"bank\""),
            json(mode = "\"auto\""), json(mode = "\"Hybrid\""), json(mode = "1"),
            json(privacy = "\"cloud\""), json(privacy = "null"),
            json(enabled = "\"true\""), json(enabled = "1"),
            // schema 0 (no schemaVersion): migrated by Dart on its next start, ignored natively until then
            """{"enabled":true,"sources":["bank"],"mode":"hybrid"}""",
            """{"schemaVersion":1,"enabled":true,"sources":["bank"],"mode":"hybrid"}""",
            """{"schemaVersion":1,"enabled":true,"sources":["bank"],"mode":"hybrid","privacy":"local","extra":1}""",
        )
        for (b in bad) assertNull("should be rejected: $b", CaptureSettings.parse(b))
        assertNotNull(CaptureSettings.parse(json()))
    }
}
