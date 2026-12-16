/*
 * Test-only stand-in for the FCM HTTP v1 send endpoint in the local QA stack.
 *
 * It is not a Google endpoint. It holds no credential, accepts any non-empty
 * bearer value, stores tokens only as SHA-256 prefixes in request records, and
 * is published on 127.0.0.1 or the Compose network only. Java 21, JDK HTTP
 * server only: run as `java /fake-fcm/FakeFcm.java`.
 *
 * Send port 8080: POST /v1/projects/{project}/messages:send.
 * Control port 8081: GET /_health, POST and DELETE /_control, GET and DELETE /_requests.
 */
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpHandler;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.math.BigDecimal;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

public final class FakeFcm {
    private static final int SEND_PORT = 8080;
    private static final int CONTROL_PORT = 8081;
    private static final int WORKERS = 8;
    private static final int MAX_BODY_BYTES = 8 * 1024;
    private static final int MAX_CONTROL_BYTES = 4 * 1024;
    private static final int MAX_RECORDS = 200;
    private static final int MAX_TOKEN_RULES = 100;
    private static final int MAX_COUNT = 100;
    private static final int TOKEN_HASH_CHARS = 12;
    private static final int MAX_JSON_DEPTH = 16;
    private static final long TIMEOUT_MILLIS = 5_000;
    private static final String SEND_TEMPLATE = "/v1/projects/{project}/messages:send";
    private static final int MAX_RECORDED_EXTRA_FIELDS = 8;
    private static final Set<String> RECORDED_METHODS = Set.of("GET", "POST", "PUT", "DELETE", "HEAD");
    /** Key names recorded in clear; any other key is recorded as a hash, because it may carry a token. */
    private static final Set<String> KNOWN_KEYS = Set.of(
        "message", "token", "data", "wake", "notification", "android", "apns", "webpush", "fcm_options",
        "topic", "condition", "title", "body", "category", "priority", "collapse_key", "ttl");
    private static final Pattern SEND_PATH =
        Pattern.compile("/v1/projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/messages:send");
    private static final Pattern BEARER = Pattern.compile("Bearer [A-Za-z0-9._~+/=-]{1,4096}");
    private static final Pattern TOKEN = Pattern.compile("[A-Za-z0-9_:-]{1,4096}");
    private static final String FCM_ERROR_TYPE = "type.googleapis.com/google.firebase.fcm.v1.FcmError";

    private final Ledger ledger = new Ledger();

    public static void main(String[] args) throws IOException, InterruptedException {
        ExecutorService workers = Executors.newFixedThreadPool(WORKERS);
        FakeFcm fake = new FakeFcm();
        HttpServer send = listen(SEND_PORT, workers, fake::handleSend);
        HttpServer control = listen(CONTROL_PORT, workers, fake::handleControl);
        Runtime.getRuntime().addShutdownHook(new Thread(() -> stop(workers, send, control)));
        new CountDownLatch(1).await();
    }

    private static HttpServer listen(int port, ExecutorService workers, HttpHandler handler) throws IOException {
        HttpServer server = HttpServer.create(new InetSocketAddress(port), 0);
        server.setExecutor(workers);
        server.createContext("/", guard(handler));
        server.start();
        return server;
    }

    private static HttpHandler guard(HttpHandler handler) {
        return exchange -> {
            try {
                handler.handle(exchange);
            } catch (RuntimeException failure) {
                // Log the type only: messages can echo request content.
                System.err.println("internal error: " + failure.getClass().getName());
                exchange.sendResponseHeaders(500, -1);
                exchange.close();
            }
        };
    }

    private static void stop(ExecutorService workers, HttpServer... servers) {
        for (HttpServer server : servers) {
            server.stop(0);
        }
        workers.shutdownNow();
    }

    private void handleSend(HttpExchange exchange) throws IOException {
        try (exchange) {
            Attempt attempt = new Attempt(
                exchange.getRequestMethod(),
                exchange.getRequestURI().getPath(),
                bearerValid(exchange));
            Reply reply = answerSend(exchange, attempt);
            ledger.append(attempt, reply.status());
            reply.writeTo(exchange);
        }
    }

    private Reply answerSend(HttpExchange exchange, Attempt attempt) throws IOException {
        if (!"POST".equals(attempt.method)) {
            return reject(attempt, "rejected-method", 405, "METHOD_NOT_ALLOWED", Map.of("Allow", "POST"));
        }
        if (!SEND_PATH.matcher(attempt.path).matches()) {
            return reject(attempt, "rejected-path", 404, "NOT_FOUND", Map.of());
        }
        if (!attempt.bearerValid) {
            return reject(attempt, "rejected-bearer", 401, "UNAUTHENTICATED", Map.of());
        }
        byte[] body = readBounded(exchange, MAX_BODY_BYTES);
        if (body == null) {
            return reject(attempt, "rejected-size", 413, "PAYLOAD_TOO_LARGE", Map.of());
        }
        attempt.bytes = body.length;
        try {
            attempt.tokenHash = hashToken(WakeBody.tokenOf(body));
        } catch (WakeBody.Rejected rejected) {
            attempt.extraFields = rejected.extraFields();
            return reject(attempt, rejected.verdict(), 400, "INVALID_ARGUMENT", Map.of());
        }
        return simulate(attempt);
    }

    private Reply simulate(Attempt attempt) {
        return switch (ledger.takeBehavior(attempt.tokenHash)) {
            case OK -> accepted(attempt);
            case UNREGISTERED -> simulated(attempt, "simulated-unregistered", 404,
                "NOT_FOUND", "Requested entity was not found.", "UNREGISTERED", Map.of());
            case QUOTA -> simulated(attempt, "simulated-429", 429,
                "RESOURCE_EXHAUSTED", "Quota exceeded.", "QUOTA_EXCEEDED", Map.of("Retry-After", "1"));
            case UNAVAILABLE -> simulated(attempt, "simulated-503", 503,
                "UNAVAILABLE", "The service is currently unavailable.", "UNAVAILABLE", Map.of());
            case TIMEOUT -> {
                attempt.verdict = "simulated-timeout";
                yield new Reply(null, "", Map.of(), TIMEOUT_MILLIS);
            }
        };
    }

    private static Reply accepted(Attempt attempt) {
        attempt.verdict = "accepted";
        String messages = attempt.path.substring("/v1/".length(), attempt.path.length() - ":send".length());
        String name = messages + "/" + UUID.randomUUID();
        return new Reply(200, "{\"name\":" + Json.escape(name) + "}", Map.of(), 0);
    }

    private static Reply simulated(Attempt attempt, String verdict, int code, String status, String message,
                                   String errorCode, Map<String, String> headers) {
        attempt.verdict = verdict;
        String body = "{\"error\":{\"code\":" + code + ",\"message\":\"" + message + "\",\"status\":\"" + status
            + "\",\"details\":[{\"@type\":\"" + FCM_ERROR_TYPE + "\",\"errorCode\":\"" + errorCode + "\"}]}}";
        return new Reply(code, body, headers, 0);
    }

    private static Reply reject(Attempt attempt, String verdict, int code, String status, Map<String, String> headers) {
        attempt.verdict = verdict;
        return new Reply(code, errorBody(code, status, "Invalid wake request."), headers, 0);
    }

    private void handleControl(HttpExchange exchange) throws IOException {
        try (exchange) {
            Reply reply = route(exchange);
            reply.writeTo(exchange);
        }
    }

    private Reply route(HttpExchange exchange) throws IOException {
        String path = exchange.getRequestURI().getPath();
        return switch (exchange.getRequestMethod() + " " + path) {
            case "GET /_health" -> new Reply(200, "{\"status\":\"UP\"}", Map.of(), 0);
            case "GET /_requests" -> new Reply(200, ledger.snapshot(), Map.of(), 0);
            case "DELETE /_requests" -> {
                ledger.clearRecords();
                yield new Reply(204, "", Map.of(), 0);
            }
            case "DELETE /_control" -> {
                ledger.clearRules();
                yield new Reply(204, "", Map.of(), 0);
            }
            case "POST /_control" -> setRule(exchange);
            default -> unknownControlRoute(path);
        };
    }

    private Reply setRule(HttpExchange exchange) throws IOException {
        byte[] body = readBounded(exchange, MAX_CONTROL_BYTES);
        if (body == null) {
            return new Reply(413, errorBody(413, "PAYLOAD_TOO_LARGE", "Control request is too large."), Map.of(), 0);
        }
        ControlRule rule;
        try {
            rule = ControlRule.parse(body);
        } catch (IllegalArgumentException invalid) {
            return new Reply(400, errorBody(400, "INVALID_ARGUMENT", "Invalid control request."), Map.of(), 0);
        }
        if (!ledger.setRule(rule)) {
            return new Reply(409, errorBody(409, "ABORTED", "Too many token rules; reset them first."), Map.of(), 0);
        }
        String scope = rule.tokenHash() == null ? "global" : "token";
        return new Reply(200, "{\"scope\":\"" + scope + "\",\"behavior\":\"" + rule.behavior().wire
            + "\",\"count\":" + rule.count() + "}", Map.of(), 0);
    }

    private static Reply unknownControlRoute(String path) {
        return switch (path) {
            case "/_health" -> methodNotAllowed("GET");
            case "/_requests" -> methodNotAllowed("GET, DELETE");
            case "/_control" -> methodNotAllowed("POST, DELETE");
            default -> new Reply(404, errorBody(404, "NOT_FOUND", "Unknown control path."), Map.of(), 0);
        };
    }

    private static Reply methodNotAllowed(String allow) {
        return new Reply(405, errorBody(405, "METHOD_NOT_ALLOWED", "Method not allowed."), Map.of("Allow", allow), 0);
    }

    private static String errorBody(int code, String status, String message) {
        return "{\"error\":{\"code\":" + code + ",\"message\":\"" + message + "\",\"status\":\"" + status + "\"}}";
    }

    private static boolean bearerValid(HttpExchange exchange) {
        String authorization = exchange.getRequestHeaders().getFirst("Authorization");
        return authorization != null && BEARER.matcher(authorization).matches();
    }

    private static byte[] readBounded(HttpExchange exchange, int limit) throws IOException {
        byte[] bytes = exchange.getRequestBody().readNBytes(limit + 1);
        return bytes.length > limit ? null : bytes;
    }

    private static String hashToken(String token) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException missing) {
            throw new IllegalStateException("SHA-256 is required by every Java runtime", missing);
        }
    }

    private static void pause(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
        }
    }

    /** Behaviors that a control call can select; the wire names match the control contract. */
    private enum Behavior {
        OK("ok"), UNREGISTERED("unregistered"), QUOTA("429"), UNAVAILABLE("503"), TIMEOUT("timeout");

        final String wire;

        Behavior(String wire) {
            this.wire = wire;
        }

        static Behavior named(String wire) {
            for (Behavior behavior : values()) {
                if (behavior.wire.equals(wire)) {
                    return behavior;
                }
            }
            throw new IllegalArgumentException("unknown behavior");
        }
    }

    /** The only fields of a wake body; anything else is recorded and rejected. */
    private static final class WakeBody {
        static String tokenOf(byte[] body) throws Rejected {
            Map<?, ?> top = objectOf(parseOrReject(body));
            Map<?, ?> message = objectOf(top.get("message"));
            Map<?, ?> data = objectOf(message.get("data"));
            List<String> extra = new ArrayList<>();
            collectExtra(top, Set.of("message"), "", extra);
            collectExtra(message, Set.of("token", "data"), "message.", extra);
            collectExtra(data, Set.of("wake"), "message.data.", extra);
            if (!extra.isEmpty()) {
                throw new Rejected("rejected-extra-field", extra);
            }
            if (!(message.get("token") instanceof String token) || !TOKEN.matcher(token).matches()) {
                throw new Rejected("rejected-shape", List.of());
            }
            if (!"1".equals(data.get("wake"))) {
                throw new Rejected("rejected-shape", List.of());
            }
            return token;
        }

        private static Object parseOrReject(byte[] body) throws Rejected {
            try {
                return Json.parse(body);
            } catch (IllegalArgumentException malformed) {
                throw new Rejected("rejected-json", List.of());
            }
        }

        private static Map<?, ?> objectOf(Object value) throws Rejected {
            if (value instanceof Map<?, ?> map) {
                return map;
            }
            throw new Rejected("rejected-shape", List.of());
        }

        private static void collectExtra(Map<?, ?> fields, Set<String> allowed, String prefix, List<String> out) {
            for (Object key : fields.keySet()) {
                if (!allowed.contains(key)) {
                    out.add(prefix + displayKey(String.valueOf(key)));
                }
            }
        }

        /** Known FCM field names stay readable; any other name is hashed, since a token may be used as a key. */
        private static String displayKey(String key) {
            return KNOWN_KEYS.contains(key) ? key : "unknown#" + hashToken(key).substring(0, TOKEN_HASH_CHARS);
        }

        /** A rejected body: the verdict for the record, and the unexpected key paths (never their values). */
        static final class Rejected extends Exception {
            private static final long serialVersionUID = 1L;

            private final String verdict;
            private final transient List<String> extraFields;

            Rejected(String verdict, List<String> extraFields) {
                super(verdict);
                this.verdict = verdict;
                this.extraFields = extraFields;
            }

            String verdict() {
                return verdict;
            }

            List<String> extraFields() {
                return extraFields;
            }
        }
    }

    /** A validated control request. The token is kept only as its full SHA-256 hex for matching. */
    private record ControlRule(Behavior behavior, String tokenHash, int count) {
        static ControlRule parse(byte[] body) {
            if (!(Json.parse(body) instanceof Map<?, ?> fields)) {
                throw new IllegalArgumentException("control body must be an object");
            }
            for (Object key : fields.keySet()) {
                if (!Set.of("behavior", "count", "token").contains(key)) {
                    throw new IllegalArgumentException("unknown control field");
                }
            }
            Behavior behavior = Behavior.named(stringField(fields.get("behavior")));
            return new ControlRule(behavior, tokenField(fields), countField(fields.get("count")));
        }

        private static String tokenField(Map<?, ?> fields) {
            if (!fields.containsKey("token")) {
                return null;
            }
            String token = stringField(fields.get("token"));
            if (!TOKEN.matcher(token).matches()) {
                throw new IllegalArgumentException("invalid token");
            }
            return hashToken(token);
        }

        private static String stringField(Object value) {
            if (value instanceof String text) {
                return text;
            }
            throw new IllegalArgumentException("expected a string");
        }

        private static int countField(Object value) {
            if (value == null) {
                return 1;
            }
            if (value instanceof BigDecimal number
                && number.stripTrailingZeros().scale() <= 0
                && number.compareTo(BigDecimal.ONE) >= 0
                && number.compareTo(BigDecimal.valueOf(MAX_COUNT)) <= 0) {
                return number.intValue();
            }
            throw new IllegalArgumentException("count must be an integer from 1 to " + MAX_COUNT);
        }
    }

    /** One request, its verdict and the token hash, rendered as a record without any secret. */
    private static final class Attempt {
        final String method;
        final String path;
        final boolean bearerValid;
        String tokenHash;
        int bytes;
        String verdict = "unset";
        List<String> extraFields = List.of();

        Attempt(String method, String path, boolean bearerValid) {
            this.method = method;
            this.path = path;
            this.bearerValid = bearerValid;
        }

        /** Only labels from fixed sets are kept for method and path; at most eight extra keys are listed. */
        String render(long seq, Integer status) {
            String shortHash = tokenHash == null
                ? "null"
                : Json.escape("sha256:" + tokenHash.substring(0, TOKEN_HASH_CHARS));
            List<String> listed = extraFields.subList(0, Math.min(extraFields.size(), MAX_RECORDED_EXTRA_FIELDS));
            return "{\"seq\":" + seq + ",\"at\":\"" + Instant.now()
                + "\",\"method\":" + Json.escape(methodLabel(method))
                + ",\"path\":" + Json.escape(pathLabel(path)) + ",\"bearerOk\":" + bearerValid
                + ",\"tokenHash\":" + shortHash
                + ",\"bytes\":" + bytes + ",\"verdict\":" + Json.escape(verdict)
                + ",\"extraFieldCount\":" + extraFields.size()
                + ",\"extraFields\":" + Json.stringArray(listed)
                + ",\"status\":" + (status == null ? "null" : status) + "}";
        }

        private static String methodLabel(String method) {
            return RECORDED_METHODS.contains(method) ? method : "other";
        }

        private static String pathLabel(String path) {
            return SEND_PATH.matcher(path).matches() ? SEND_TEMPLATE : "other";
        }
    }

    /** Records and simulated behaviors. Every method is synchronized; the state is small and bounded. */
    private static final class Ledger {
        private final ArrayDeque<String> entries = new ArrayDeque<>();
        private final Map<String, Rule> tokenRules = new LinkedHashMap<>();
        private Rule globalRule;
        private long sequence;
        private long dropped;

        synchronized void append(Attempt attempt, Integer status) {
            long seq = ++sequence;
            if (entries.size() == MAX_RECORDS) {
                entries.removeFirst();
                dropped++;
            }
            entries.addLast(attempt.render(seq, status));
            System.err.println("seq=" + seq + " verdict=" + attempt.verdict + " status=" + status);
        }

        synchronized String snapshot() {
            return "{\"dropped\":" + dropped + ",\"requests\":[" + String.join(",", entries) + "]}";
        }

        synchronized void clearRecords() {
            entries.clear();
            dropped = 0;
        }

        synchronized void clearRules() {
            tokenRules.clear();
            globalRule = null;
        }

        synchronized boolean setRule(ControlRule rule) {
            Rule value = rule.behavior() == Behavior.OK ? null : new Rule(rule.behavior(), rule.count());
            if (rule.tokenHash() == null) {
                globalRule = value;
                return true;
            }
            if (value == null) {
                tokenRules.remove(rule.tokenHash());
                return true;
            }
            if (!tokenRules.containsKey(rule.tokenHash()) && tokenRules.size() >= MAX_TOKEN_RULES) {
                return false;
            }
            tokenRules.put(rule.tokenHash(), value);
            return true;
        }

        /** A token rule wins over the global rule; each valid request consumes one count. */
        synchronized Behavior takeBehavior(String tokenHash) {
            Rule rule = tokenHash == null ? null : tokenRules.get(tokenHash);
            if (rule != null) {
                if (--rule.remaining == 0) {
                    tokenRules.remove(tokenHash);
                }
                return rule.behavior;
            }
            if (globalRule == null) {
                return Behavior.OK;
            }
            Behavior behavior = globalRule.behavior;
            if (--globalRule.remaining == 0) {
                globalRule = null;
            }
            return behavior;
        }

        private static final class Rule {
            final Behavior behavior;
            int remaining;

            Rule(Behavior behavior, int remaining) {
                this.behavior = behavior;
                this.remaining = remaining;
            }
        }
    }

    /** A response. A null status is a caller that gave up: nothing is recorded as a status and the reply waits. */
    private record Reply(Integer status, String body, Map<String, String> headers, long delayMillis) {
        void writeTo(HttpExchange exchange) throws IOException {
            if (delayMillis == 0) {
                send(exchange, status == null ? 504 : status);
                return;
            }
            pause(delayMillis);
            try {
                send(exchange, 504);
            } catch (IOException gaveUp) {
                // The caller already timed out; there is nobody left to answer.
            }
        }

        private void send(HttpExchange exchange, int code) throws IOException {
            headers.forEach((name, value) -> exchange.getResponseHeaders().set(name, value));
            if (body.isEmpty()) {
                exchange.sendResponseHeaders(code, -1);
                return;
            }
            byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type", "application/json");
            exchange.sendResponseHeaders(code, bytes.length);
            try (OutputStream out = exchange.getResponseBody()) {
                out.write(bytes);
            }
        }
    }

    /** Minimal strict JSON reader: depth-bounded, rejects duplicate keys and trailing text. */
    private static final class Json {
        static final Object NULL = new Object();

        private final String text;
        private int position;

        private Json(String text) {
            this.text = text;
        }

        static Object parse(byte[] bytes) {
            Json parser = new Json(new String(bytes, StandardCharsets.UTF_8));
            Object value = parser.value(0);
            parser.skipWhitespace();
            if (parser.position != parser.text.length()) {
                throw invalid();
            }
            return value;
        }

        static String escape(String value) {
            StringBuilder out = new StringBuilder(value.length() + 2).append('"');
            for (char c : value.toCharArray()) {
                if (c == '"' || c == '\\') {
                    out.append('\\').append(c);
                } else if (c < 0x20) {
                    out.append(String.format("\\u%04x", (int) c));
                } else {
                    out.append(c);
                }
            }
            return out.append('"').toString();
        }

        static String stringArray(List<String> values) {
            List<String> quoted = new ArrayList<>();
            for (String value : values) {
                quoted.add(escape(value));
            }
            return "[" + String.join(",", quoted) + "]";
        }

        private Object value(int depth) {
            if (depth > MAX_JSON_DEPTH) {
                throw invalid();
            }
            skipWhitespace();
            return switch (peek()) {
                case '{' -> object(depth);
                case '[' -> array(depth);
                case '"' -> string();
                case 't' -> literal("true", Boolean.TRUE);
                case 'f' -> literal("false", Boolean.FALSE);
                case 'n' -> literal("null", NULL);
                default -> number();
            };
        }

        private Map<String, Object> object(int depth) {
            Map<String, Object> fields = new LinkedHashMap<>();
            position++;
            skipWhitespace();
            if (peek() == '}') {
                position++;
                return fields;
            }
            while (true) {
                skipWhitespace();
                if (peek() != '"') {
                    throw invalid();
                }
                String key = string();
                skipWhitespace();
                expect(':');
                if (fields.put(key, value(depth + 1)) != null) {
                    throw invalid();
                }
                skipWhitespace();
                if (peek() == '}') {
                    position++;
                    return fields;
                }
                expect(',');
            }
        }

        private List<Object> array(int depth) {
            List<Object> items = new ArrayList<>();
            position++;
            skipWhitespace();
            if (peek() == ']') {
                position++;
                return items;
            }
            while (true) {
                items.add(value(depth + 1));
                skipWhitespace();
                if (peek() == ']') {
                    position++;
                    return items;
                }
                expect(',');
            }
        }

        private String string() {
            expect('"');
            StringBuilder out = new StringBuilder();
            while (true) {
                char c = next();
                if (c == '"') {
                    return out.toString();
                }
                if (c < 0x20) {
                    throw invalid();
                }
                out.append(c == '\\' ? escaped() : c);
            }
        }

        private char escaped() {
            return switch (next()) {
                case '"' -> '"';
                case '\\' -> '\\';
                case '/' -> '/';
                case 'b' -> '\b';
                case 'f' -> '\f';
                case 'n' -> '\n';
                case 'r' -> '\r';
                case 't' -> '\t';
                case 'u' -> unicode();
                default -> throw invalid();
            };
        }

        private char unicode() {
            if (position + 4 > text.length()) {
                throw invalid();
            }
            try {
                char value = (char) Integer.parseInt(text.substring(position, position + 4), 16);
                position += 4;
                return value;
            } catch (NumberFormatException notHex) {
                throw invalid();
            }
        }

        private BigDecimal number() {
            var matcher = NUMBER.matcher(text).region(position, text.length());
            if (!matcher.lookingAt()) {
                throw invalid();
            }
            position = matcher.end();
            return new BigDecimal(matcher.group());
        }

        private Object literal(String word, Object value) {
            if (!text.startsWith(word, position)) {
                throw invalid();
            }
            position += word.length();
            return value;
        }

        private void expect(char expected) {
            if (next() != expected) {
                throw invalid();
            }
        }

        private char peek() {
            if (position >= text.length()) {
                throw invalid();
            }
            return text.charAt(position);
        }

        private char next() {
            char c = peek();
            position++;
            return c;
        }

        private void skipWhitespace() {
            while (position < text.length() && " \t\r\n".indexOf(text.charAt(position)) >= 0) {
                position++;
            }
        }

        private static final Pattern NUMBER = Pattern.compile("-?(0|[1-9][0-9]*)(\\.[0-9]+)?([eE][+-]?[0-9]+)?");

        private static IllegalArgumentException invalid() {
            return new IllegalArgumentException("invalid JSON");
        }
    }
}
