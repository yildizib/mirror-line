package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.AfterAll
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.test.context.DynamicPropertyRegistry
import org.springframework.test.context.DynamicPropertySource
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import org.testcontainers.postgresql.PostgreSQLContainer
import java.security.KeyPair
import java.sql.DriverManager
import java.time.Duration
import java.util.Base64
import java.util.concurrent.CompletableFuture

// A Source may be linked to only one Main at a time.
@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    useMainMethod = SpringBootTest.UseMainMethod.ALWAYS,
    classes = [MirrorLineServer::class, MirrorLineServerTest.ClockConfiguration::class],
)
@Testcontainers
class SingleMainServerTest {
    @LocalServerPort
    private var port: Int = 0

    @Autowired
    private lateinit var database: JdbcTemplate

    @Autowired
    private lateinit var clock: MirrorLineServerTest.TestClock

    @Autowired
    private lateinit var outbox: VerificationMailPoller

    @Autowired
    private lateinit var transfers: PrimaryTransferTransactions

    @Autowired
    private lateinit var progress: PairingProgress

    private lateinit var fixture: PairingEligibilityFixture

    @BeforeEach
    fun freshRateWindowAndFixture() {
        clock.advance(Duration.ofMinutes(1))
        fixture = PairingEligibilityFixture(port, database, outbox, smtp, transfers, progress, clock)
    }

    @Test
    fun `a linked Source cannot be approved by another Main until it removes its link`() {
        val source = fixture.newSourceKey()
        val (firstToken, _) = fixture.mainSession("single-first")
        val linked = fixture.link(firstToken, fixture.newPrimaryKey(), source)
        val (secondToken, _) = fixture.mainSession("single-second")
        val second = fixture.newPrimaryKey()
        val refused = fixture.pendingLink(secondToken, second, source)
        assertThat(fixture.approve(secondToken, second, refused)).isEqualTo(400)
        assertThat(fixture.reading(firstToken).sourceCount).isEqualTo(1)
        assertThat(fixture.reading(secondToken).sourceCount).isZero()
        assertThat(fixture.removeAsSource(linked, 1)).isEqualTo(204)
        assertThat(fixture.approve(secondToken, second, refused)).isEqualTo(204)
        assertThat(fixture.reading(secondToken).sourceCount).isEqualTo(1)
    }

    @Test
    fun `a suspended link still keeps its Source from another Main`() {
        val source = fixture.newSourceKey()
        val (firstToken, _) = fixture.mainSession("single-suspended")
        val first = fixture.newPrimaryKey()
        val linked = fixture.link(firstToken, first, source)
        assertThat(fixture.suspend(firstToken, first, linked, 1)).isEqualTo(204)
        val (secondToken, _) = fixture.mainSession("single-suspended-other")
        val second = fixture.newPrimaryKey()
        val pending = fixture.pendingLink(secondToken, second, source)
        assertThat(fixture.approve(secondToken, second, pending)).isEqualTo(400)
    }

    @Test
    fun `the same Main cannot link a Source twice`() {
        val source = fixture.newSourceKey()
        val (token, _) = fixture.mainSession("single-same")
        val primary = fixture.newPrimaryKey()
        fixture.link(token, primary, source)
        assertThat(fixture.approve(token, primary, fixture.pendingLink(token, primary, source))).isEqualTo(400)
        assertThat(fixture.reading(token).sourceCount).isEqualTo(1)
    }

    @Test
    fun `an expired link does not keep its Source from a new Main`() {
        val source = fixture.newSourceKey()
        val (firstToken, _) = fixture.mainSession("single-expired")
        fixture.link(firstToken, fixture.newPrimaryKey(), source)
        clock.advance(Duration.ofMinutes(31))
        val (secondToken, _) = fixture.mainSession("single-expired-other")
        val second = fixture.newPrimaryKey()
        val pending = fixture.pendingLink(secondToken, second, source)
        assertThat(fixture.approve(secondToken, second, pending)).isEqualTo(204)
    }

    @Test
    fun `a link retired by account recovery does not keep its Source from a new Main`() {
        val source = fixture.newSourceKey()
        val (firstToken, _) = fixture.mainSession("single-recovered")
        fixture.link(firstToken, fixture.newPrimaryKey(), source)
        fixture.bumpAuthorityGeneration("single-recovered")
        val (secondToken, _) = fixture.mainSession("single-recovered-other")
        val second = fixture.newPrimaryKey()
        val pending = fixture.pendingLink(secondToken, second, source)
        assertThat(fixture.approve(secondToken, second, pending)).isEqualTo(204)
    }

    // Holds the Source lock until both approvals wait for it, so the two transactions always overlap.
    @Test
    fun `two Mains approving one Source together leave exactly one link`() {
        val source = fixture.newSourceKey()
        val approvals =
            listOf("single-race-a", "single-race-b").map { alias ->
                val (token, _) = fixture.mainSession(alias)
                val primary = fixture.newPrimaryKey()
                val pending = fixture.pendingLink(token, primary, source)
                Triple(token, pending, fixture.approvalBody(primary, pending))
            }
        val submissions =
            whileSourceIsLocked(source) {
                approvals
                    .map { (token, pending, body) ->
                        CompletableFuture.supplyAsync { fixture.submitApproval(token, pending, body) }
                    }.also { awaitLockWaiters(it.size) }
            }
        assertThat(submissions.map { it.join() }).containsExactlyInAnyOrder(204, 400)
        assertThat(approvals.sumOf { (token, _, _) -> fixture.reading(token).sourceCount }).isEqualTo(1)
    }

    private fun <T> whileSourceIsLocked(
        source: KeyPair,
        action: () -> T,
    ): T =
        DriverManager.getConnection(postgres.jdbcUrl, postgres.username, postgres.password).use { connection ->
            connection.autoCommit = false
            connection.prepareStatement("SELECT pg_advisory_xact_lock(hashtextextended(?, 0))").use { lock ->
                lock.setString(1, Base64.getUrlEncoder().withoutPadding().encodeToString(source.public.encoded))
                lock.execute()
            }
            action().also { connection.commit() }
        }

    private fun awaitLockWaiters(expected: Int) {
        val waiting = "SELECT count(*) FROM pg_locks WHERE locktype = 'advisory' AND NOT granted"
        val deadline = System.nanoTime() + Duration.ofSeconds(LOCK_WAIT_SECONDS).toNanos()
        while (database.queryForObject(waiting, Int::class.java) != expected) {
            check(System.nanoTime() < deadline) { "the approvals did not wait for the Source lock" }
            Thread.sleep(LOCK_POLL_MILLIS)
        }
    }

    companion object {
        private const val LOCK_WAIT_SECONDS = 10L
        private const val LOCK_POLL_MILLIS = 20L

        @Container
        @JvmStatic
        val postgres = PostgreSQLContainer("postgres:17-alpine")
        private val smtp = GreenMail(ServerSetup(0, "127.0.0.1", ServerSetup.PROTOCOL_SMTP)).apply { start() }

        @AfterAll
        @JvmStatic
        fun stopMail() = smtp.stop()

        @DynamicPropertySource
        @JvmStatic
        fun settings(registry: DynamicPropertyRegistry) {
            registry.add("spring.datasource.url", postgres::getJdbcUrl)
            registry.add("spring.datasource.username", postgres::getUsername)
            registry.add("spring.datasource.password", postgres::getPassword)
            registry.add("spring.mail.port") { smtp.smtp.port }
            registry.add("spring.mail.properties.mail.smtp.starttls.enable") { false }
            registry.add("spring.mail.properties.mail.smtp.starttls.required") { false }
            registry.add("mirrorline.registration.mail-delay") { "PT1H" }
            registry.add("mirrorline.registration.mail-from") { "test@example.test" }
            registry.add("mirrorline.registration.signing-key") { Base64.getEncoder().encodeToString(ByteArray(32)) }
            registry.add("mirrorline.registration.mail-key") { Base64.getEncoder().encodeToString(ByteArray(32) { 1 }) }
        }
    }
}
