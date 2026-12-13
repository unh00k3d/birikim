/// The signed-in user, independent of the auth provider.
class AppUser {
  const AppUser({
    required this.uid,
    this.displayName = '',
    this.email = '',
    this.hasPassword = true,
  });

  /// Used before authentication exists (memory / sqlite backends).
  static const local = AppUser(uid: 'local', displayName: 'Yerel kullanıcı', hasPassword: false);

  final String uid;
  final String displayName;
  final String email;

  /// Signs in with email and password, so S6 offers "Şifre değiştir"
  /// (a Google-only account has no password to change).
  final bool hasPassword;

  /// The local user of the memory and sqlite backends: no account, so S6
  /// has no Hesap section.
  bool get isLocal => uid == local.uid;
}
