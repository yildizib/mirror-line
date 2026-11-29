import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.cert.CertificateFactory;
import java.util.List;
import javax.net.ssl.SNIHostName;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLParameters;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.TrustManagerFactory;

/** Connect over the Compose network, but verify Caddy's localhost identity. */
public class TlsProbe {
    public static void main(String[] args) throws Exception {
        var store = KeyStore.getInstance(KeyStore.getDefaultType());
        store.load(null);
        try (var ca = Files.newInputStream(Path.of("/qa/root.crt"))) {
            store.setCertificateEntry("qa-ca", CertificateFactory.getInstance("X.509").generateCertificate(ca));
        }
        var managers = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        managers.init(store);
        var context = SSLContext.getInstance("TLS");
        context.init(null, managers.getTrustManagers(), null);
        try (var plain = new Socket()) {
            plain.connect(new InetSocketAddress("caddy", 443), 5000);
            try (var tls = (SSLSocket) context.getSocketFactory().createSocket(plain, "localhost", 443, true)) {
                tls.setSoTimeout(5000);
                SSLParameters parameters = tls.getSSLParameters();
                parameters.setEndpointIdentificationAlgorithm("HTTPS");
                parameters.setServerNames(List.of(new SNIHostName("localhost")));
                tls.setSSLParameters(parameters);
                tls.startHandshake();
                tls.setSoTimeout(45000);
                OutputStream out = tls.getOutputStream();
                out.write(("GET " + args[0] + " HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
                    .getBytes(StandardCharsets.US_ASCII));
                out.flush();
                var reader = new BufferedReader(new InputStreamReader(tls.getInputStream(), StandardCharsets.US_ASCII));
                String status = reader.readLine();
                if (status == null || !status.matches("HTTP/1\\.[01] " + args[1] + "(?: .*)?")) {
                    throw new IllegalStateException("Unexpected HTTP status: " + status);
                }
                System.out.println(args[0] + ": " + args[1]);
            }
        }
    }
}
