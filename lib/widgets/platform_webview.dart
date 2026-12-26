import 'dart:io';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../models/browser_models.dart';

/// Uses the native InAppWebView where the plugin has a platform implementation.
/// Linux keeps the browser chrome and tab state available and can open pages in
/// the user's default browser without constructing an unsupported platform view.
class PlatformWebView extends StatelessWidget {
  const PlatformWebView({
    super.key,
    required this.tab,
    required this.javaScriptEnabled,
    required this.adBlockEnabled,
    required this.userScripts,
    required this.onLoadStart,
    required this.onProgressChanged,
    required this.onLoadStop,
    required this.onUpdateVisitedHistory,
    required this.onDownloadStartRequest,
    required this.onPermissionRequest,
  });

  final BrowserTab tab;
  final bool javaScriptEnabled;
  final bool adBlockEnabled;
  final List<UserScript> userScripts;
  final void Function(InAppWebViewController, WebUri?) onLoadStart;
  final void Function(InAppWebViewController, int) onProgressChanged;
  final Future<void> Function(InAppWebViewController, WebUri?) onLoadStop;
  final void Function(InAppWebViewController, WebUri?, bool?)
  onUpdateVisitedHistory;
  final Future<void> Function(InAppWebViewController, DownloadStartRequest)
  onDownloadStartRequest;
  final Future<PermissionResponse?> Function(
    InAppWebViewController,
    PermissionRequest,
  )?
  onPermissionRequest;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || Platform.isLinux) {
      return _LinuxFallback(url: tab.url);
    }

    return InAppWebView(
      key: ValueKey(tab.id),
      findInteractionController: Platform.isWindows
          ? null
          : tab.findController ??= FindInteractionController(),
      initialUrlRequest: URLRequest(url: WebUri(tab.url)),
      initialSettings: InAppWebViewSettings(
        incognito: tab.incognito,
        cacheEnabled: !tab.incognito,
        clearCache: tab.incognito,
        javaScriptEnabled: javaScriptEnabled,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        userAgent: tab.desktopMode
            ? 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
            : null,
        // The Windows WebView2 plugin does not map ContentBlockerActionType.
        // Avoid constructing its platform enum there; the other native
        // platforms keep the WebKit content blocker.
        contentBlockers: adBlockEnabled && !Platform.isWindows
            ? [_blocker]
            : [],
      ),
      initialUserScripts: UnmodifiableListView(userScripts),
      onWebViewCreated: (controller) => tab.controller = controller,
      onLoadStart: onLoadStart,
      onProgressChanged: onProgressChanged,
      onLoadStop: onLoadStop,
      onUpdateVisitedHistory: onUpdateVisitedHistory,
      onDownloadStartRequest: onDownloadStartRequest,
      onPermissionRequest: Platform.isWindows ? null : onPermissionRequest,
    );
  }

  static final ContentBlocker _blocker = ContentBlocker(
    trigger: ContentBlockerTrigger(
      urlFilter: '.*(doubleclick|googlesyndication|adservice|adsystem|adnxs|taboola|outbrain|tracking).*',
      resourceType: [
        ContentBlockerTriggerResourceType.SCRIPT,
        ContentBlockerTriggerResourceType.IMAGE,
      ],
    ),
    action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
  );
}

class _LinuxFallback extends StatelessWidget {
  const _LinuxFallback({required this.url});
  final String url;

  Future<void> _openExternally() async {
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) return;
    await Process.start('xdg-open', [uri.toString()]);
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.web_asset_off_outlined, size: 46),
            const SizedBox(height: 16),
            Text(
              'Embedded browsing is unavailable on Linux',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Open this page in your default browser. Your Nexora tabs, bookmarks, and settings remain available.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _openExternally,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open in default browser'),
            ),
          ],
        ),
      ),
    ),
  );
}
