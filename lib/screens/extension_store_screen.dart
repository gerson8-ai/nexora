import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/browser_extension.dart';
import '../providers/browser_provider.dart';
import '../services/extension_store_service.dart';

class ExtensionStoreScreen extends StatefulWidget {
  const ExtensionStoreScreen({super.key});

  @override
  State<ExtensionStoreScreen> createState() => _ExtensionStoreScreenState();
}

class _ExtensionStoreScreenState extends State<ExtensionStoreScreen> {
  final _service = ExtensionStoreService();
  final _search = TextEditingController();
  final _url = TextEditingController();
  final _repo = TextEditingController();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _hosts = TextEditingController(text: '*');
  final _js = TextEditingController();
  final _css = TextEditingController();
  List<BrowserExtension> _catalog = ExtensionStoreService.curatedCatalog;
  String _category = 'All';
  String _query = '';
  bool _loadingCatalog = false;
  bool _installing = false;
  String? _installingId;
  ScriptTiming _runAt = ScriptTiming.documentEnd;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
    _loadRepository();
  }

  @override
  void dispose() {
    _service.close();
    _search.dispose();
    _url.dispose();
    _repo.dispose();
    _name.dispose();
    _description.dispose();
    _hosts.dispose();
    _js.dispose();
    _css.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() => _loadingCatalog = true);
    final result = await _service.fetchCatalog();
    if (!mounted) return;
    setState(() {
      _catalog = result;
      _loadingCatalog = false;
    });
  }

  Future<void> _loadRepository() async {
    _repo.text = await _service.getRepositoryUrl();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _install(BrowserExtension extension) async {
    final browser = context.read<BrowserProvider>();
    setState(() {
      _installing = true;
      _installingId = extension.id;
    });
    try {
      var ready = extension;
      if (extension.downloadUrl?.isNotEmpty == true &&
          extension.jsCode.isEmpty &&
          extension.cssCode.isEmpty) {
        ready = await _service.fetchExtension(extension.downloadUrl!);
      }
      browser.addExtension(ready.copyWith(isEnabled: true, isBuiltIn: false));
      _message('${ready.name} installed and enabled.');
    } catch (error) {
      _message('Install failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _installing = false;
          _installingId = null;
        });
      }
    }
  }

  Future<void> _installUrl() async {
    setState(() => _installing = true);
    try {
      final extension = await _service.fetchExtension(_url.text);
      if (!mounted) return;
      context.read<BrowserProvider>().addExtension(
        extension.copyWith(isEnabled: true),
      );
      _url.clear();
      _message('${extension.name} installed and enabled.');
    } catch (error) {
      _message('Could not install extension: $error');
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _importFile() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['js', 'json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes =
          file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) {
        throw const FormatException('Could not read this file.');
      }
      final extension = _service.parseExtensionText(
        utf8.decode(bytes),
        sourceName: file.name,
      );
      if (!mounted) return;
      context.read<BrowserProvider>().addExtension(
        extension.copyWith(isEnabled: true),
      );
      _message('${extension.name} imported and enabled.');
    } catch (error) {
      _message('Could not import extension: $error');
    }
  }

  Future<void> _saveRepository() async {
    await _service.setRepositoryUrl(_repo.text);
    await _loadCatalog();
    _message('Extension repository saved.');
  }

  Future<void> _editExtension(BrowserExtension extension) async {
    _name.text = extension.name;
    _description.text = extension.description;
    _hosts.text = extension.targetHosts.join(', ');
    _js.text = extension.jsCode;
    _css.text = extension.cssCode;
    _runAt = extension.runAt;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Edit ${extension.name}'),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  TextField(
                    controller: _description,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  TextField(
                    controller: _hosts,
                    decoration: const InputDecoration(
                      labelText: 'Target hosts',
                    ),
                  ),
                  DropdownButtonFormField<ScriptTiming>(
                    initialValue: _runAt,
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
                      if (value != null) setDialogState(() => _runAt = value);
                    },
                  ),
                  TextField(
                    controller: _js,
                    minLines: 5,
                    maxLines: 10,
                    decoration: const InputDecoration(labelText: 'JavaScript'),
                  ),
                  TextField(
                    controller: _css,
                    minLines: 3,
                    maxLines: 7,
                    decoration: const InputDecoration(
                      labelText: 'Optional CSS',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      final browser = context.read<BrowserProvider>();
      final edited = extension.copyWith(
        name: _name.text.trim(),
        description: _description.text.trim(),
        targetHosts: _hosts.text
            .split(',')
            .map((host) => host.trim())
            .where((host) => host.isNotEmpty)
            .toList(),
        jsCode: _js.text,
        cssCode: _css.text,
        runAt: _runAt,
        isEnabled: true,
      );
      if (browser.isExtensionInstalled(extension.id)) {
        browser.updateExtension(edited);
      } else {
        browser.addExtension(edited);
      }
    }
  }

  Future<void> _createCustom() async {
    _name.clear();
    _description.clear();
    _hosts.text = '*';
    _js.clear();
    _css.clear();
    _runAt = ScriptTiming.documentEnd;
    final draft = BrowserExtension(
      id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
      name: '',
    );
    await _editExtension(draft);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Nexora Extensions'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Installed', icon: Icon(Icons.extension_outlined)),
            Tab(text: 'Discover', icon: Icon(Icons.storefront_outlined)),
            Tab(text: 'Install', icon: Icon(Icons.file_download_outlined)),
          ],
        ),
      ),
      body: TabBarView(
        children: [_installedTab(), _discoverTab(), _importTab()],
      ),
    ),
  );

  Widget _installedTab() => Consumer<BrowserProvider>(
    builder: (context, browser, _) {
      if (browser.extensions.isEmpty) {
        return const Center(child: Text('No extensions installed yet.'));
      }
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ...browser.extensions.map(
            (extension) => Card(
              child: ListTile(
                leading: _icon(extension.iconName),
                title: Text(extension.name),
                subtitle: Text(
                  '${extension.author} · v${extension.version}\n${extension.description}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Switch(
                      value: extension.isEnabled,
                      onChanged: (_) => browser.toggleExtension(extension.id),
                    ),
                    IconButton(
                      tooltip: 'Configure',
                      onPressed: () => _editExtension(extension),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Uninstall',
                      onPressed: extension.isBuiltIn
                          ? null
                          : () => browser.removeExtension(extension.id),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _createCustom,
            icon: const Icon(Icons.code),
            label: const Text('Create custom script'),
          ),
        ],
      );
    },
  );

  Widget _discoverTab() => Consumer<BrowserProvider>(
    builder: (context, browser, _) {
      final items = _catalog.where((extension) {
        final matchesCategory =
            _category == 'All' || extension.category == _category;
        final text =
            '${extension.name} ${extension.author} ${extension.description}'
                .toLowerCase();
        return matchesCategory && text.contains(_query.toLowerCase());
      }).toList();
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search extensions',
                suffixIcon: IconButton(
                  onPressed: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  icon: const Icon(Icons.clear),
                ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children:
                  [
                        'All',
                        'Privacy',
                        'Appearance',
                        'Productivity',
                        'Media',
                        'Developer',
                      ]
                      .map(
                        (category) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(category),
                            selected: _category == category,
                            onSelected: (_) =>
                                setState(() => _category = category),
                          ),
                        ),
                      )
                      .toList(),
            ),
          ),
          if (_loadingCatalog) const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: items.map((extension) {
                final installedExtension = browser.extensions
                    .where((item) => item.id == extension.id)
                    .firstOrNull;
                final installed = installedExtension != null;
                final hasUpdate =
                    installed &&
                    installedExtension.version != extension.version;
                final isThisInstalling = _installingId == extension.id;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _icon(extension.iconName),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                extension.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Chip(label: Text(extension.category)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${extension.author} · v${extension.version}',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(extension.description),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: _installing || (installed && !hasUpdate)
                                ? null
                                : () => _install(extension),
                            icon: isThisInstalling
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    hasUpdate
                                        ? Icons.system_update_alt
                                        : installed
                                        ? Icons.check
                                        : Icons.download,
                                  ),
                            label: Text(
                              hasUpdate
                                  ? 'Update'
                                  : installed
                                  ? 'Installed ✓'
                                  : 'Get / Download',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          TextButton.icon(
            onPressed: _loadingCatalog ? null : _loadCatalog,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh store'),
          ),
        ],
      );
    },
  );

  Widget _importTab() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Install from URL', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      TextField(
        controller: _url,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          hintText: 'https://example.com/extension.user.js',
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: _installing ? null : _installUrl,
        icon: _installing
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.download),
        label: const Text('Download & Install'),
      ),
      const SizedBox(height: 20),
      OutlinedButton.icon(
        onPressed: _importFile,
        icon: const Icon(Icons.folder_open),
        label: const Text('Import .js or .nexora.json file'),
      ),
      const Divider(height: 32),
      Text(
        'Remote catalog URL',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _repo,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          hintText: 'https://example.com/extensions.json',
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _saveRepository,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Save repository'),
      ),
      const Divider(height: 32),
      Text(
        'Create a custom extension',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      const Text(
        'Write JavaScript and optional CSS, then choose the sites where it runs.',
      ),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        onPressed: _createCustom,
        icon: const Icon(Icons.code),
        label: const Text('Open script editor'),
      ),
    ],
  );

  Widget _icon(String name) {
    final icons = <String, IconData>{
      'dark_mode': Icons.dark_mode_outlined,
      'skip_next': Icons.skip_next,
      'cookie': Icons.cookie_outlined,
      'chrome_reader_mode': Icons.chrome_reader_mode,
      'content_copy': Icons.content_copy,
      'image': Icons.image_outlined,
      'translate': Icons.translate,
      'format_size': Icons.format_size,
      'code': Icons.code,
    };
    return Icon(icons[name] ?? Icons.extension_outlined);
  }
}
