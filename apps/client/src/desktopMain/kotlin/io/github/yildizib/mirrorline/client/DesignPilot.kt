@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.account.presentation.AccountError
import io.github.yildizib.mirrorline.client.account.presentation.AccountField
import io.github.yildizib.mirrorline.client.account.presentation.Heading
import io.github.yildizib.mirrorline.client.account.presentation.PrimaryAction
import io.github.yildizib.mirrorline.client.designsystem.ControlShape
import io.github.yildizib.mirrorline.client.designsystem.MirrorLineTheme
import io.github.yildizib.mirrorline.client.designsystem.ScreenInset
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions

private enum class PilotScreen { Welcome, Registration, Inbox, Status }

private enum class PilotState { Default, Empty, Limited, Disconnected }

private enum class PilotLanguage {
    Turkish,
    English,
    ;

    fun copy(
        tr: String,
        en: String,
    ): String = if (this == Turkish) tr else en

    fun other(): PilotLanguage = if (this == Turkish) English else Turkish
}

@Composable
internal fun DesignPilot() {
    var screen by remember { mutableStateOf(PilotScreen.Welcome) }
    var state by remember { mutableStateOf(PilotState.Default) }
    var language by remember { mutableStateOf(PilotLanguage.Turkish) }
    var dark by remember { mutableStateOf(false) }
    MirrorLineTheme(dark = dark) {
        Surface(modifier = Modifier.fillMaxSize()) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                PilotToolbar(
                    screen,
                    state,
                    onScreen = {
                        screen = it
                        state = PilotState.Default
                    },
                    onState = { state = it },
                    onLanguage = { language = language.other() },
                    onTheme = { dark = !dark },
                )
                PilotFrame(PilotSelection(screen, state, language)) {
                    screen = it
                    state = PilotState.Default
                }
            }
        }
    }
}

private data class PilotSelection(
    val screen: PilotScreen,
    val state: PilotState,
    val language: PilotLanguage,
)

@Composable
private fun PilotToolbar(
    screen: PilotScreen,
    state: PilotState,
    onScreen: (PilotScreen) -> Unit,
    onState: (PilotState) -> Unit,
    onLanguage: () -> Unit,
    onTheme: () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("Design pilot · synthetic data")
        TextButton(onClick = onLanguage) { Text("TR / EN") }
        TextButton(onClick = onTheme) { Text("Light / Dark") }
    }
    Row {
        PilotScreen.entries.forEach { option ->
            TextButton(enabled = option != screen, onClick = { onScreen(option) }) { Text(option.name) }
        }
    }
    Row {
        PilotState.entries.filter { it in screen.states() }.forEach { option ->
            TextButton(enabled = option != state, onClick = { onState(option) }) { Text(option.name) }
        }
    }
}

private fun PilotScreen.states(): Set<PilotState> =
    when (this) {
        PilotScreen.Welcome -> setOf(PilotState.Default)
        PilotScreen.Inbox -> setOf(PilotState.Default, PilotState.Empty, PilotState.Limited)
        PilotScreen.Registration -> setOf(PilotState.Default, PilotState.Limited, PilotState.Disconnected)
        PilotScreen.Status -> setOf(PilotState.Default, PilotState.Limited, PilotState.Disconnected)
    }

@Composable
private fun PilotFrame(
    selection: PilotSelection,
    onScreen: (PilotScreen) -> Unit,
) {
    Surface(
        modifier = Modifier.widthIn(max = 412.dp).fillMaxWidth().padding(bottom = 12.dp),
        color = MaterialTheme.colorScheme.background,
        shape = ControlShape,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
    ) {
        Column(
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(ScreenInset),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text("MirrorLine", color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.titleMedium)
            when (selection.screen) {
                PilotScreen.Welcome -> WelcomePilot(selection.language, onScreen)
                PilotScreen.Registration -> RegistrationPilot(selection.language, selection.state)
                PilotScreen.Inbox -> InboxPilot(selection.language, selection.state)
                PilotScreen.Status -> StatusPilot(selection.language, selection.state)
            }
        }
    }
}

@Composable
private fun WelcomePilot(
    language: PilotLanguage,
    onScreen: (PilotScreen) -> Unit,
) = with(language) {
    Heading(
        copy("Hoş geldin", "Welcome"),
        copy("Telefonlarındaki etkinlikleri tek yerde gör.", "See activity from your phones in one place."),
    )
    PilotCard {
        PilotRow(
            copy("Ana Telefon", "Main Phone"),
            copy("Tüm Kaynaklardan gelen etkinlikleri gör.", "See activity from all Sources."),
        )
        HorizontalDivider()
        PilotRow(
            copy("Kaynak Telefon", "Source Phone"),
            copy("Bu telefondaki seçili etkinlikleri paylaş.", "Share selected activity from this phone."),
        )
    }
    PrimaryAction(copy("Giriş yap", "Sign in")) { onScreen(PilotScreen.Inbox) }
    PilotSecondary(copy("Hesap oluştur", "Create account")) { onScreen(PilotScreen.Registration) }
    PilotSecondary(copy("Kaynak Telefon olarak kur", "Set up as a Source")) { onScreen(PilotScreen.Status) }
}

@Composable
private fun RegistrationPilot(
    language: PilotLanguage,
    state: PilotState,
) = with(language) {
    val invalid = state == PilotState.Limited
    Heading(
        copy("Hesap oluştur", "Create account"),
        copy("Ana Telefon hesabını hazırla.", "Set up your Main Phone account."),
    )
    PilotCredentialFields(language, invalid)
    PilotRow(
        copy("Parola gereksinimleri", "Password requirements"),
        copy(
            "8–128 karakter; büyük ve küçük İngilizce harf, rakam ve - veya _ kullan.",
            "8–128 characters; use upper- and lowercase English letters, a digit, and - or _.",
        ),
    )
    val error =
        when (state) {
            PilotState.Limited -> copy("Parola gereksinimlerini kontrol et.", "Check the password requirements.")
            PilotState.Disconnected -> copy("Bağlantı yok. Tekrar dene.", "No connection. Try again.")
            else -> null
        }
    AccountError(error)
    PrimaryAction(copy("Devam et", "Continue"), enabled = false) {}
}

@Composable
private fun PilotCredentialFields(
    language: PilotLanguage,
    invalid: Boolean,
) = with(language) {
    AccountField(
        copy("E-posta", "Email"),
        "sample@example.test",
        {},
        TextFieldOptions(KeyboardType.Email, ImeAction.Next),
    )
    AccountField(
        copy("Parola", "Password"),
        if (invalid) "sample" else "",
        {},
        TextFieldOptions(KeyboardType.Password, ImeAction.Next, invalid = invalid),
    )
    AccountField(
        copy("Parolayı doğrula", "Confirm password"),
        "",
        {},
        TextFieldOptions(KeyboardType.Password, ImeAction.Done),
    )
}

@Composable
private fun InboxPilot(
    language: PilotLanguage,
    state: PilotState,
) = with(language) {
    Heading(
        copy("Gelen Kutusu", "Inbox"),
        copy("Kaynak Telefonlarından gelenler.", "Activity from your Source Phones."),
    )
    Text(copy("Tümü   SMS   Aramalar   Bildirimler", "All   SMS   Calls   Notifications"))
    if (state == PilotState.Limited) {
        AccountError(copy("Çevrimdışı · Son görülenler", "Offline · Last seen activity"))
    }
    PilotCard { InboxEvents(language, empty = state == PilotState.Empty) }
    PilotTabs(copy("Gelen Kutusu", "Inbox"), copy("Cihazlar", "Devices"), copy("Ayarlar", "Settings"))
}

@Composable
private fun InboxEvents(
    language: PilotLanguage,
    empty: Boolean,
) = with(language) {
    if (empty) {
        PilotRow(
            copy("Henüz etkinlik yok", "No activity yet"),
            copy("Kaynak etkinlikleri burada görünür.", "Source activity appears here."),
        )
    } else {
        PilotRow(copy("Yeni SMS", "New SMS"), copy("Kaynak Telefon 1 · 10:42", "Source Phone 1 · 10:42"))
        HorizontalDivider()
        PilotRow(copy("Cevapsız arama", "Missed call"), copy("Kaynak Telefon 2 · 10:31", "Source Phone 2 · 10:31"))
        HorizontalDivider()
        PilotRow(
            copy("Uygulama bildirimi", "App notification"),
            copy("Kaynak Telefon 1 · 10:25", "Source Phone 1 · 10:25"),
        )
    }
}

@Composable
private fun StatusPilot(
    language: PilotLanguage,
    state: PilotState,
) = with(language) {
    Heading(
        copy("Kaynak Telefon", "Source Phone"),
        copy("Bağlantını ve paylaşılan özellikleri gör.", "See your connection and sharing status."),
    )
    val link =
        when (state) {
            PilotState.Disconnected -> copy("Bağlantı yok", "Disconnected")
            PilotState.Limited -> copy("İzin gerekiyor", "Needs attention")
            else -> copy("Ana Telefona bağlı", "Connected to Main Phone")
        }
    PilotCard {
        PilotRow(link, copy("Bu telefonun paylaşım durumu", "Sharing status on this phone"))
        HorizontalDivider()
        val active = copy("Paylaşılıyor", "Sharing")
        val off = copy("Paylaşılmıyor", "Not sharing")
        PilotRow(copy("SMS", "SMS"), if (state == PilotState.Disconnected) off else active)
        HorizontalDivider()
        val notificationStatus = if (state == PilotState.Default) active else off
        PilotRow(copy("Uygulama bildirimleri", "App notifications"), notificationStatus)
    }
    PilotTabs(copy("Durum", "Status"), copy("Gizlilik", "Privacy"), copy("Ayarlar", "Settings"))
}
