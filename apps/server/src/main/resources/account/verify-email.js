'use strict';

const form = document.getElementById('verification-form');
const token = document.getElementById('token');
const confirmButton = document.getElementById('confirm');
const statusMessage = document.getElementById('status');

// The fragment is never sent to the server in the initial browser request.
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
  confirmButton.disabled = true;
  token.readOnly = true;
  statusMessage.textContent = 'Verifying… / Doğrulanıyor…';
  try {
    const response = await fetch('/v1/auth/verify-email', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({token: token.value.trim()}),
      credentials: 'omit',
      cache: 'no-store',
      redirect: 'error'
    });
    if (response.status === 204) {
      token.value = '';
      form.hidden = true;
      statusMessage.textContent = 'Email verified. Return to MirrorLine and sign in. / E-posta doğrulandı. MirrorLine uygulamasına dönüp giriş yapın.';
      return;
    }
    statusMessage.textContent = response.status === 400
      ? 'The code is invalid, expired or already used. / Kod geçersiz, süresi dolmuş veya kullanılmış.'
      : 'Verification is unavailable. Try again. / Doğrulama şu anda yapılamıyor. Tekrar deneyin.';
  } catch {
    statusMessage.textContent = 'Could not reach the server. Try again. / Sunucuya ulaşılamadı. Tekrar deneyin.';
  }
  token.readOnly = false;
  confirmButton.disabled = false;
});
