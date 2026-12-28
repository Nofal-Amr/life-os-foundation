package app.lifeos;

import android.util.Base64;
import android.util.Log;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;

import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;

/**
 * A small WebSocket client for Supabase Realtime (Phoenix protocol), enough
 * to join one broadcast channel and hear its messages. Reconnects on its own
 * with a growing pause, and straight away when kicked (network came back).
 *
 * It says "connected" only once the relay has accepted the channel, and every
 * heartbeat must be answered: a phone that slept or changed networks can keep a
 * socket that looks open but carries nothing (see LinkRules).
 */
final class RealtimeSocket {
    interface Listener {
        /** A broadcast's payload "d" field (a sealed Life Connect message). */
        void onMessage(String sealed);

        void onConnected(boolean connected);

        /** A presence message ("presence_state" or "presence_diff") and its payload. */
        void onPresence(String event, JSONObject payload);
    }

    private static final int MAX_FRAME = 1 << 20;
    private static final long HEARTBEAT_MS = 25_000;

    private final String host;
    private final String anonKey;
    private final String topic;
    /** This phone's role, which is how the other phone sees it on the channel. */
    private final String presenceKey;
    private final Listener listener;
    private final SecureRandom random = new SecureRandom();
    private volatile boolean running;
    private volatile Socket socket;
    private volatile Thread thread;
    private int ref = 0;
    private String joinRef;
    private boolean joined;
    /** When the current attempt began, and when the relay last sent anything (nanoTime, in ms). */
    private volatile long attemptAt;
    private volatile long lastHeard;
    private volatile boolean up;
    /** Guards the heartbeat's waits: notified to probe now, and when something is heard. */
    private final Object beatLock = new Object();
    private boolean probe;

    RealtimeSocket(String url, String anonKey, String topic, String presenceKey, Listener listener) {
        this.host = url.replaceFirst("^https://", "").replaceAll("/.*$", "");
        this.anonKey = anonKey;
        this.topic = topic;
        this.presenceKey = presenceKey == null ? "" : presenceKey;
        this.listener = listener;
    }

    synchronized void start() {
        if (running) return;
        running = true;
        thread = new Thread(this::loop, "life-connect");
        thread.setDaemon(true);
        thread.start();
    }

    synchronized void stop() {
        running = false;
        closeQuietly();
        if (thread != null) thread.interrupt();
    }

    /** Drop the current connection so the loop reconnects now (e.g. another network took over). */
    void kick() {
        closeQuietly();
        Thread current = thread;
        if (current != null) current.interrupt();
    }

    /**
     * Something changed that may matter (screen on, network back): a connection
     * that's up has to answer a heartbeat now, and one that isn't is tried again
     * now, unless it only just started.
     */
    void check() {
        if (up) {
            synchronized (beatLock) {
                probe = true;
                beatLock.notifyAll();
            }
        } else if (LinkRules.restartAttempt(now() - attemptAt)) {
            kick();
        }
    }

    private static long now() {
        return System.nanoTime() / 1_000_000;
    }

    /**
     * Closes the current connection on its own thread: closing a TLS socket
     * writes to the network, which Android forbids on the main thread (the
     * service restarts on the main thread whenever a setting changes).
     */
    private void closeQuietly() {
        Socket current = socket;
        if (current == null) return;
        Thread closer = new Thread(() -> {
            try {
                current.close();
            } catch (IOException ignored) {
                // Already gone.
            }
        }, "life-connect-close");
        closer.setDaemon(true);
        closer.start();
    }

    private void loop() {
        long pause = LinkRules.FIRST_PAUSE_MS;
        while (running) {
            Thread heartbeat = null;
            long joinedAt = 0;
            attemptAt = now();
            joined = false;
            try {
                // Kept from the start, so stop() and kick() can end a slow attempt too.
                Socket plain = new Socket();
                socket = plain;
                if (!running) throw new IOException("stopped");
                plain.connect(new InetSocketAddress(host, 443), LinkRules.CONNECT_MS);
                SSLSocket ssl = (SSLSocket) ((SSLSocketFactory) SSLSocketFactory.getDefault())
                    .createSocket(plain, host, 443, true);
                socket = ssl;
                ssl.setSoTimeout(LinkRules.JOIN_MS);
                ssl.startHandshake();
                InputStream in = ssl.getInputStream();
                OutputStream out = ssl.getOutputStream();
                handshake(in, out);
                DataInputStream data = new DataInputStream(in);
                send(out, join());
                long giveUp = now() + LinkRules.JOIN_MS;
                while (running && !joined) {
                    readFrame(data, out);
                    if (!joined && now() > giveUp) throw new IOException("the relay didn't answer");
                }
                if (!running) break;
                joinedAt = now();
                ssl.setSoTimeout((int) (HEARTBEAT_MS * 3));
                // Be seen on the channel, so the other phone knows this one is online.
                send(out, track());
                up = true;
                listener.onConnected(true);
                heartbeat = startHeartbeat(ssl, out);
                while (running) readFrame(data, out);
            } catch (Exception e) {
                if (running) Log.i("LifeOS", "Life Connect reconnecting: " + e.getClass().getSimpleName());
            } finally {
                up = false;
                if (heartbeat != null) heartbeat.interrupt();
                closeQuietly();
                socket = null;
                message.reset();
                // Stopped on purpose: whoever stopped it knows, and a newer connection may be up.
                if (running) listener.onConnected(false);
            }
            if (!running) break;
            if (joinedAt > 0) pause = LinkRules.nextPause(pause, now() - joinedAt);
            try {
                Thread.sleep(pause);
            } catch (InterruptedException ignored) {
                // Kicked: reconnect now.
                pause = LinkRules.FIRST_PAUSE_MS;
                continue;
            }
            if (joinedAt == 0) pause = LinkRules.nextPause(pause, 0);
        }
    }

    private void handshake(InputStream in, OutputStream out) throws IOException {
        byte[] nonce = new byte[16];
        random.nextBytes(nonce);
        String key = Base64.encodeToString(nonce, Base64.NO_WRAP);
        String request = "GET /realtime/v1/websocket?apikey=" + anonKey + "&vsn=1.0.0 HTTP/1.1\r\n"
            + "Host: " + host + "\r\n"
            + "Upgrade: websocket\r\n"
            + "Connection: Upgrade\r\n"
            + "Sec-WebSocket-Key: " + key + "\r\n"
            + "Sec-WebSocket-Version: 13\r\n\r\n";
        out.write(request.getBytes(StandardCharsets.US_ASCII));
        out.flush();
        StringBuilder headers = new StringBuilder();
        int matched = 0;
        while (matched < 4) {
            int b = in.read();
            if (b < 0) throw new IOException("closed during handshake");
            headers.append((char) b);
            matched = (b == '\r' || b == '\n') ? matched + 1 : 0;
            if (headers.length() > 8192) throw new IOException("handshake too long");
        }
        if (!headers.toString().startsWith("HTTP/1.1 101")) throw new IOException("handshake refused");
    }

    private String join() throws Exception {
        joinRef = nextRef();
        JSONObject config = new JSONObject()
            .put("broadcast", new JSONObject().put("self", false).put("ack", false))
            .put("presence", new JSONObject().put("key", presenceKey).put("enabled", true))
            .put("private", false);
        return new JSONObject()
            .put("topic", "realtime:" + topic)
            .put("event", "phx_join")
            .put("payload", new JSONObject().put("config", config).put("access_token", anonKey))
            .put("ref", joinRef)
            .toString();
    }

    private synchronized String nextRef() {
        return String.valueOf(++ref);
    }

    /**
     * Presence carries only the role and what this app understands (v 2: a find
     * can name the phone it's for); everything else stays sealed in messages.
     */
    private String track() throws Exception {
        return new JSONObject()
            .put("topic", "realtime:" + topic)
            .put("event", "presence")
            .put("payload", new JSONObject()
                .put("type", "presence")
                .put("event", "track")
                .put("payload", new JSONObject().put("r", presenceKey).put("v", 2)))
            .put("ref", nextRef())
            .toString();
    }

    /** Sends a heartbeat now and then (or when asked to probe) and closes a connection that doesn't answer. */
    private Thread startHeartbeat(Socket mine, OutputStream out) {
        Thread beat = new Thread(() -> {
            try {
                while (true) {
                    synchronized (beatLock) {
                        long until = now() + HEARTBEAT_MS;
                        while (!probe && now() < until) beatLock.wait(Math.max(1, until - now()));
                        probe = false;
                    }
                    long sentAt = now();
                    send(out, new JSONObject()
                        .put("topic", "phoenix")
                        .put("event", "heartbeat")
                        .put("payload", new JSONObject())
                        .put("ref", nextRef())
                        .toString());
                    synchronized (beatLock) {
                        while (lastHeard < sentAt) {
                            if (LinkRules.dead(sentAt, lastHeard, now())) throw new IOException("no answer");
                            beatLock.wait(Math.max(1, sentAt + LinkRules.REPLY_MS - now()));
                        }
                    }
                }
            } catch (InterruptedException done) {
                // The connection already ended.
            } catch (Exception e) {
                // Nothing gets through any more: end it, and the loop connects again.
                try {
                    mine.close();
                } catch (IOException ignored) {
                    // Already gone.
                }
            }
        }, "life-connect-heartbeat");
        beat.setDaemon(true);
        beat.start();
        return beat;
    }

    /** A message's text so far; long ones come in several frames. */
    private final ByteArrayOutputStream message = new ByteArrayOutputStream();

    private void readFrame(DataInputStream in, OutputStream out) throws IOException {
        int b0 = in.readUnsignedByte();
        int b1 = in.readUnsignedByte();
        boolean fin = (b0 & 0x80) != 0;
        int opcode = b0 & 0x0F;
        long length = b1 & 0x7F;
        if (length == 126) length = in.readUnsignedShort();
        else if (length == 127) length = in.readLong();
        if (length < 0 || length > MAX_FRAME) throw new IOException("frame too large");
        byte[] mask = null;
        if ((b1 & 0x80) != 0) {
            mask = new byte[4];
            in.readFully(mask);
        }
        byte[] data = new byte[(int) length];
        in.readFully(data);
        synchronized (beatLock) {
            lastHeard = now();
            beatLock.notifyAll();
        }
        if (mask != null) for (int i = 0; i < data.length; i++) data[i] ^= mask[i % 4];

        switch (opcode) {
            case 0x0: // continuation
            case 0x1: // text
                message.write(data);
                if (message.size() > MAX_FRAME) throw new IOException("message too large");
                if (fin) {
                    handle(new String(message.toByteArray(), StandardCharsets.UTF_8));
                    message.reset();
                }
                break;
            case 0x8: // close
                throw new IOException("closed by server");
            case 0x9: // ping
                frame(out, 0xA, data);
                break;
            default: // pong, binary: ignore
                break;
        }
    }

    /** Throws when the relay says this phone's channel is refused or gone. */
    private void handle(String text) throws IOException {
        JSONObject message;
        try {
            message = new JSONObject(text);
        } catch (Exception e) {
            return;
        }
        if (!("realtime:" + topic).equals(message.optString("topic"))) return;
        String event = message.optString("event");
        JSONObject payload = message.optJSONObject("payload");
        switch (LinkRules.join(event, payload == null ? "" : payload.optString("status"),
            message.optString("ref"), joinRef, joined)) {
            case REFUSED: throw new IOException("channel refused");
            case JOINED: joined = true; return;
            default: break;
        }
        try {
            if ("presence_state".equals(event) || "presence_diff".equals(event)) {
                if (payload != null) listener.onPresence(event, payload);
                return;
            }
            if (!"broadcast".equals(event)) return;
            JSONObject inner = payload == null ? null : payload.optJSONObject("payload");
            String sealed = inner == null ? null : inner.optString("d", null);
            if (sealed != null) listener.onMessage(sealed);
        } catch (Exception ignored) {
            // Not a message for us.
        }
    }

    private void send(OutputStream out, String text) throws IOException {
        frame(out, 0x1, text.getBytes(StandardCharsets.UTF_8));
    }

    /** Client frames must be masked. */
    private synchronized void frame(OutputStream out, int opcode, byte[] data) throws IOException {
        ByteArrayOutputStream frame = new ByteArrayOutputStream();
        frame.write(0x80 | opcode);
        if (data.length < 126) {
            frame.write(0x80 | data.length);
        } else if (data.length < 65536) {
            frame.write(0x80 | 126);
            frame.write(data.length >> 8);
            frame.write(data.length & 0xFF);
        } else {
            frame.write(0x80 | 127);
            for (int i = 7; i >= 0; i--) frame.write((int) ((long) data.length >> (8 * i)) & 0xFF);
        }
        byte[] mask = new byte[4];
        random.nextBytes(mask);
        frame.write(mask);
        for (int i = 0; i < data.length; i++) frame.write(data[i] ^ mask[i % 4]);
        out.write(frame.toByteArray());
        out.flush();
    }
}
