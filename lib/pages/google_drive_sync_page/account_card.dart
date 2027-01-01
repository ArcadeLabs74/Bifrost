part of '../google_drive_sync_page.dart';

class _AccountConnectionCard extends StatelessWidget {
  const _AccountConnectionCard({
    required this.user,
    required this.onSignIn,
    required this.onSignOut,
  });

  final GoogleDriveUser? user;
  final VoidCallback? onSignIn;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colors.outlineVariant),
      ),
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            if (user == null) ...[
              CircleAvatar(
                radius: 36,
                backgroundColor: colors.primaryContainer,
                child: Icon(Icons.cloud_queue_rounded, size: 40, color: colors.onPrimaryContainer),
              ),
              const SizedBox(height: 16),
              Text(
                'Connect Google Drive',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                'Sign in with Google to enable automatic cloud backups and play co-op worlds with friends.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onSignIn,
                icon: const Icon(Icons.login_rounded),
                label: const Text('Sign in with Google'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundImage: user!.photoUrl != null ? NetworkImage(user!.photoUrl!) : null,
                    child: user!.photoUrl == null
                        ? const Icon(Icons.person_rounded, size: 30)
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user!.displayName ?? 'Google User',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user!.email,
                          style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: onSignOut,
                    icon: const Icon(Icons.logout_rounded),
                    color: colors.error,
                    tooltip: 'Disconnect Account',
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
