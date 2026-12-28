package app.lifeos;

/**
 * When Life Connect's connection may be called connected, and when it must be
 * dropped and made again. Kept free of Android so it can be tested.
 */
final class LinkRules {
    enum Join { WAIT, JOINED, REFUSED, IGNORE }

    /** Giving up on reaching the relay, and on its answer to joining. */
    static final int CONNECT_MS = 12_000;
    static final int JOIN_MS = 15_000;
    /** How long the relay has to answer a heartbeat before the connection counts as dead. */
    static final long REPLY_MS = 10_000;
    /** A new attempt this young is left alone when something asks for a reconnect. */
    static final long YOUNG_MS = 5_000;
    static final long FIRST_PAUSE_MS = 2_000;
    static final long MAX_PAUSE_MS = 15_000;
    /** A connection has to last this long before the pause between attempts starts over. */
    static final long STEADY_MS = 30_000;

    private LinkRules() {}

    /**
     * What a message on this phone's channel means for the connection. Only the
     * relay's "ok" to our join makes it connected. An error or a close can
     * also come later, while the socket itself stays open: from then on
     * nothing would arrive any more, so it counts as refused too.
     */
    static Join join(String event, String status, String ref, String joinRef, boolean joined) {
        if ("phx_error".equals(event) || "phx_close".equals(event)) return Join.REFUSED;
        if (!"phx_reply".equals(event)) return joined ? Join.IGNORE : Join.WAIT;
        if (joinRef == null || !joinRef.equals(ref)) return joined ? Join.IGNORE : Join.WAIT;
        return "ok".equals(status) ? Join.JOINED : Join.REFUSED;
    }

    /** The pause before the next attempt, after one whose connection lasted this long. */
    static long nextPause(long pause, long lastedMs) {
        if (lastedMs >= STEADY_MS) return FIRST_PAUSE_MS;
        return Math.min(Math.max(pause, FIRST_PAUSE_MS) * 2, MAX_PAUSE_MS);
    }

    /** Whether a heartbeat sent at sentAt has gone unanswered for too long. */
    static boolean dead(long sentAt, long lastHeard, long now) {
        return lastHeard < sentAt && now - sentAt >= REPLY_MS;
    }

    /** Whether to start over when the network or the screen comes back, while not connected. */
    static boolean restartAttempt(long attemptAgeMs) {
        return attemptAgeMs >= YOUNG_MS;
    }
}
