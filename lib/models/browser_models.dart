import 'package:flutter_inappwebview/flutter_inappwebview.dart';

export 'browser_extension.dart';

enum SearchEngine { google, duckDuckGo, bing, perplexity }

enum AppThemeMode { system, light, dark }

extension SearchEngineInfo on SearchEngine {
  String get label => switch (this) {
    SearchEngine.google => 'Google',
    SearchEngine.duckDuckGo => 'DuckDuckGo',
    SearchEngine.bing => 'Bing',
    SearchEngine.perplexity => 'Perplexity AI',
  };
  String get searchUrl => switch (this) {
    SearchEngine.google => 'https://www.google.com/search?q=',
    SearchEngine.duckDuckGo => 'https://duckduckgo.com/?q=',
    SearchEngine.bing => 'https://www.bing.com/search?q=',
    SearchEngine.perplexity => 'https://www.perplexity.ai/search?q=',
  };
}

class BrowserTab {
  BrowserTab({
    required this.id,
    this.url = '',
    this.title = 'New tab',
    this.incognito = false,
  });
  final String id;
  String url;
  String title;
  final bool incognito;
  int progress = 0;
  bool loading = false;
  bool desktopMode = false;
  InAppWebViewController? controller;
  FindInteractionController? findController;
}

class Bookmark {
  const Bookmark({required this.title, required this.url});
  final String title;
  final String url;
  Map<String, dynamic> toJson() => {'title': title, 'url': url};
  factory Bookmark.fromJson(Map<String, dynamic> j) =>
      Bookmark(title: j['title'] ?? '', url: j['url'] ?? '');
}

class HistoryItem {
  const HistoryItem({
    required this.title,
    required this.url,
    required this.visitedAt,
  });
  final String title;
  final String url;
  final DateTime visitedAt;
  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'visitedAt': visitedAt.toIso8601String(),
  };
  factory HistoryItem.fromJson(Map<String, dynamic> j) => HistoryItem(
    title: j['title'] ?? '',
    url: j['url'] ?? '',
    visitedAt: DateTime.tryParse(j['visitedAt'] ?? '') ?? DateTime.now(),
  );
}
