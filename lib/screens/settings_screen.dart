import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';

import '../models/browser_models.dart';
import '../providers/browser_provider.dart';
import 'extension_store_screen.dart';
import '../services/app_update_service.dart';
import '../widgets/update_available_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Consumer<BrowserProvider>(
    builder: (context, browser, _) => Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          _section(context, 'Search'),
          ListTile(
            title: const Text('Default search engine'),
            subtitle: Text(browser.searchEngine.label),
            trailing: DropdownButton<SearchEngine>(
              value: browser.searchEngine,
              items: SearchEngine.values
                  .map(
                    (engine) => DropdownMenuItem(
                      value: engine,
                      child: Text(engine.label),
                    ),
                  )
                  .toList(),
              onChanged: (engine) {
                if (engine != null) browser.setEngine(engine);
              },
            ),
          ),
          ListTile(
            title: const Text('Homepage'),
            subtitle: Text(browser.homepage),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _edit(
              context,
              'Homepage URL',
              browser.homepage,
              browser.setHomepage,
            ),
          ),
          _section(context, 'Privacy & security'),
          SwitchListTile(
            title: const Text('Block ads and trackers'),
            subtitle: const Text('Filter common advertising domains'),
            value: browser.adBlockEnabled,
            onChanged: (enabled) {
              browser.setAdBlock(enabled);
              for (final tab in browser.tabs) {
                tab.controller?.setSettings(
                  settings: InAppWebViewSettings(
                    contentBlockers: enabled
                        ? [
                            ContentBlocker(
                              trigger: ContentBlockerTrigger(
                                urlFilter: '.*(doubleclick|googlesyndication|adservice|adsystem|adnxs|taboola|outbrain|tracking).*',
                                resourceType: [
                                  ContentBlockerTriggerResourceType.SCRIPT,
                                  ContentBlockerTriggerResourceType.IMAGE,
                                ],
                              ),
                              action: ContentBlockerAction(
                                type: ContentBlockerActionType.BLOCK,
                              ),
                            ),
                          ]
                        : [],
                  ),
                );
              }
            },
          ),
          SwitchListTile(
            title: const Text('JavaScript'),
            subtitle: const Text('Allow interactive websites'),
            value: browser.javaScriptEnabled,
            onChanged: (enabled) {
              browser.setJavaScript(enabled);
              for (final tab in browser.tabs) {
                tab.controller?.setSettings(
                  settings: InAppWebViewSettings(javaScriptEnabled: enabled),
                );
              }
            },
          ),
          ListTile(
            title: const Text('Clear browsing data'),
            subtitle: const Text('Clear history, cache and cookies'),
            leading: const Icon(Icons.delete_outline),
            onTap: () async {
              browser.clearHistory();
              await InAppWebViewController.clearAllCache();
              await CookieManager.instance().deleteAllCookies();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Browsing data cleared')),
                );
              }
            },
          ),
          _section(context, 'Appearance'),
          ListTile(
            title: const Text('App theme'),
            trailing: DropdownButton<AppThemeMode>(
              value: browser.themeMode,
              items: AppThemeMode.values
                  .map(
                    (mode) => DropdownMenuItem(
                      value: mode,
                      child: Text(
                        mode.name[0].toUpperCase() + mode.name.substring(1),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (mode) {
                if (mode != null) browser.setTheme(mode);
              },
            ),
          ),
          _section(context, 'App updates'),
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: const Text('Check for App Updates'),
            subtitle: FutureBuilder<String>(
              future: const AppUpdateService().installedVersion(),
              builder: (context, snapshot) => Text(
                snapshot.hasData
                    ? 'Current version ${snapshot.data}'
                    : 'Checking current version…',
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _checkForAppUpdates(context),
          ),
          _section(context, 'Extensions'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.tonalIcon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ExtensionStoreScreen()),
              ),
              icon: const Icon(Icons.storefront_outlined),
              label: const Text('Open Nexora Extensions'),
            ),
          ),
          ...browser.extensions.map(
            (extension) => SwitchListTile(
              title: Text(extension.name),
              subtitle: Text(
                extension.builtIn
                    ? 'Built-in userscript'
                    : '${extension.pattern} · ${extension.timing == ScriptTiming.documentStart ? 'Document start' : 'Document end'}',
              ),
              value: extension.enabled,
              onChanged: (_) => browser.toggleExtension(extension.id),
              secondary: extension.builtIn
                  ? const Icon(Icons.extension_outlined)
                  : IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => browser.removeExtension(extension.id),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.tonalIcon(
              onPressed: () => _addExtension(context, browser),
              icon: const Icon(Icons.add),
              label: const Text('Add custom script'),
            ),
          ),
        ],
      ),
    ),
  );

  static Future<void> _checkForAppUpdates(BuildContext context) async {
    const service = AppUpdateService();
    try {
      final update = await service.checkForUpdate();
      if (!context.mounted) return;
      if (update == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Nexora is up to date.')));
      } else {
        await showUpdateAvailableDialog(context, update, service);
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not check for updates: $error')),
      );
    }
  }

  static Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 20, 18, 6),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  static Future<void> _edit(
    BuildContext context,
    String title,
    String initial,
    ValueChanged<String> save,
  ) async {
    final controller = TextEditingController(text: initial);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'https://example.com'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              save(controller.text.trim());
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  static Future<void> _addExtension(
    BuildContext context,
    BrowserProvider browser,
  ) async {
    final name = TextEditingController();
    final pattern = TextEditingController(text: '*');
    final code = TextEditingController();
    var timing = ScriptTiming.documentEnd;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Add custom script'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  TextField(
                    controller: pattern,
                    decoration: const InputDecoration(
                      labelText: 'Target pattern',
                      hintText: '* or example.com',
                    ),
                  ),
                  DropdownButtonFormField<ScriptTiming>(
                    initialValue: timing,
                    decoration: const InputDecoration(labelText: 'Run at'),
                    items: const [
                      DropdownMenuItem(
                        value: ScriptTiming.documentStart,
                        child: Text('Document start'),
                      ),
                      DropdownMenuItem(
                        value: ScriptTiming.documentEnd,
                        child: Text('Document end'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => timing = value);
                    },
                  ),
                  TextField(
                    controller: code,
                    minLines: 5,
                    maxLines: 9,
                    decoration: const InputDecoration(
                      labelText: 'JavaScript or CSS',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty || code.text.trim().isEmpty) {
                  return;
                }
                browser.addExtension(
                  BrowserExtension(
                    id: DateTime.now().microsecondsSinceEpoch.toString(),
                    name: name.text.trim(),
                    targetHosts: pattern.text.trim().isEmpty
                        ? const ['*']
                        : pattern.text
                              .split(',')
                              .map((value) => value.trim())
                              .toList(),
                    jsCode: code.text,
                    runAt: timing,
                    isEnabled: true,
                  ),
                );
                Navigator.pop(context);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    pattern.dispose();
    code.dispose();
  }
}
