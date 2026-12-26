import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/browser_models.dart';
import '../providers/browser_provider.dart';
import 'bookmarks_history_screen.dart';
import 'settings_screen.dart';
import 'extension_store_screen.dart';
import 'tabs_screen.dart';
import '../widgets/platform_webview.dart';
import '../services/app_update_service.dart';
import '../widgets/update_available_dialog.dart';

enum _BrowserCommand {
  newTab,
  incognito,
  closeTab,
  reload,
  focusAddress,
  history,
  bookmark,
}

class _BrowserCommandIntent extends Intent {
  const _BrowserCommandIntent(this.command);
  final _BrowserCommand command;
}

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});
  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _updateService = const AppUpdateService();
  final address = TextEditingController();
  final focus = FocusNode();
  final find = TextEditingController();
  bool findOpen = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 3), _checkForAppUpdate);
  }

  Future<void> _checkForAppUpdate() async {
    if (!mounted) return;
    try {
      final update = await _updateService.checkForUpdate();
      if (update != null && mounted) {
        await showUpdateAvailableDialog(context, update, _updateService);
      }
    } catch (_) {
      // Background update checks should never interrupt browsing.
    }
  }

  @override
  void dispose() {
    address.dispose();
    focus.dispose();
    find.dispose();
    super.dispose();
  }

  Future<void> go(String input) async {
    final browser = context.read<BrowserProvider>();
    final tab = browser.activeTab;
    if (tab == null) return;
    final url = browser.resolveInput(input);
    focus.unfocus();
    if (url == browser.startPage) {
      tab.url = url;
      setState(() {});
    } else if (tab.controller != null) {
      await tab.controller!.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    } else {
      browser.updatePage(tab, url: url, loading: true, progress: 0);
    }
  }

  Future<bool> back() async {
    final browser = context.read<BrowserProvider>();
    final tab = browser.activeTab;
    if (tab?.controller != null && await tab!.controller!.canGoBack()) {
      await tab.controller!.goBack();
      return false;
    }
    if (browser.tabs.length > 1) {
      browser.closeTab(browser.activeIndex);
      return false;
    }
    return true;
  }

  Future<void> menu(String action) async {
    final browser = context.read<BrowserProvider>();
    final tab = browser.activeTab;
    switch (action) {
      case 'New tab':
        browser.newTab();
      case 'Incognito tab':
        browser.newTab(incognito: true);
      case 'Bookmarks & history':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BookmarksHistoryScreen()),
        );
      case 'Settings':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );
      case 'Extensions':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ExtensionStoreScreen()),
        );
      case 'Find in page':
        setState(() => findOpen = true);
      case 'Share':
        if (tab != null && tab.url.startsWith('http')) {
          await SharePlus.instance.share(ShareParams(text: tab.url));
        }
      case 'Desktop site':
        if (tab != null) {
          tab.desktopMode = !tab.desktopMode;
          await tab.controller?.setSettings(
            settings: InAppWebViewSettings(
              userAgent: tab.desktopMode
                  ? 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
                  : null,
            ),
          );
          if (tab.url.startsWith('http')) await tab.controller?.reload();
          setState(() {});
        }
      case 'Downloads':
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Files save to Downloads when available.'),
            ),
          );
        }
    }
  }

  Future<void> download(DownloadStartRequest request) async {
    try {
      if (Platform.isAndroid && (await Permission.storage.status).isDenied) {
        await Permission.storage.request();
      }
      Directory? dir;
      try {
        dir = await getDownloadsDirectory();
      } catch (_) {
        dir = null;
      }
      dir ??= await getApplicationDocumentsDirectory();
      await dir.create(recursive: true);
      final uri = Uri.parse(request.url.toString());
      final client = HttpClient();
      final req = await client.getUrl(uri);
      final response = await req.close();
      final suggestedName = request.suggestedFilename?.isNotEmpty == true
          ? request.suggestedFilename!
          : (uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'download');
      final name = suggestedName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final file = File('${dir.path}${Platform.pathSeparator}$name');
      await response.pipe(file.openWrite());
      client.close();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Saved $name')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not download this file.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Consumer<BrowserProvider>(
    builder: (context, browser, _) {
      final tab = browser.activeTab;
      if (tab == null) return const SizedBox();
      if (!focus.hasFocus) {
        address.text = tab.url == browser.startPage ? '' : tab.url;
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 700;
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) async {
              if (!didPop && await back() && context.mounted) {
                await SystemNavigator.pop();
              }
            },
            child: Shortcuts(
              shortcuts: _shortcuts,
              child: Actions(
                actions: <Type, Action<Intent>>{
                  _BrowserCommandIntent: CallbackAction<_BrowserCommandIntent>(
                    onInvoke: (intent) {
                      _runCommand(intent.command, browser, tab);
                      return null;
                    },
                  ),
                },
                child: Scaffold(
                  body: SafeArea(
                    child: Column(
                      children: [
                        if (desktop) _desktopTabs(context, browser),
                        desktop
                            ? _desktopToolbar(context, browser, tab)
                            : _addressBar(context, browser, tab),
                        if (tab.loading)
                          LinearProgressIndicator(
                            value: tab.progress >= 100
                                ? null
                                : tab.progress / 100,
                            minHeight: 2,
                          ),
                        if (findOpen) _findBar(tab),
                        Expanded(
                          child: IndexedStack(
                            index: browser.activeIndex,
                            children: browser.tabs.map((item) {
                              if (item.url == browser.startPage) {
                                return _HomePage(onQuick: go);
                              }
                              return PlatformWebView(
                                tab: item,
                                javaScriptEnabled: browser.javaScriptEnabled,
                                adBlockEnabled: browser.adBlockEnabled,
                                userScripts: browser.scriptsFor(item.url),
                                onLoadStart: (controller, url) =>
                                    browser.updatePage(
                                      item,
                                      url: url?.toString(),
                                      loading: true,
                                      progress: 0,
                                    ),
                                onProgressChanged: (controller, progress) =>
                                    browser.updatePage(
                                      item,
                                      progress: progress,
                                      loading: progress < 100,
                                    ),
                                onLoadStop: (controller, url) async {
                                  String? title;
                                  try {
                                    title = await controller.getTitle();
                                  } catch (_) {
                                    title = null;
                                  }
                                  browser.updatePage(
                                    item,
                                    url: url?.toString(),
                                    title: title?.trim().isNotEmpty == true
                                        ? title
                                        : Uri.tryParse(url?.toString() ?? '')
                                                  ?.host ??
                                              'New tab',
                                    loading: false,
                                    progress: 100,
                                  );
                                },
                                onUpdateVisitedHistory: (controller, url, _) =>
                                    browser.updatePage(
                                      item,
                                      url: url?.toString(),
                                    ),
                                onDownloadStartRequest: (controller, request) =>
                                    download(request),
                                onPermissionRequest: _handleWebPermission,
                              );
                            }).toList(),
                          ),
                        ),
                        if (!desktop) _bottomBar(context, browser, tab),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  static final Map<ShortcutActivator, Intent> _shortcuts = {
    const SingleActivator(LogicalKeyboardKey.keyT, control: true):
        const _BrowserCommandIntent(_BrowserCommand.newTab),
    const SingleActivator(LogicalKeyboardKey.keyT, meta: true):
        const _BrowserCommandIntent(_BrowserCommand.newTab),
    const SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true):
        const _BrowserCommandIntent(_BrowserCommand.incognito),
    const SingleActivator(LogicalKeyboardKey.keyN, meta: true, shift: true):
        const _BrowserCommandIntent(_BrowserCommand.incognito),
    const SingleActivator(LogicalKeyboardKey.keyW, control: true):
        const _BrowserCommandIntent(_BrowserCommand.closeTab),
    const SingleActivator(LogicalKeyboardKey.keyW, meta: true):
        const _BrowserCommandIntent(_BrowserCommand.closeTab),
    const SingleActivator(LogicalKeyboardKey.keyR, control: true):
        const _BrowserCommandIntent(_BrowserCommand.reload),
    const SingleActivator(LogicalKeyboardKey.keyR, meta: true):
        const _BrowserCommandIntent(_BrowserCommand.reload),
    const SingleActivator(LogicalKeyboardKey.f5): const _BrowserCommandIntent(
      _BrowserCommand.reload,
    ),
    const SingleActivator(LogicalKeyboardKey.keyL, control: true):
        const _BrowserCommandIntent(_BrowserCommand.focusAddress),
    const SingleActivator(LogicalKeyboardKey.keyL, meta: true):
        const _BrowserCommandIntent(_BrowserCommand.focusAddress),
    const SingleActivator(LogicalKeyboardKey.keyH, control: true):
        const _BrowserCommandIntent(_BrowserCommand.history),
    const SingleActivator(LogicalKeyboardKey.keyH, meta: true):
        const _BrowserCommandIntent(_BrowserCommand.history),
    const SingleActivator(LogicalKeyboardKey.keyD, control: true):
        const _BrowserCommandIntent(_BrowserCommand.bookmark),
    const SingleActivator(LogicalKeyboardKey.keyD, meta: true):
        const _BrowserCommandIntent(_BrowserCommand.bookmark),
  };

  void _runCommand(
    _BrowserCommand command,
    BrowserProvider browser,
    BrowserTab tab,
  ) {
    switch (command) {
      case _BrowserCommand.newTab:
        browser.newTab();
      case _BrowserCommand.incognito:
        browser.newTab(incognito: true);
      case _BrowserCommand.closeTab:
        browser.closeTab(browser.activeIndex);
      case _BrowserCommand.reload:
        if (tab.controller != null) tab.controller!.reload();
      case _BrowserCommand.focusAddress:
        focus.requestFocus();
        address.selection = TextSelection(
          baseOffset: 0,
          extentOffset: address.text.length,
        );
      case _BrowserCommand.history:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const BookmarksHistoryScreen(initialTab: 1),
          ),
        );
      case _BrowserCommand.bookmark:
        browser.toggleBookmark(tab);
    }
  }

  Future<PermissionResponse?> _handleWebPermission(
    InAppWebViewController controller,
    PermissionRequest request,
  ) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.GRANT,
      );
    }
    final asksCamera =
        request.resources.contains(PermissionResourceType.CAMERA) ||
        request.resources.contains(
          PermissionResourceType.CAMERA_AND_MICROPHONE,
        );
    final asksMicrophone =
        request.resources.contains(PermissionResourceType.MICROPHONE) ||
        request.resources.contains(
          PermissionResourceType.CAMERA_AND_MICROPHONE,
        );
    final camera = asksCamera ? await Permission.camera.request() : null;
    final microphone = asksMicrophone
        ? await Permission.microphone.request()
        : null;
    if ((asksCamera && !(camera?.isGranted ?? false)) ||
        (asksMicrophone && !(microphone?.isGranted ?? false))) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.DENY,
      );
    }
    return PermissionResponse(
      resources: request.resources,
      action: PermissionResponseAction.GRANT,
    );
  }

  Widget _desktopTabs(BuildContext context, BrowserProvider browser) =>
      Container(
        height: 44,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Row(
          children: [
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: browser.tabs.length,
                itemBuilder: (context, index) {
                  final item = browser.tabs[index];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 0, 4),
                    child: Material(
                      color: index == browser.activeIndex
                          ? Theme.of(context).colorScheme.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => browser.selectTab(index),
                        child: SizedBox(
                          width: 190,
                          child: Row(
                            children: [
                              const SizedBox(width: 10),
                              _tabFavicon(item),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                iconSize: 16,
                                tooltip: 'Close tab',
                                onPressed: () => browser.closeTab(index),
                                icon: const Icon(Icons.close),
                              ),
                              const SizedBox(width: 2),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            IconButton(
              tooltip: 'New tab',
              onPressed: browser.newTab,
              icon: const Icon(Icons.add, size: 20),
            ),
            const SizedBox(width: 5),
          ],
        ),
      );

  Widget _tabFavicon(BrowserTab tab) {
    if (tab.incognito) return const Icon(Icons.visibility_off, size: 16);
    final uri = Uri.tryParse(tab.url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      return const Icon(Icons.language, size: 16);
    }
    return Image.network(
      '${uri.origin}/favicon.ico',
      width: 16,
      height: 16,
      errorBuilder: (_, _, _) => const Icon(Icons.language, size: 16),
    );
  }

  Widget _desktopToolbar(
    BuildContext context,
    BrowserProvider browser,
    BrowserTab tab,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: () => tab.controller?.goBack(),
          icon: const Icon(Icons.arrow_back),
        ),
        IconButton(
          tooltip: 'Forward',
          onPressed: () => tab.controller?.goForward(),
          icon: const Icon(Icons.arrow_forward),
        ),
        IconButton(
          tooltip: tab.loading ? 'Stop' : 'Reload',
          onPressed: () => tab.loading
              ? tab.controller?.stopLoading()
              : tab.controller?.reload(),
          icon: Icon(tab.loading ? Icons.close : Icons.refresh),
        ),
        IconButton(
          tooltip: 'Home',
          onPressed: () => browser.newTab(url: browser.startPage),
          icon: const Icon(Icons.home_outlined),
        ),
        Expanded(
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                const SizedBox(width: 14),
                Icon(
                  tab.url.startsWith('https')
                      ? Icons.lock_outline
                      : Icons.search,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: address,
                    focusNode: focus,
                    decoration: const InputDecoration(
                      hintText: 'Search or enter address',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 11),
                    ),
                    onTap: _selectAddress,
                    textInputAction: TextInputAction.go,
                    onSubmitted: go,
                  ),
                ),
                IconButton(
                  tooltip: browser.searchEngine == SearchEngine.perplexity
                      ? 'Switch to Google'
                      : 'Switch to Perplexity AI',
                  onPressed: () => browser.setEngine(
                    browser.searchEngine == SearchEngine.perplexity
                        ? SearchEngine.google
                        : SearchEngine.perplexity,
                  ),
                  onLongPress: () => _chooseSearchEngine(context, browser),
                  icon: const Icon(Icons.travel_explore, size: 20),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Bookmark',
          onPressed: () => browser.toggleBookmark(tab),
          icon: Icon(
            browser.isBookmarked(tab.url)
                ? Icons.bookmark
                : Icons.bookmark_border,
          ),
        ),
        IconButton(
          tooltip: 'Extensions',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ExtensionStoreScreen()),
          ),
          icon: const Icon(Icons.extension_outlined),
        ),
        IconButton(
          tooltip: 'Menu',
          onPressed: () => _showMenu(context),
          icon: const Icon(Icons.more_vert),
        ),
      ],
    ),
  );

  void _chooseSearchEngine(BuildContext context, BrowserProvider browser) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: SearchEngine.values
              .map(
                (engine) => ListTile(
                  title: Text('Search with ${engine.label}'),
                  onTap: () {
                    browser.setEngine(engine);
                    Navigator.pop(context);
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _showMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Wrap(
          children:
              [
                    'New tab',
                    'Incognito tab',
                    'Bookmarks & history',
                    'Extensions',
                    'Desktop site',
                    'Find in page',
                    'Share',
                    'Downloads',
                    'Settings',
                  ]
                  .map(
                    (action) => ListTile(
                      leading: Icon(_menuIcon(action)),
                      title: Text(action),
                      onTap: () {
                        Navigator.pop(context);
                        menu(action);
                      },
                    ),
                  )
                  .toList(),
        ),
      ),
    );
  }

  void _selectAddress() {
    address.selection = TextSelection(
      baseOffset: 0,
      extentOffset: address.text.length,
    );
  }

  Widget _addressBar(
    BuildContext context,
    BrowserProvider browser,
    BrowserTab tab,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: Row(
        children: [
          Icon(
            tab.incognito ? Icons.visibility_off : Icons.auto_awesome,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Icon(
                      tab.url.startsWith('https')
                          ? Icons.lock_outline
                          : Icons.search,
                      size: 19,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: address,
                      focusNode: focus,
                      decoration: const InputDecoration(
                        hintText: 'Search or enter address',
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onTap: _selectAddress,
                      textInputAction: TextInputAction.go,
                      onSubmitted: go,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Search with ${browser.searchEngine.label}',
                    icon: const Icon(Icons.travel_explore),
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      builder: (_) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: SearchEngine.values
                              .map(
                                (engine) => ListTile(
                                  title: Text('Search with ${engine.label}'),
                                  onTap: () {
                                    browser.setEngine(engine);
                                    Navigator.pop(context);
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Bookmark',
            onPressed: () => browser.toggleBookmark(tab),
            icon: Icon(
              browser.isBookmarked(tab.url)
                  ? Icons.bookmark
                  : Icons.bookmark_border,
            ),
          ),
        ],
      ),
    );
  }

  Widget _findBar(BrowserTab tab) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: find,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Find on page',
              isDense: true,
            ),
            onChanged: (value) => _findInPage(tab, query: value),
          ),
        ),
        IconButton(
          onPressed: () => _findInPage(tab, forward: false),
          icon: const Icon(Icons.keyboard_arrow_up),
        ),
        IconButton(
          onPressed: () => _findInPage(tab, forward: true),
          icon: const Icon(Icons.keyboard_arrow_down),
        ),
        IconButton(
          onPressed: () => setState(() => findOpen = false),
          icon: const Icon(Icons.close),
        ),
      ],
    ),
  );

  void _findInPage(BrowserTab tab, {String? query, bool forward = true}) {
    final controller = tab.findController;
    if (controller != null) {
      if (query != null) {
        controller.findAll(find: query);
      } else {
        controller.findNext(forward: forward);
      }
      return;
    }
    final text = query ?? find.text;
    if (text.isEmpty) {
      tab.controller?.evaluateJavascript(
        source: 'window.getSelection()?.removeAllRanges();',
      );
      return;
    }
    final encoded = jsonEncode(text);
    tab.controller?.evaluateJavascript(
      source:
          'window.find($encoded, false, ${!forward}, true, false, true, false);',
    );
  }

  Widget _bottomBar(
    BuildContext context,
    BrowserProvider browser,
    BrowserTab tab,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        top: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: .2),
        ),
      ),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: () => tab.controller?.goBack(),
          icon: const Icon(Icons.arrow_back),
        ),
        IconButton(
          tooltip: 'Forward',
          onPressed: () => tab.controller?.goForward(),
          icon: const Icon(Icons.arrow_forward),
        ),
        IconButton(
          tooltip: 'Home',
          onPressed: () => browser.newTab(url: browser.startPage),
          icon: const Icon(Icons.home_outlined),
        ),
        IconButton(
          tooltip: 'Tabs',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TabsScreen()),
          ),
          icon: Badge(
            label: Text('${browser.tabs.length}'),
            child: const Icon(Icons.tab),
          ),
        ),
        IconButton(
          tooltip: 'Menu',
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (_) => SafeArea(
              child: Wrap(
                children:
                    [
                          'New tab',
                          'Incognito tab',
                          'Bookmarks & history',
                          'Extensions',
                          'Desktop site',
                          'Find in page',
                          'Share',
                          'Downloads',
                          'Settings',
                        ]
                        .map(
                          (action) => ListTile(
                            leading: Icon(_menuIcon(action)),
                            title: Text(action),
                            onTap: () {
                              Navigator.pop(context);
                              menu(action);
                            },
                          ),
                        )
                        .toList(),
              ),
            ),
          ),
          icon: const Icon(Icons.more_vert),
        ),
      ],
    ),
  );

  IconData _menuIcon(String action) => switch (action) {
    'New tab' => Icons.add,
    'Incognito tab' => Icons.visibility_off,
    'Bookmarks & history' => Icons.bookmarks_outlined,
    'Extensions' => Icons.extension_outlined,
    'Desktop site' => Icons.desktop_windows,
    'Find in page' => Icons.search,
    'Share' => Icons.share,
    'Downloads' => Icons.download,
    _ => Icons.settings,
  };
}

class _HomePage extends StatelessWidget {
  const _HomePage({required this.onQuick});
  final ValueChanged<String> onQuick;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              Icons.auto_awesome,
              size: 40,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Nexora',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'A quieter way to explore.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 30),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children:
                [
                      ('Google', Icons.search, 'https://google.com'),
                      (
                        'DuckDuckGo',
                        Icons.shield_outlined,
                        'https://duckduckgo.com',
                      ),
                      ('Bing', Icons.public, 'https://bing.com'),
                      (
                        'Perplexity',
                        Icons.auto_awesome,
                        'https://perplexity.ai',
                      ),
                    ]
                    .map(
                      (item) => ActionChip(
                        avatar: Icon(item.$2, size: 18),
                        label: Text(item.$1),
                        onPressed: () => onQuick(item.$3),
                      ),
                    )
                    .toList(),
          ),
          const SizedBox(height: 18),
          Text(
            'Type a question or address in the bar above',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}
