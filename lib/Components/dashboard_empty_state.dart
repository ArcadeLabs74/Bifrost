import 'package:bifrost/Components/bifrost_spring_reveal.dart';
import 'package:bifrost/Components/material_compat.dart';

class DashboardEmptyState extends StatelessWidget {
  const DashboardEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Center(
      child: Padding(
        // Leave space below the panel for the existing New Server FAB.
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: BifrostSpringReveal(
            child: Card.filled(
              margin: EdgeInsets.zero,
              color: colors.primaryContainer,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadiusDirectional.only(
                  topStart: Radius.circular(36),
                  topEnd: Radius.circular(20),
                  bottomStart: Radius.circular(20),
                  bottomEnd: Radius.circular(36),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: const BorderRadiusDirectional.only(
                            topStart: Radius.circular(22),
                            topEnd: Radius.circular(12),
                            bottomStart: Radius.circular(12),
                            bottomEnd: Radius.circular(22),
                          ),
                        ),
                        child: SizedBox.square(
                          dimension: 60,
                          child: Icon(
                            Icons.dns_rounded,
                            size: 30,
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Semantics(
                      header: true,
                      child: Text(
                        'No servers yet',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Host your first Minecraft world on this device. '
                      'Tap New Server to choose a version and get started.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
