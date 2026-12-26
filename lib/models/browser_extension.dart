enum ScriptTiming { documentStart, documentEnd }

/// A portable userscript package used by installed extensions and the store.
class BrowserExtension {
  const BrowserExtension({
    required this.id,
    required this.name,
    this.description = '',
    this.version = '1.0.0',
    this.author = 'Nexora',
    this.category = 'Productivity',
    this.iconName = 'extension',
    this.targetHosts = const ['*'],
    this.runAt = ScriptTiming.documentEnd,
    this.jsCode = '',
    this.cssCode = '',
    this.isEnabled = false,
    this.isBuiltIn = false,
    this.downloadUrl,
  });

  final String id;
  final String name;
  final String description;
  final String version;
  final String author;
  final String category;
  final String iconName;
  final List<String> targetHosts;
  final ScriptTiming runAt;
  final String jsCode;
  final String cssCode;
  final bool isEnabled;
  final bool isBuiltIn;
  final String? downloadUrl;

  // Compatibility accessors for the browser's original userscript UI.
  String get code => jsCode;
  String get pattern => targetHosts.isEmpty ? '*' : targetHosts.join(', ');
  bool get enabled => isEnabled;
  ScriptTiming get timing => runAt;
  bool get builtIn => isBuiltIn;

  BrowserExtension copyWith({
    String? id,
    String? name,
    String? description,
    String? version,
    String? author,
    String? category,
    String? iconName,
    List<String>? targetHosts,
    ScriptTiming? runAt,
    String? jsCode,
    String? cssCode,
    bool? isEnabled,
    bool? isBuiltIn,
    String? downloadUrl,
    bool clearDownloadUrl = false,
  }) => BrowserExtension(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    version: version ?? this.version,
    author: author ?? this.author,
    category: category ?? this.category,
    iconName: iconName ?? this.iconName,
    targetHosts: targetHosts ?? this.targetHosts,
    runAt: runAt ?? this.runAt,
    jsCode: jsCode ?? this.jsCode,
    cssCode: cssCode ?? this.cssCode,
    isEnabled: isEnabled ?? this.isEnabled,
    isBuiltIn: isBuiltIn ?? this.isBuiltIn,
    downloadUrl: clearDownloadUrl ? null : downloadUrl ?? this.downloadUrl,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'version': version,
    'author': author,
    'category': category,
    'iconName': iconName,
    'targetHosts': targetHosts,
    'runAt': runAt.name,
    'jsCode': jsCode,
    'cssCode': cssCode,
    'isEnabled': isEnabled,
    'isBuiltIn': isBuiltIn,
    'downloadUrl': downloadUrl,
  };

  factory BrowserExtension.fromJson(Map<String, dynamic> json) {
    final hosts = json['targetHosts'];
    final legacyPattern = json['pattern'] as String?;
    return BrowserExtension(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Untitled extension',
      description: json['description'] as String? ?? '',
      version: json['version'] as String? ?? '1.0.0',
      author: json['author'] as String? ?? 'Nexora',
      category: json['category'] as String? ?? 'Productivity',
      iconName: json['iconName'] as String? ?? 'extension',
      targetHosts: hosts is List
          ? hosts.whereType<String>().toList()
          : (legacyPattern == null || legacyPattern.trim().isEmpty
                ? const ['*']
                : legacyPattern
                      .split(',')
                      .map((value) => value.trim())
                      .toList()),
      runAt: ScriptTiming.values.firstWhere(
        (value) => value.name == (json['runAt'] ?? json['timing']),
        orElse: () => ScriptTiming.documentEnd,
      ),
      jsCode: json['jsCode'] as String? ?? json['code'] as String? ?? '',
      cssCode: json['cssCode'] as String? ?? '',
      isEnabled:
          json['isEnabled'] as bool? ?? json['enabled'] as bool? ?? false,
      isBuiltIn:
          json['isBuiltIn'] as bool? ?? json['builtIn'] as bool? ?? false,
      downloadUrl: json['downloadUrl'] as String?,
    );
  }
}
