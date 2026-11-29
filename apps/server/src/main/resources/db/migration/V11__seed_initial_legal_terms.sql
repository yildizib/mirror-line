WITH initial_version AS (
    INSERT INTO legal_terms_versions (version, published)
    SELECT 1, TRUE
    WHERE NOT EXISTS (SELECT 1 FROM legal_terms_versions)
    RETURNING version
)
INSERT INTO legal_terms_translations (version, locale, title, body)
SELECT initial_version.version, translation.locale, translation.title, translation.body
FROM initial_version
CROSS JOIN (VALUES
    ('en', 'Terms and Conditions', $terms$
1. Scope
These terms govern your use of MirrorLine, an application for synchronizing supported information between your authorized devices. By using MirrorLine, you agree to these terms.

2. Account and device security
You are responsible for keeping your account credentials secure and managing access to your devices. Only pair devices that you own or are authorized to use. Review your paired devices regularly and remove access when it is no longer needed.

3. Permissions and responsible use
Some features require device permissions and access to information on your device. Enable permissions only when you understand their purpose. Use MirrorLine lawfully and respect the privacy and rights of others. Do not access, collect or share information from another person's device without appropriate authorization.

4. Service availability
Synchronization depends on device settings, connectivity, permissions and service availability. Delivery may be delayed or interrupted. MirrorLine should not be relied on as the sole means of receiving urgent or critical information.

5. Privacy
Review the applicable Privacy Notice to understand how personal information is handled. These terms do not replace that notice.

6. Changes and discontinuation
Features and these terms may change over time. Review the current version in the application. You may stop using MirrorLine at any time and manage or revoke device access through the available account controls.

7. Applicable rights
Nothing in these terms limits rights that cannot lawfully be waived under applicable law.
$terms$),
    ('tr', 'Kullanım Koşulları', $terms$
1. Kapsam
Bu koşullar, yetkilendirdiğiniz cihazlar arasında desteklenen bilgileri eşitlemeye yönelik MirrorLine uygulamasının kullanımını düzenler. MirrorLine'ı kullanarak bu koşulları kabul etmiş olursunuz.

2. Hesap ve cihaz güvenliği
Hesap bilgilerinizi güvende tutmak ve cihazlarınıza erişimi yönetmek sizin sorumluluğunuzdadır. Yalnızca sahibi olduğunuz veya kullanmaya yetkili olduğunuz cihazları eşleştirin. Eşleştirilmiş cihazlarınızı düzenli olarak gözden geçirin ve artık gerekli olmayan erişimleri kaldırın.

3. İzinler ve sorumlu kullanım
Bazı özellikler, cihaz izinleri ve cihazınızdaki bilgilere erişim gerektirir. İzinleri yalnızca amaçlarını anladığınızda etkinleştirin. MirrorLine'ı hukuka uygun şekilde kullanın; başkalarının mahremiyetine ve haklarına saygı gösterin. Uygun yetki olmadan başka bir kişinin cihazındaki bilgilere erişmeyin, bu bilgileri toplamayın veya paylaşmayın.

4. Hizmetin kullanılabilirliği
Eşitleme; cihaz ayarlarına, bağlantıya, izinlere ve hizmetin kullanılabilirliğine bağlıdır. İletim gecikebilir veya kesintiye uğrayabilir. Acil veya kritik bilgileri almak için yalnızca MirrorLine'a güvenilmemelidir.

5. Gizlilik
Kişisel bilgilerin nasıl işlendiğini anlamak için geçerli Gizlilik Bildirimi'ni inceleyin. Bu koşullar söz konusu bildirimin yerine geçmez.

6. Değişiklikler ve kullanımı sonlandırma
Özellikler ve bu koşullar zaman içinde değişebilir. Uygulamada güncel sürümü inceleyin. MirrorLine'ı kullanmayı istediğiniz zaman bırakabilir ve mevcut hesap kontrolleri aracılığıyla cihaz erişimini yönetebilir veya iptal edebilirsiniz.

7. Yasal haklar
Bu koşullardaki hiçbir hüküm, geçerli hukuk uyarınca feragat edilemeyen hakları sınırlamaz.
$terms$)
) AS translation(locale, title, body);
