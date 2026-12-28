package app.lifeos;

/** Life Connect only says "connected" when it can hear, and notices when it can't any more. */
public class LinkRulesTest {
    private static void check(boolean condition, String what) {
        if (!condition) throw new AssertionError(what);
    }

    public static void main(String[] args) {
        check(LinkRules.join("phx_reply", "ok", "1", "1", false) == LinkRules.Join.JOINED, "the relay said ok");
        check(LinkRules.join("phx_reply", "error", "1", "1", false) == LinkRules.Join.REFUSED, "join refused");
        check(LinkRules.join("phx_reply", "ok", "9", "1", false) == LinkRules.Join.WAIT, "an answer to something else");
        check(LinkRules.join("presence_state", "", "", "1", false) == LinkRules.Join.WAIT, "not joined yet");
        check(LinkRules.join("phx_reply", "ok", "9", "1", true) == LinkRules.Join.IGNORE, "a later answer");
        check(LinkRules.join("phx_error", "", "", "1", true) == LinkRules.Join.REFUSED, "channel crashed while open");
        check(LinkRules.join("phx_close", "", "", "1", true) == LinkRules.Join.REFUSED, "channel closed while open");

        check(LinkRules.nextPause(2_000, 0) == 4_000, "longer after a failure");
        check(LinkRules.nextPause(15_000, 0) == 15_000, "never longer than the maximum");
        check(LinkRules.nextPause(15_000, 60_000) == 2_000, "starts over after a steady connection");
        check(LinkRules.nextPause(2_000, 1_000) == 4_000, "joining and dropping at once isn't steady");

        check(!LinkRules.dead(100, 50, 5_000), "still time to answer");
        check(LinkRules.dead(100, 50, 10_100), "no answer: dead");
        check(!LinkRules.dead(100, 101, 60_000), "answered");

        check(!LinkRules.restartAttempt(1_000), "a fresh attempt is left alone");
        check(LinkRules.restartAttempt(6_000), "an old one starts over");
        System.out.println("LinkRules: all passed");
    }
}
