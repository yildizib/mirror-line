// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'MirrorLine';

  @override
  String get splashTagline => 'İki telefon, uçtan uca şifreli bağlantı';

  @override
  String get navHome => 'Akış';

  @override
  String get navCalls => 'Aramalar';

  @override
  String get navSms => 'SMS';

  @override
  String get navNotifications => 'Bildirimler';

  @override
  String get navSettings => 'Ayarlar';

  @override
  String get homeFeedLoadError => 'Etkinlik yüklenemedi.';

  @override
  String get homeFeedUpdateError =>
      'Etkinlik güncellenemedi. Yüklenen etkinlikler gösteriliyor.';

  @override
  String get homeFeedEmpty => 'Henüz etkinlik yok';

  @override
  String get roleTitle => 'Rol Seçimi';

  @override
  String get rolePrompt => 'Bu telefon hangi rolde çalışsın?';

  @override
  String get roleHint => 'Rolü daha sonra ayarlardan değiştirebilirsiniz.';

  @override
  String get roleMain => 'Asıl Telefon';

  @override
  String get roleMainDesc =>
      'Bildirimleri görür, aramaları reddedebilir, SMS’lere yanıt yazarsınız.';

  @override
  String get roleSource => 'Diğer Telefon';

  @override
  String get roleSourceDesc =>
      'SIM’in bulunduğu, arka planda arama ve SMS eventlerini yakalayan cihaz.';

  @override
  String get roleMainSelected => 'Asıl Telefon seçildi';

  @override
  String get roleSourceSelected => 'Diğer Telefon seçildi';

  @override
  String get batteryDialogTitle => 'Arka planda güvenilir çalışma';

  @override
  String get batteryDialogBody =>
      'Bu cihaz \"Diğer Telefon\" olduğu için arama/SMS eventlerini yakalayabilmesi adına ekran kapalıyken de sürekli çalışmalı. Bunun için Android\'in pil optimizasyonundan bu uygulamayı hariç tutmanız gerekiyor.\n\nNot: bu, normalden biraz daha fazla pil tüketimi anlamına gelir -- bağlantıyı canlı tutmanın bilinçli bir bedeli. İstemezseniz daha sonra Ayarlar\'dan da açabilirsiniz.';

  @override
  String get later => 'Daha Sonra';

  @override
  String get setupNow => 'Şimdi Ayarla';

  @override
  String get pairingTitle => 'Cihaz Eşleştir';

  @override
  String get pairingShowQr => 'QR Göster';

  @override
  String get pairingScanQr => 'QR Tara';

  @override
  String get pairingSelectRoleFirst => 'Önce rol seçimi yapmalısınız.';

  @override
  String get pairingSelectRoleButton => 'Rol Seç';

  @override
  String get pairingOtherScanHint => 'Diğer telefon bu QR kodu taratsın.';

  @override
  String get pairingRequestReceived => 'Eşleşme isteği alındı!';

  @override
  String get verificationCodeLabel => 'DOĞRULAMA KODU';

  @override
  String get pairingCodeMatch => 'Kod her iki cihazda aynı olmalı.';

  @override
  String pairingWaiting(String device) {
    return '$device ile eşleşme bekleniyor...';
  }

  @override
  String get pairingCancel => 'İptal';

  @override
  String get pairingRetry => 'Tekrar Dene';

  @override
  String get pairingScanPrompt => 'Diğer cihazın QR kodunu tarayın';

  @override
  String get pairingStartScan => 'Taramayı Başlat';

  @override
  String get pairingRequestTitle => 'Eşleşme İsteği';

  @override
  String pairingRequestFrom(String device) {
    return '$device cihazı ile eşleşmek istiyor.';
  }

  @override
  String get pairingReject => 'Reddet';

  @override
  String get pairingConfirm => 'Onayla';

  @override
  String get pairingConfirmTitle => 'Eşleşmeyi Onayla';

  @override
  String pairingConfirmBody(String device) {
    return '$device cihazı ile eşleşeceksiniz.';
  }

  @override
  String pairingPairedWith(String device) {
    return '$device ile eşleştirildi!';
  }

  @override
  String get pairingInvalidQr => 'Geçersiz QR kod formatı';

  @override
  String get pairingUnknownDevice => 'Bilinmeyen Cihaz';

  @override
  String get pairingErrorConnectionFailed => 'Bağlantı kurulamadı.';

  @override
  String get pairingErrorRejectedOrTimedOut =>
      'Eşleşme reddedildi veya zaman aşımına uğradı.';

  @override
  String get pairingErrorHandshake => 'Eşleşme hatası';

  @override
  String get pairingErrorRejected => 'Eşleşme reddedildi.';

  @override
  String get pairingErrorAckTimeout =>
      'Eşleşme tamamlanamadı (karşı taraftan onay gelmedi). Tekrar deneyin.';

  @override
  String get settingsThisDevice => 'Bu Cihaz';

  @override
  String get settingsNoDeviceInfo =>
      'Henüz cihaz bilgisi oluşturulmadı. Rol seçin.';

  @override
  String get settingsPairedDevice => 'Bağlı Cihaz';

  @override
  String get settingsNotPairedHint =>
      'Henüz eşleşmediniz. Karşı cihaza taratmak için:';

  @override
  String get settingsConnectionDiag => 'Bağlantı Teşhisi';

  @override
  String get settingsLocalIp => 'Bu cihaz IP';

  @override
  String get settingsPeerIp => 'Eş cihaz IP';

  @override
  String get settingsServer => 'Sunucu';

  @override
  String settingsServerRunning(int port) {
    return 'çalışıyor (port $port)';
  }

  @override
  String get settingsServerStopped => 'kapalı';

  @override
  String get settingsLastBeacon => 'Son beacon';

  @override
  String get settingsNoBeacon => 'henüz yok';

  @override
  String get settingsConnectAttempts => 'Deneme sayısı';

  @override
  String get settingsPairedDevices => 'Eşleşmiş Cihazlar';

  @override
  String get settingsNoPairedDevices => 'Henüz eşleşmiş cihaz yok.';

  @override
  String get settingsPort => 'Port';

  @override
  String get settingsIpLabel => 'IP';

  @override
  String get settingsPublicKeyLabel => 'Public Key';

  @override
  String get settingsRoleLabel => 'Rol';

  @override
  String get settingsCounterpartSuffix => ' (karşı)';

  @override
  String get settingsIpUnknown => 'belirlenemedi';

  @override
  String get settingsForceReconnect => 'Yeniden Bağlan';

  @override
  String get settingsForceConnectTitle => 'Bağlanıyor...';

  @override
  String get settingsForceConnectNoPeer => 'Eşleştirilmiş cihaz yok';

  @override
  String get settingsForceConnectDone => 'Bağlandı';

  @override
  String get settingsForceConnectFailed => 'Bağlanamadı';

  @override
  String get settingsForceConnectClose => 'Kapat';

  @override
  String get settingsPairDevice => 'Cihaz Eşleştir';

  @override
  String get settingsChangeRole => 'Rol Değiştir';

  @override
  String get settingsSystem => 'Sistem';

  @override
  String get settingsRemoveBatteryOpt => 'Pil optimizasyonunu kaldır';

  @override
  String get settingsRemoveBatteryOptDesc =>
      'Uygulamanın arka planda güvenilir çalışması için';

  @override
  String get settingsBatteryOpened => 'Pil ayarları açıldı';

  @override
  String get settingsActionGranted => 'İzin verildi.';

  @override
  String get settingsActionDenied => 'İzin verilmedi.';

  @override
  String get settingsActionOpened =>
      'Ayarlar açıldı. Ayarı oradan kontrol edin.';

  @override
  String get settingsActionUnavailable => 'Bu cihazda kullanılamıyor.';

  @override
  String get settingsActionFailed => 'İşlem tamamlanamadı. Tekrar deneyin.';

  @override
  String get settingsWatchedAppsLoadFailed =>
      'Yüklü uygulamalar yüklenemedi. Tekrar deneyin.';

  @override
  String get settingsRetry => 'Tekrar dene';

  @override
  String get settingsSecureStorageCancelled =>
      'Güvenli depolama erişimi iptal edildi. Eşitlemeye devam etmek için tekrar deneyin.';

  @override
  String get settingsSecureStorageFailed =>
      'Güvenli depolama erişimi başarısız oldu. Tekrar deneyin.';

  @override
  String get settingsSecureStorageRetry =>
      'Güvenli depolama erişimini tekrar dene';

  @override
  String get settingsSecureStorageRetrying =>
      'Güvenli depolama erişimi tekrar deneniyor...';

  @override
  String get settingsNotifAccess => 'Bildirim erişimi';

  @override
  String get settingsNotifAccessDesc =>
      'Diğer telefondan bildirimleri yansıtmak için gerekli';

  @override
  String get settingsWatchedApps => 'İzlenen uygulamalar';

  @override
  String get settingsWatchedAppsDesc =>
      'Bildirimleri yansıtılacak uygulamaları seç';

  @override
  String get watchedAppsTitle => 'İzlenen uygulamalar';

  @override
  String get watchedAppsSearchHint => 'Uygulama ara...';

  @override
  String get settingsRunTests => 'Testleri çalıştır';

  @override
  String get settingsRunTestsDesc =>
      'Eşleşen cihaza sahte arama, SMS ve bildirim gönder';

  @override
  String get runTestsTitle => 'Testleri çalıştır';

  @override
  String get runTestsButton => 'Testleri çalıştır';

  @override
  String get runTestsEmpty => 'Henüz test çalıştırılmadı';

  @override
  String get runTestsSent => 'Gönderildi';

  @override
  String get runTestsQueued => 'Sıraya alındı';

  @override
  String get runTestsCallType => 'Test araması';

  @override
  String get runTestsSmsType => 'Test SMS\'i';

  @override
  String get runTestsNotificationType => 'Test bildirimi';

  @override
  String get runTestsNotConnected =>
      'Testleri çalıştırmak için eşleşmiş bir cihaza bağlı olmalısınız';

  @override
  String get settingsKeepPermissions => 'Kullanılmıyorsa izinleri kaldırma';

  @override
  String get settingsKeepPermissionsDesc =>
      'Uygulama Bilgisi\'nde \"Kullanılmıyorsa izinleri kaldır\" (HyperOS\'ta \"Uygulama kullanılmıyorsa\") seçeneğini kapatın — açık kalırsa Android birkaç ay sonra SMS/arama izinlerini geri alabilir';

  @override
  String get settingsAutoStart => 'Arka planda otomatik başlatma izni';

  @override
  String get settingsAutoStartKnown =>
      'Bu cihazın üreticisi (Xiaomi/Huawei/OPPO/Vivo/Samsung vb.) kendi ek arka plan kısıtlamasını uygulayabilir — uygulamayı buradan izinli listesine ekleyin';

  @override
  String get settingsAutoStartFallback =>
      'Üretici ayarları bulunamadıysa Uygulama Bilgisi açılır';

  @override
  String get settingsBatterySaver => 'Pil tasarrufu istisnası';

  @override
  String get settingsBatterySaverDesc =>
      'Bu cihazın üreticisi (HyperOS/MIUI) ayrı bir pil tasarrufu listesi kullanır — bağlantının ekran kapalıyken kopmaması için burada da \"Kısıtlama yok\" seçin';

  @override
  String get settingsResetDevice => 'Cihazı sıfırla';

  @override
  String get settingsResetDesc => 'Tüm verileri sil ve yeni QR oluştur';

  @override
  String get settingsResetConfirmTitle => 'Cihazı sıfırla';

  @override
  String get settingsResetConfirmBody =>
      'Tüm eşleştirme bilgileri, arama ve SMS geçmişi silinecek. Yeni QR oluşturulacak.';

  @override
  String get settingsResetDone => 'Cihaz sıfırlandı';

  @override
  String get settingsDangerZone => 'Tehlikeli Bölge';

  @override
  String get settingsLanguage => 'Dil';

  @override
  String get settingsLanguageSystem => 'Sistem dili';

  @override
  String get connStatusConnected => 'Bağlı';

  @override
  String get connStatusDisconnected => 'Bağlı değil';

  @override
  String get connStatusConnecting => 'Bağlanıyor...';

  @override
  String get connBannerOffline =>
      'Bağlantı yok. Eş cihaz aranıyor; aynı WiFi ağında olduğunuzdan emin olun.';

  @override
  String get connErrorServerStartFailed => 'Sunucu başlatılamadı';

  @override
  String get connErrorPeerIpUnknown =>
      'Eş cihaz IP bilinmiyor (beacon bekleniyor)';

  @override
  String get connErrorConnectFailed =>
      'Bağlantı başarısız (sunucu kapalı veya ulaşılamıyor)';

  @override
  String get callStatusRinging => 'Çalıyor';

  @override
  String get callStatusAnswered => 'Cevaplandı';

  @override
  String get callStatusMissed => 'Cevapsız';

  @override
  String get callStatusRejected => 'Reddedildi';

  @override
  String get callStatusEnded => 'Sonlandı';

  @override
  String get callStatusFailed => 'Gönderilemedi';

  @override
  String get callUnknownNumber => 'Bilinmeyen numara';

  @override
  String get callsEmpty => 'Henüz gelen arama yok';

  @override
  String callsSelectedCount(int count) {
    return '$count seçili';
  }

  @override
  String get callsDeleteSelected => 'Seçilen aramaları sil';

  @override
  String callsDeleteConfirmBody(int groups, int count) {
    return '$groups kişiye ait $count arama kalıcı olarak silinecek.';
  }

  @override
  String get callsDeleted => 'Seçilen aramalar silindi';

  @override
  String callsCallCount(int count) {
    return '$count arama';
  }

  @override
  String get callsRejected => 'Arama reddedildi';

  @override
  String get callsSelectMode => 'Aramaları seç';

  @override
  String callsDeleteOne(int count) {
    return '$count arama kalıcı olarak silinecek.';
  }

  @override
  String get smsStatusReceived => 'Alındı';

  @override
  String get smsStatusSent => 'Gönderildi';

  @override
  String get smsStatusDelivered => 'İletildi';

  @override
  String get smsStatusSending => 'Gönderiliyor';

  @override
  String get smsStatusFailed => 'Gönderilemedi';

  @override
  String get smsUnknownSender => 'Bilinmeyen gönderen';

  @override
  String get smsEmpty => 'Henüz mesaj yok';

  @override
  String smsSelectedCount(int count) {
    return '$count seçili';
  }

  @override
  String get smsDeleteSelected => 'Seçilen konuşmaları sil';

  @override
  String smsDeleteConfirmBody(int count) {
    return '$count konuşma ve tüm mesajları kalıcı olarak silinecek.';
  }

  @override
  String get smsDeleted => 'Seçilen konuşmalar silindi';

  @override
  String get smsSelectMode => 'Mesajları seç';

  @override
  String get smsReplyHint => 'Yanıtınızı yazın...';

  @override
  String get runTestsCallLabel => 'MirrorLine Test Araması';

  @override
  String get runTestsSmsBody =>
      'Bu, MirrorLine tanılamasından gelen bir test SMS\'idir.';

  @override
  String get runTestsNotificationApp => 'MirrorLine Testi';

  @override
  String get runTestsNotificationTitle => 'Test Bildirimi';

  @override
  String get runTestsNotificationBody =>
      'Bu, MirrorLine tanılamasından gelen bir test bildirimidir.';

  @override
  String get notificationsEmpty => 'Henüz bildirim yok';

  @override
  String notificationsSelectedCount(int count) {
    return '$count seçili';
  }

  @override
  String get notificationsDeleteSelected => 'Seçilen bildirimleri sil';

  @override
  String notificationsDeleteConfirmBody(int count) {
    return '$count bildirim kalıcı olarak silinecek.';
  }

  @override
  String get notificationsDeleted => 'Seçilen bildirimler silindi';

  @override
  String notificationsEventCount(int count) {
    return '$count bildirim';
  }

  @override
  String get notificationsSelectMode => 'Bildirimleri seç';

  @override
  String notificationsDeleteOne(int count) {
    return '$count bildirim kalıcı olarak silinecek.';
  }

  @override
  String get commonDelete => 'Sil';

  @override
  String get commonReset => 'Sıfırla';

  @override
  String get commonCancel => 'İptal';

  @override
  String commonError(String error) {
    return 'Hata: $error';
  }

  @override
  String get commonSelect => 'Seç';

  @override
  String get commonDeleteSelected => 'Seçilenleri sil';

  @override
  String get commonToday => 'Bugün';

  @override
  String get commonYesterday => 'Dün';

  @override
  String get welcomeTitle => 'Telefonlarını tek yerden takip et';

  @override
  String get welcomeBody =>
      'Çağrıları, mesajları ve seçtiğin uygulama bildirimlerini Ana Telefonunda gör.';

  @override
  String get authSignIn => 'Giriş yap';

  @override
  String get authCreateAccount => 'Hesap oluştur';

  @override
  String get authEmail => 'E-posta';

  @override
  String get authPassword => 'Parola';

  @override
  String get authConfirmPassword => 'Parolayı doğrula';

  @override
  String get authShowPassword => 'Parolayı göster';

  @override
  String get authHidePassword => 'Parolayı gizle';

  @override
  String get authForgotPassword => 'Parolamı unuttum';

  @override
  String get authHaveAccount => 'Hesabın var mı?';

  @override
  String get authNoAccount => 'Hesabın yok mu?';

  @override
  String get authTerms =>
      'Koşulları ve Gizlilik Bildirimi’ni okudum, kabul ediyorum.';

  @override
  String get termsDocumentTitle => 'Kullanım Koşulları';

  @override
  String termsDocumentVersion(int version) {
    return 'Sürüm $version';
  }

  @override
  String get termsDocumentUnavailable =>
      'Koşullara şu anda ulaşılamıyor. Tekrar deneyin.';

  @override
  String get termsDocumentRetry => 'Tekrar dene';

  @override
  String get authRequired => 'Bu alan gerekli.';

  @override
  String get authInvalidEmail => 'Geçerli bir e-posta adresi gir.';

  @override
  String get authPasswordMismatch => 'Parolalar eşleşmiyor.';

  @override
  String get authWrongCredentials => 'E-posta veya parola doğru değil.';

  @override
  String get authVerificationRequired =>
      'Giriş yapmadan önce e-posta adresini doğrula. Onay kodunu gir.';

  @override
  String get authSignInUnavailable =>
      'Giriş şu anda kullanılamıyor. Tekrar dene.';

  @override
  String get authRegistrationFailed =>
      'Kayıt isteği tamamlanamadı. Tekrar dene.';

  @override
  String get authRegistrationAccepted =>
      'Kayıt isteğin kabul edildi. E-posta doğrulaması gereklidir; teslimat doğrulanmadı.';

  @override
  String get authResetRequestFailed =>
      'Parola sıfırlama isteği tamamlanamadı. Tekrar dene.';

  @override
  String get authTermsRequired => 'Koşulları kabul etmelisin.';

  @override
  String get authEmailExists => 'Bu e-postayla oluşturulmuş bir hesap var.';

  @override
  String get authConnectionFailed =>
      'Bağlantı kurulamadı. Bilgilerin korundu; tekrar deneyebilirsin.';

  @override
  String get authSigningIn => 'Giriş yapılıyor…';

  @override
  String get authCreating => 'Hesap oluşturuluyor…';

  @override
  String get accountActionCode => 'Onay kodu';

  @override
  String get accountActionVerifyBody =>
      'E-posta adresinizi doğrulamak istediğinizi onaylayın.';

  @override
  String get accountActionResetBody =>
      'Yeni bir parola girin ve değişikliği onaylayın.';

  @override
  String get accountActionConfirmVerify => 'E-posta doğrulamasını onayla';

  @override
  String get accountActionConfirmReset => 'Parola değişikliğini onayla';

  @override
  String get accountActionWorking => 'Lütfen bekleyin…';

  @override
  String get accountActionResetValidationFailed =>
      'Sıfırlama isteği doğrulanamadı. Kod geçersiz, süresi dolmuş veya daha önce kullanılmış olabilir.';

  @override
  String get accountActionRequestNewLink =>
      'Yeni bir parola sıfırlama bağlantısı iste';

  @override
  String get accountActionFailed =>
      'Bu kod geçersiz, süresi dolmuş veya daha önce kullanılmış.';

  @override
  String get accountActionUnavailable => 'İstek tamamlanamadı. Tekrar deneyin.';

  @override
  String get accountActionPasswordInvalid =>
      'Tüm gereksinimleri karşılayan bir parola seçin.';

  @override
  String get accountActionCongratulations => 'Tebrikler!';

  @override
  String get accountActionVerified => 'E-posta adresiniz doğrulandı.';

  @override
  String get accountActionOk => 'Tamam';

  @override
  String get passwordLength => 'En az 12 karakter';

  @override
  String get passwordUppercase => 'Bir büyük harf';

  @override
  String get passwordLowercase => 'Bir küçük harf';

  @override
  String get passwordNumber => 'Bir sayı';

  @override
  String get verifyTitle => 'E-postanı doğrula';

  @override
  String verifyBody(String email) {
    return 'Doğrulama bağlantısını $email adresine gönderdik.';
  }

  @override
  String get verifyCheckAgain => 'Tekrar kontrol et';

  @override
  String get verifyResend => 'Doğrulama e-postasını yeniden gönder';

  @override
  String get verifyChangeEmail => 'E-postayı değiştir';

  @override
  String verifyCooldown(int seconds) {
    return '$seconds saniye sonra yeniden gönderebilirsin.';
  }

  @override
  String get verifyExpired =>
      'Bu doğrulama bağlantısının süresi dolmuş. Yeni bir bağlantı iste.';

  @override
  String get verifySuccess => 'E-posta doğrulandı.';

  @override
  String get verifySent => 'Doğrulama e-postası yeniden gönderildi.';

  @override
  String get verifyResendFailed =>
      'Doğrulama e-postası yeniden gönderilemedi. Tekrar dene.';

  @override
  String get verifyCheckFailed =>
      'Doğrulama kontrol edilemedi. Tekrar dene veya giriş yap.';

  @override
  String get resetTitle => 'Parolanı sıfırla';

  @override
  String get resetBody =>
      'Parola sıfırlama yönergeleri istemek için e-posta adresini gir.';

  @override
  String get resetSend => 'Sıfırlama yönergelerini iste';

  @override
  String get resetSentTitle => 'İstek kabul edildi';

  @override
  String get resetSentBody =>
      'İsteğin kabul edildi. Eşleşen bir hesap varsa yönergeler gönderilebilir. Teslimat doğrulanmadı.';

  @override
  String get resetNewPassword => 'Yeni parola oluştur';

  @override
  String get resetSuccess => 'Parolan güncellendi. Şimdi giriş yapabilirsin.';

  @override
  String get roleChooseTitle => 'Bu telefonu nasıl kullanacaksın?';

  @override
  String get roleChooseBody =>
      'Bu telefonun MirrorLine hesabınla nasıl çalışacağını seç.';

  @override
  String get roleMainPhone => 'Ana Telefon';

  @override
  String get roleMainBody =>
      'Kaynak Telefonlarından gelen çağrı, SMS ve bildirimleri burada gör.';

  @override
  String get roleSourcePhone => 'Kaynak Telefon';

  @override
  String get roleSourceBody =>
      'Çağrıları, SMS’leri ve seçili uygulama bildirimlerini Ana Telefonuna ilet.';

  @override
  String get roleConfirmTitle => 'Bu rolü onayla';

  @override
  String get roleConfirmMain =>
      'Bu telefon Kaynaklarındaki etkinlikleri gösterecek.';

  @override
  String get roleConfirmSource =>
      'Bu telefon seçili etkinlikleri Ana Telefonuna gönderecek.';

  @override
  String get deviceRegisterTitle => 'Bu cihazı kaydet';

  @override
  String get deviceRegisterBody =>
      'MirrorLine, rol etkinleştirilmeden önce sunucunun verdiği cihaz kimliğini ve korunan yerel anahtarları oluşturur.';

  @override
  String get deviceRegisterAction => 'Bu cihazı kaydet';

  @override
  String get deviceRegistering => 'Bu cihaz kaydediliyor…';

  @override
  String get deviceRegisterFailed => 'Bu cihaz kaydedilemedi. Tekrar dene.';

  @override
  String get actionContinue => 'Devam et';

  @override
  String get actionBack => 'Geri';

  @override
  String get actionTryAgain => 'Tekrar dene';

  @override
  String get actionSignOut => 'Çıkış yap';

  @override
  String get stateOffline =>
      'Çevrim dışısın. Bağlantını kontrol edip tekrar dene.';

  @override
  String get stateLoading => 'Yükleniyor…';
}
