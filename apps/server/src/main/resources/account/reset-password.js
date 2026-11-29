'use strict';

const form = document.getElementById('reset-form');
const token = document.getElementById('token');
const password = document.getElementById('password');
const confirmation = document.getElementById('confirmation');
const confirmButton = document.getElementById('confirm');
const statusMessage = document.getElementById('status');

function readLinkCode() {
  if (location.hash && !token.readOnly) {
    token.value = location.hash.slice(1);
    history.replaceState(null, '', location.pathname);
  }
}
readLinkCode();
window.addEventListener('hashchange', readLinkCode);
confirmButton.disabled = false;

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (password.value !== confirmation.value) {
    statusMessage.textContent = 'Passwords do not match. / Şifreler eşleşmiyor.';
    return;
  }
  confirmButton.disabled = true;
  token.readOnly = true;
  password.readOnly = true;
  confirmation.readOnly = true;
  statusMessage.textContent = 'Resetting password… / Şifre sıfırlanıyor…';
  try {
    const response = await fetch('/v1/auth/reset-password', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({token: token.value.trim(), password: password.value}),
      credentials: 'omit',
      cache: 'no-store',
      redirect: 'error'
    });
    if (response.status === 204) {
      token.value = '';
      password.value = '';
      confirmation.value = '';
      form.hidden = true;
      statusMessage.textContent = 'Password reset. Return to MirrorLine and sign in. / Şifre sıfırlandı. MirrorLine uygulamasına dönüp giriş yapın.';
      return;
    }
    statusMessage.textContent = response.status === 400
      ? 'The code may be invalid, expired or used, or the password may not meet the requirements. / Kod geçersiz, süresi dolmuş veya kullanılmış olabilir ya da şifre gereksinimleri karşılamıyor olabilir.'
      : 'Password reset is unavailable. Try again. / Şifre şu anda sıfırlanamıyor. Tekrar deneyin.';
  } catch {
    statusMessage.textContent = 'Could not reach the server. Try again. / Sunucuya ulaşılamadı. Tekrar deneyin.';
  }
  token.readOnly = false;
  password.readOnly = false;
  confirmation.readOnly = false;
  confirmButton.disabled = false;
});
