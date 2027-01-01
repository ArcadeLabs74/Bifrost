part of '../google_drive_sync_page.dart';

class _ShareSectionCard extends StatelessWidget {
  const _ShareSectionCard({
    required this.emailController,
    required this.canEdit,
    required this.onCanEditChanged,
    required this.isSharing,
    required this.isRevoking,
    required this.permissions,
    required this.onShare,
    required this.onRevoke,
  });

  final TextEditingController emailController;
  final bool canEdit;
  final ValueChanged<bool> onCanEditChanged;
  final bool isSharing;
  final bool isRevoking;
  final List<drive.Permission> permissions;
  final VoidCallback onShare;
  final Function(String permissionId, String email) onRevoke;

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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Share World with Friends',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Give your friends access to this world file so they can sync and continue the game on their device.',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: emailController,
                    decoration: InputDecoration(
                      hintText: "Friend's Gmail address",
                      filled: true,
                      fillColor: colors.surfaceContainerHigh,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    keyboardType: TextInputType.emailAddress,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: isSharing ? null : onShare,
                  tooltip: 'Share world',
                  icon: isSharing
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: colors.onPrimary),
                        )
                      : const Icon(Icons.person_add_alt_1_rounded),
                  style: IconButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    padding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Friend can sync changes back'),
              subtitle: Text(
                canEdit
                    ? 'They can upload their progress, which replaces this Drive backup.'
                    : 'View only: they can download the world but not change this backup.',
              ),
              value: canEdit,
              onChanged: isSharing ? null : onCanEditChanged,
            ),
            if (permissions.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                'Shared With',
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold, color: colors.primary),
              ),
              const SizedBox(height: 8),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: permissions.length,
                itemBuilder: (context, index) {
                  final perm = permissions[index];
                  final email = perm.emailAddress ?? 'Unknown Email';
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.person_outline_rounded),
                    title: Text(perm.displayName ?? email, style: const TextStyle(fontWeight: FontWeight.w500)),
                    subtitle: Text(
                      switch (perm.role) {
                        'owner' => '$email · owner',
                        'reader' || 'commenter' => '$email · view only',
                        _ => '$email · can sync back',
                      },
                    ),
                    trailing: isRevoking
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            onPressed: () => onRevoke(perm.id!, email),
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                            color: colors.error,
                            tooltip: 'Revoke Access',
                          ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
