/// The signed-in user, independent of the auth provider.
class AppUser {
  const AppUser({required this.uid, this.displayName = '', this.email = ''});

  /// Used before authentication exists (memory / sqlite backends).
  static const local = AppUser(uid: 'local', displayName: 'Yerel kullanıcı');

  final String uid;
  final String displayName;
  final String email;
}
