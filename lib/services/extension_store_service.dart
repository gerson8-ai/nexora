import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/browser_extension.dart';

class ExtensionStoreService {
  ExtensionStoreService({http.Client? client})
    : _client = client ?? http.Client();
  static const repositoryPreferenceKey = 'nexora.extensionRepositoryUrl';
  final http.Client _client;

  void close() => _client.close();

  Future<String> getRepositoryUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(repositoryPreferenceKey) ?? '';
  }

  Future<void> setRepositoryUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(repositoryPreferenceKey, url.trim());
  }

  Future<List<BrowserExtension>> fetchCatalog({String? repositoryUrl}) async {
    final catalog = <String, BrowserExtension>{
      for (final extension in curatedCatalog) extension.id: extension,
    };
    final url = (repositoryUrl ?? await getRepositoryUrl()).trim();
    final uri = Uri.tryParse(url);
    if (url.isEmpty || uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      return catalog.values.toList();
    }
    try {
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return catalog.values.toList();
      final decoded = jsonDecode(response.body);
      final entries = decoded is List
          ? decoded
          : decoded is Map<String, dynamic> && decoded['extensions'] is List
          ? decoded['extensions'] as List
          : const [];
      for (final entry in entries) {
        if (entry is Map<String, dynamic>) {
          final extension = BrowserExtension.fromJson(entry);
          if (extension.id.isNotEmpty && extension.name.isNotEmpty) {
            catalog[extension.id] = extension.copyWith(isBuiltIn: false);
          }
        }
      }
    } catch (_) {
      // The curated catalog is always available offline.
    }
    return catalog.values.toList();
  }

  Future<BrowserExtension> fetchExtension(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      throw const FormatException('Enter a valid HTTP or HTTPS extension URL.');
    }
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException('Download failed (HTTP ${response.statusCode}).');
    }
    final sourceName = uri.pathSegments.isEmpty ? null : uri.pathSegments.last;
    return parseExtensionText(
      response.body,
      sourceName: sourceName,
      sourceUrl: uri.toString(),
    );
  }

  BrowserExtension parseExtensionText(
    String source, {
    String? sourceName,
    String? sourceUrl,
  }) {
    final trimmed = source.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('The extension file is empty.');
    }
    if (trimmed.startsWith('{')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'The Nexora extension JSON must be an object.',
        );
      }
      final extension = BrowserExtension.fromJson(decoded);
      if (extension.jsCode.trim().isEmpty && extension.cssCode.trim().isEmpty) {
        throw const FormatException(
          'The extension has no JavaScript or CSS payload.',
        );
      }
      return extension.copyWith(
        id: extension.id.isEmpty
            ? _idFor(sourceUrl ?? sourceName ?? source)
            : extension.id,
        downloadUrl: sourceUrl ?? extension.downloadUrl,
        isBuiltIn: false,
      );
    }
    final metadata = _userscriptMetadata(trimmed);
    final body = _stripUserscriptHeader(trimmed);
    if (body.trim().isEmpty) {
      throw const FormatException('No executable JavaScript was found.');
    }
    final hosts = [...?metadata['match'], ...?metadata['include']];
    return BrowserExtension(
      id: _idFor(sourceUrl ?? sourceName ?? source),
      name:
          metadata['name']?.firstOrNull ??
          _fileBaseName(sourceName) ??
          'Imported userscript',
      description:
          metadata['description']?.firstOrNull ?? 'Imported userscript',
      version: metadata['version']?.firstOrNull ?? '1.0.0',
      author: metadata['author']?.firstOrNull ?? 'Imported',
      category: 'Productivity',
      iconName: 'code',
      targetHosts: hosts.isEmpty ? const ['*'] : hosts,
      runAt:
          (metadata['run-at']?.firstOrNull ?? '').toLowerCase().contains(
            'start',
          )
          ? ScriptTiming.documentStart
          : ScriptTiming.documentEnd,
      jsCode: body,
      isEnabled: false,
      downloadUrl: sourceUrl,
    );
  }

  static Map<String, List<String>> _userscriptMetadata(String source) {
    final start = source.indexOf('==UserScript==');
    final end = source.indexOf('==/UserScript==');
    if (start < 0 || end < start) return const {};
    final header = source.substring(start + 14, end);
    final result = <String, List<String>>{};
    for (final line in header.split(RegExp(r'\r?\n'))) {
      final match = RegExp(r'^\s*//\s*@([\w-]+)\s+(.+?)\s*$').firstMatch(line);
      if (match == null) continue;
      result
          .putIfAbsent(match.group(1)!.toLowerCase(), () => [])
          .add(match.group(2)!.trim());
    }
    return result;
  }

  static String _stripUserscriptHeader(String source) {
    final start = source.indexOf('==UserScript==');
    final end = source.indexOf('==/UserScript==');
    if (start < 0 || end < start) return source;
    final afterHeader = source.indexOf('\n', end);
    return afterHeader < 0 ? '' : source.substring(afterHeader + 1);
  }

  static String? _fileBaseName(String? sourceName) {
    if (sourceName == null || sourceName.isEmpty) return null;
    return sourceName
        .split('/')
        .last
        .replaceFirst(
          RegExp(r'\.(user\.js|js|nexora\.json)$', caseSensitive: false),
          '',
        );
  }

  static String _idFor(String value) => 'import-${value.hashCode.abs()}';

  static const List<BrowserExtension> curatedCatalog = [
    BrowserExtension(
      id: 'store-dark-reader',
      name: 'Universal Dark Reader',
      description: 'Applies a comfortable dark palette to bright websites.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Appearance',
      iconName: 'dark_mode',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentStart,
      cssCode: 'html { background: #17191d !important; filter: invert(0.88) hue-rotate(180deg) !important; } img, video, canvas, iframe { filter: invert(0.88) hue-rotate(180deg) !important; }',
    ),
    BrowserExtension(
      id: 'store-youtube-skipper',
      name: 'YouTube Ad & Sponsor Skipper',
      description: 'Skips available YouTube video ads and SponsorBlock-marked segments, and hides common banner overlays.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Media',
      iconName: 'skip_next',
      targetHosts: ['youtube.com'],
      runAt: ScriptTiming.documentEnd,
      jsCode: r'''(() => { if (window.__nexoraYtSkip) return; window.__nexoraYtSkip = true; const skip = () => { document.querySelectorAll('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button').forEach(b => b.click()); const v = document.querySelector('video'); const id = new URL(location.href).searchParams.get('v'); if (!v || !id || v.__nexoraSponsorBound) return; v.__nexoraSponsorBound = true; const cats = encodeURIComponent(JSON.stringify(['sponsor','selfpromo','interaction','intro','outro','preview','music_offtopic'])); fetch('https://sponsor.ajay.app/api/skipSegments?videoID=' + encodeURIComponent(id) + '&categories=' + cats).then(r => r.ok ? r.json() : []).then(items => { const segments = (items || []).flatMap(x => x.segment ? [x.segment] : []); const check = () => { const s = segments.find(x => v.currentTime >= x[0] && v.currentTime < x[1]); if (s) v.currentTime = s[1] + 0.05; }; v.addEventListener('timeupdate', check); }).catch(() => {}); }; skip(); new MutationObserver(skip).observe(document.documentElement, {childList:true,subtree:true}); })();''',
      cssCode: '.ytp-ad-overlay-container, .ytp-ad-player-overlay, .ytp-ad-image-overlay, ytd-display-ad-renderer, ytd-promoted-sparkles-web-renderer { display:none !important; }',
    ),
    BrowserExtension(
      id: 'store-cookie-dismiss',
      name: 'Cookie Banner Auto-Dismisser',
      description: 'Chooses reject or necessary-only options when cookie prompts offer them, then hides common banners.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Privacy',
      iconName: 'cookie',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentEnd,
      jsCode: r'''(() => { const run = () => { const reject = /reject|decline|necessary only|essential only|only necessary|拒否|拒绝|拒絕/i; document.querySelectorAll('button,[role=button],input[type=button]').forEach(b => { const label = (b.innerText || b.value || b.getAttribute('aria-label') || '').trim(); if (label && reject.test(label) && b.offsetParent) b.click(); }); document.querySelectorAll('[id*="cookie" i],[class*="cookie" i],[id*="consent" i],[class*="consent" i]').forEach(el => { if (el.getBoundingClientRect().height > 35 && el.getBoundingClientRect().height < innerHeight * .45) el.style.setProperty('display','none','important'); }); }; run(); new MutationObserver(run).observe(document.documentElement,{childList:true,subtree:true}); })();''',
    ),
    BrowserExtension(
      id: 'store-clean-reader',
      name: 'Clean Reader View',
      description: 'Hides common sidebars, popups, sticky ads, and centers article content.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Productivity',
      iconName: 'chrome_reader_mode',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentEnd,
      cssCode: 'aside, [role="complementary"], [class*="sidebar" i], [id*="sidebar" i], [class*="popup" i], [class*="modal-ad" i], [class*="sticky-ad" i], [class*="newsletter" i] { display:none !important; } article, main, [role="main"] { max-width: 900px !important; margin-left:auto !important; margin-right:auto !important; }',
    ),
    BrowserExtension(
      id: 'store-copy-unlocker',
      name: 'Right-Click & Copy Unlocker',
      description: 'Restores text selection, copy, and the context menu on restrictive pages.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Productivity',
      iconName: 'content_copy',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentStart,
      jsCode: r'''(() => { const unlock = () => { document.querySelectorAll('*').forEach(el => { el.oncontextmenu = null; el.oncopy = null; el.onselectstart = null; el.onmousedown = null; el.style.setProperty('user-select','text','important'); el.style.setProperty('-webkit-user-select','text','important'); }); for (const name of ['contextmenu','copy','selectstart']) { document.addEventListener(name, e => e.stopImmediatePropagation(), true); } }; unlock(); new MutationObserver(unlock).observe(document.documentElement,{childList:true,subtree:true}); })();''',
      cssCode: '* { -webkit-user-select: text !important; user-select: text !important; }',
    ),
    BrowserExtension(
      id: 'store-image-helper',
      name: 'Image Downloader Helper',
      description: 'Adds a small save control when hovering over page images.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Media',
      iconName: 'image',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentEnd,
      jsCode: r'''(() => { if (window.__nexoraImageHelper) return; window.__nexoraImageHelper = true; const wire = img => { if (img.dataset.nexoraSave) return; img.dataset.nexoraSave = '1'; img.addEventListener('mouseenter', () => { const box = img.getBoundingClientRect(); if (!box.width || !box.height) return; let b = document.getElementById('nexora-save-image'); if (!b) { b = document.createElement('button'); b.id = 'nexora-save-image'; b.textContent = 'Save image'; b.style.cssText = 'position:fixed;z-index:2147483647;padding:8px 12px;border:0;border-radius:9px;background:#5264df;color:white;cursor:pointer;font:13px sans-serif;box-shadow:0 3px 12px #0005'; document.body.appendChild(b); } b.style.left = Math.max(8,Math.min(innerWidth-110,box.left+8))+'px'; b.style.top = Math.max(8,Math.min(innerHeight-42,box.top+8))+'px'; b.onclick = () => { const a = document.createElement('a'); a.href = img.currentSrc || img.src; a.download = (img.alt || 'image').replace(/[\\\\/:*?"<>|]/g,'_') + '.png'; a.target = '_blank'; a.rel = 'noopener'; a.click(); b.remove(); }; img.addEventListener('mouseleave', () => setTimeout(() => { if (b && !b.matches(':hover')) b.remove(); }, 250), {once:true}); }, {passive:true}); }; document.querySelectorAll('img').forEach(wire); new MutationObserver(() => document.querySelectorAll('img').forEach(wire)).observe(document.documentElement,{childList:true,subtree:true}); })();''',
    ),
    BrowserExtension(
      id: 'store-translate-bar',
      name: 'Page Translator Bar',
      description: 'Adds a compact translate button that opens Google Translate for the current page.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Productivity',
      iconName: 'translate',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentEnd,
      jsCode: r'''(() => { if (document.getElementById('nexora-translate')) return; const b = document.createElement('button'); b.id = 'nexora-translate'; b.textContent = 'Translate page'; b.style.cssText = 'position:fixed;right:18px;bottom:18px;z-index:2147483647;padding:10px 14px;border:0;border-radius:20px;background:#5264df;color:#fff;font:14px sans-serif;box-shadow:0 3px 14px #0004;cursor:pointer'; b.onclick = () => window.open('https://translate.google.com/translate?sl=auto&tl=en&u='+encodeURIComponent(location.href),'_blank','noopener'); document.documentElement.appendChild(b); })();''',
    ),
    BrowserExtension(
      id: 'store-font-zoom',
      name: 'Font & Text Zoom Booster',
      description: 'Improves readability with larger text and more generous article line spacing.',
      version: '1.0.0',
      author: 'Nexora',
      category: 'Appearance',
      iconName: 'format_size',
      targetHosts: ['*'],
      runAt: ScriptTiming.documentStart,
      cssCode: 'body { font-size: 1.12em !important; line-height: 1.65 !important; } p, li, article { line-height: 1.7 !important; }',
    ),
  ];
}
