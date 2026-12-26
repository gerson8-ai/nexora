import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_update_service.dart';

Future<void> showUpdateAvailableDialog(
  BuildContext context,
  AppUpdateInfo update,
  AppUpdateService service,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Update Available'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Version ${update.latestVersion} is ready to download.'),
              const SizedBox(height: 12),
              if (update.releaseNotes.trim().isNotEmpty) ...[
                Text(
                  'Release notes',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                SelectableText(update.releaseNotes),
              ] else
                const Text('Release notes are not available.'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await service.skipVersion(update.latestVersion);
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: const Text('Skip this version'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await launchUrl(
              update.downloadUrl,
              mode: LaunchMode.externalApplication,
            );
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          icon: const Icon(Icons.download_outlined),
          label: const Text('Download Update'),
        ),
      ],
    ),
  );
}
