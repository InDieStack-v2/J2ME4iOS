package org.taho.test;

/**
 * Test-only (TAHO_TEST_HOOKS builds, never shipped): blocks the calling thread inside native code that never checks
 * any JVM flag, so the thread cannot be stopped and the game's end leaves a zombie (spec 051, FR-010, quickstart 8).
 */
public final class Hang {
    private Hang() {}

    public static native void forever();
}
