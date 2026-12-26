import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/browser_models.dart';

class BrowserProvider extends ChangeNotifier {
  BrowserProvider() {
    _load();
  }
  final List<BrowserTab> tabs = [];
  final List<Bookmark> bookmarks = [];
  final List<HistoryItem> history = [];
  final List<BrowserExtension> extensions = [];
  int activeIndex = 0;
  SearchEngine searchEngine = SearchEngine.google;
  AppThemeMode themeMode = AppThemeMode.system;
  String homepage = 'https://www.google.com';
  bool adBlockEnabled = true;
  bool javaScriptEnabled = true;
  bool get isIncognito => tabs.isNotEmpty && tabs[activeIndex].incognito;
  BrowserTab? get activeTab => tabs.isEmpty ? null : tabs[activeIndex];

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    searchEngine = SearchEngine.values.firstWhere(
      (e) => e.name == p.getString('engine'),
      orElse: () => SearchEngine.google,
    );
    themeMode = AppThemeMode.values.firstWhere(
      (e) => e.name == p.getString('theme'),
      orElse: () => AppThemeMode.system,
    );
    homepage = p.getString('homepage') ?? homepage;
    adBlockEnabled = p.getBool('adBlock') ?? true;
    javaScriptEnabled = p.getBool('javascript') ?? true;
    try {
      bookmarks.addAll(
        (jsonDecode(p.getString('bookmarks') ?? '[]') as List).map(
          (e) => Bookmark.fromJson(e),
        ),
      );
    } catch (_) {}
    try {
      history.addAll(
        (jsonDecode(p.getString('history') ?? '[]') as List).map(
          (e) => HistoryItem.fromJson(e),
        ),
      );
    } catch (_) {}
    try {
      extensions.addAll(
        (jsonDecode(p.getString('extensions') ?? '[]') as List).map(
          (e) => BrowserExtension.fromJson(e),
        ),
      );
    } catch (_) {}
    if (extensions.isEmpty) extensions.addAll(_builtIns);
    if (tabs.isEmpty) newTab();
    notifyListeners();
  }

  List<BrowserExtension> get _builtIns => [
    const BrowserExtension(
      id: 'dark',
      name: 'Force dark websites',
      description: 'Apply a dark color treatment to bright pages.',
      category: 'Appearance',
      targetHosts: ['*'],
      jsCode: "document.documentElement.style.filter='invert(1) hue-rotate(180deg)'; document.querySelectorAll('img,video').forEach(e=>e.style.filter='invert(1) hue-rotate(180deg)');",
      isEnabled: false,
      isBuiltIn: true,
    ),
    const BrowserExtension(
      id: 'clean',
      name: 'Ad and popup cleaner',
      description: 'Remove common ad containers and popups.',
      category: 'Privacy',
      targetHosts: ['*'],
      jsCode: "document.querySelectorAll('[id*=ad i],[class*=ad i],.popup,.pop-up').forEach(e=>e.remove());",
      isEnabled: false,
      isBuiltIn: true,
    ),
    const BrowserExtension(
      id: 'reader',
      name: 'Reader mode',
      description: 'Center the main page content for distraction-free reading.',
      category: 'Productivity',
      targetHosts: ['*'],
      jsCode: "document.body.style.maxWidth='760px'; document.body.style.margin='32px auto'; document.body.style.lineHeight='1.7';",
      isEnabled: false,
      isBuiltIn: true,
    ),
    const BrowserExtension(
      id: 'cookies',
      name: 'Dismiss cookie banners',
      description: 'Dismiss common cookie prompts using a reject or necessary-only choice.',
      category: 'Privacy',
      targetHosts: ['*'],
      jsCode: "document.querySelectorAll('button').forEach(b=>{if(/reject|decline|necessary only/i.test(b.innerText)) b.click()});",
      isEnabled: false,
      isBuiltIn: true,
    ),
  ];
  void _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('engine', searchEngine.name);
    await p.setString('theme', themeMode.name);
    await p.setString('homepage', homepage);
    await p.setBool('adBlock', adBlockEnabled);
    await p.setBool('javascript', javaScriptEnabled);
    await p.setString(
      'bookmarks',
      jsonEncode(bookmarks.map((e) => e.toJson()).toList()),
    );
    await p.setString(
      'history',
      jsonEncode(history.map((e) => e.toJson()).toList()),
    );
    await p.setString(
      'extensions',
      jsonEncode(extensions.map((e) => e.toJson()).toList()),
    );
  }

  String get startPage => 'nexora://home';
  void newTab({bool incognito = false, String? url}) {
    tabs.add(
      BrowserTab(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        url: url ?? startPage,
        incognito: incognito,
      ),
    );
    activeIndex = tabs.length - 1;
    notifyListeners();
  }

  void selectTab(int i) {
    if (i >= 0 && i < tabs.length) {
      activeIndex = i;
      notifyListeners();
    }
  }

  void closeTab(int i) {
    if (tabs.length <= 1) {
      tabs[0] = BrowserTab(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
      );
      activeIndex = 0;
    } else {
      tabs.removeAt(i);
      activeIndex = activeIndex.clamp(0, tabs.length - 1);
    }
    notifyListeners();
  }

  void closeAll() {
    tabs.clear();
    newTab();
  }

  void updatePage(
    BrowserTab tab, {
    String? url,
    String? title,
    int? progress,
    bool? loading,
  }) {
    tab.url = url ?? tab.url;
    tab.title = title ?? tab.title;
    tab.progress = progress ?? tab.progress;
    tab.loading = loading ?? tab.loading;
    if (!tab.incognito && url != null && url.startsWith('http')) {
      history.removeWhere((h) => h.url == url);
      history.insert(
        0,
        HistoryItem(title: tab.title, url: url, visitedAt: DateTime.now()),
      );
      if (history.length > 500) history.removeLast();
      _save();
    }
    notifyListeners();
  }

  String resolveInput(String text) {
    final q = text.trim();
    if (q.isEmpty) return homepage;
    final uri = Uri.tryParse(q);
    if (uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https')) {
      return q;
    }
    if (!q.contains(' ') && q.contains('.') && !q.startsWith('.')) {
      return 'https://$q';
    }
    return '${searchEngine.searchUrl}${Uri.encodeComponent(q)}';
  }

  void toggleBookmark(BrowserTab tab) {
    if (tab.url.isEmpty || tab.url == startPage) return;
    final i = bookmarks.indexWhere((b) => b.url == tab.url);
    if (i >= 0) {
      bookmarks.removeAt(i);
    } else {
      bookmarks.insert(0, Bookmark(title: tab.title, url: tab.url));
    }
    _save();
    notifyListeners();
  }

  bool isBookmarked(String url) => bookmarks.any((b) => b.url == url);
  void removeBookmark(Bookmark b) {
    bookmarks.remove(b);
    _save();
    notifyListeners();
  }

  void removeHistory(HistoryItem h) {
    history.remove(h);
    _save();
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    _save();
    notifyListeners();
  }

  void setEngine(SearchEngine e) {
    searchEngine = e;
    _save();
    notifyListeners();
  }

  void setTheme(AppThemeMode e) {
    themeMode = e;
    _save();
    notifyListeners();
  }

  void setHomepage(String v) {
    homepage = v;
    _save();
    notifyListeners();
  }

  void setAdBlock(bool v) {
    adBlockEnabled = v;
    _save();
    notifyListeners();
  }

  void setJavaScript(bool v) {
    javaScriptEnabled = v;
    _save();
    notifyListeners();
  }

  void toggleExtension(String id) {
    final i = extensions.indexWhere((e) => e.id == id);
    if (i >= 0) {
      final e = extensions[i];
      extensions[i] = e.copyWith(isEnabled: !e.isEnabled);
      _save();
      refreshExtensionScripts();
      notifyListeners();
    }
  }

  void addExtension(BrowserExtension e) {
    extensions.removeWhere((installed) => installed.id == e.id);
    extensions.add(e);
    _save();
    refreshExtensionScripts();
    notifyListeners();
  }

  void updateExtension(BrowserExtension extension) {
    final index = extensions.indexWhere((item) => item.id == extension.id);
    if (index < 0) return;
    extensions[index] = extension;
    _save();
    refreshExtensionScripts();
    notifyListeners();
  }

  bool isExtensionInstalled(String id) =>
      extensions.any((extension) => extension.id == id);

  void removeExtension(String id) {
    extensions.removeWhere((e) => e.id == id && !e.builtIn);
    _save();
    refreshExtensionScripts();
    notifyListeners();
  }

  Future<void> refreshExtensionScripts() async {
    for (final tab in tabs) {
      final controller = tab.controller;
      if (controller == null) continue;
      await controller.removeAllUserScripts();
      await controller.addUserScripts(userScripts: scriptsFor(tab.url));
      if (tab.url.startsWith('http')) await controller.reload();
    }
  }

  List<UserScript> scriptsFor(String url) => extensions
      .where(
        (extension) =>
            extension.isEnabled && _matchesHost(extension.targetHosts, url),
      )
      .map(
        (extension) => UserScript(
          source: _scriptSource(extension),
          injectionTime: extension.runAt == ScriptTiming.documentStart
              ? UserScriptInjectionTime.AT_DOCUMENT_START
              : UserScriptInjectionTime.AT_DOCUMENT_END,
          forMainFrameOnly: false,
        ),
      )
      .toList();

  bool _matchesHost(List<String> patterns, String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    for (final rawPattern in patterns) {
      var pattern = rawPattern.trim().toLowerCase();
      if (pattern.isEmpty || pattern == '*') return true;
      pattern = pattern.replaceFirst(RegExp(r'^https?://'), '');
      pattern = pattern.replaceFirst(RegExp(r'^\*://'), '');
      pattern = pattern.split('/').first;
      pattern = pattern.replaceFirst(RegExp(r'^\*\.'), '');
      if (pattern.isNotEmpty &&
          (host == pattern || host.endsWith('.$pattern'))) {
        return true;
      }
    }
    return false;
  }

  String _scriptSource(BrowserExtension extension) {
    final css = extension.cssCode.trim();
    final styleScript = css.isEmpty
        ? ''
        : "(() => { const add = () => { if (document.getElementById('nexora-ext-${extension.id}')) return; const s = document.createElement('style'); s.id = 'nexora-ext-${extension.id}'; s.textContent = ${jsonEncode(css)}; (document.head || document.documentElement).appendChild(s); }; if (document.documentElement) add(); else document.addEventListener('DOMContentLoaded', add, {once:true}); })();";
    return [
      styleScript,
      extension.jsCode,
    ].where((source) => source.isNotEmpty).join('\n');
  }
}
