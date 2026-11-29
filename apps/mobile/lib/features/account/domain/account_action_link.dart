enum AccountActionKind { resetPassword, verifyEmail }

/// An opaque, one-use account action from the configured server.
class AccountActionLink {
  const AccountActionLink({required this.kind, required this.token});

  final AccountActionKind kind;
  final String token;

  static AccountActionLink? parse(Uri uri, {required Uri serverOrigin}) {
    if (!uri.hasAuthority ||
        uri.scheme != serverOrigin.scheme ||
        uri.host != serverOrigin.host ||
        uri.port != serverOrigin.port ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(uri.fragment)) {
      return null;
    }
    final kind = switch (uri.path) {
      '/v1/auth/reset-password' => AccountActionKind.resetPassword,
      '/v1/auth/verify-email' => AccountActionKind.verifyEmail,
      _ => null,
    };
    if (kind == null) return null;
    return AccountActionLink(kind: kind, token: uri.fragment);
  }

  bool matches(AccountActionLink? other) =>
      other != null && kind == other.kind && token == other.token;
}
