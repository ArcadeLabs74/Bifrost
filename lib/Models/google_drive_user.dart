class GoogleDriveUser {
  final String email;
  final String? displayName;
  final String? photoUrl;

  GoogleDriveUser({
    required this.email,
    this.displayName,
    this.photoUrl,
  });
}
