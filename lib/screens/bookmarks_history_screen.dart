import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/browser_provider.dart';

class BookmarksHistoryScreen extends StatelessWidget {
  const BookmarksHistoryScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  Widget build(BuildContext context) => DefaultTabController(
    initialIndex: initialTab,
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Bookmarks', icon: Icon(Icons.bookmark_outline)),
            Tab(text: 'History', icon: Icon(Icons.history)),
          ],
        ),
      ),
      body: Consumer<BrowserProvider>(
        builder: (context, b, _) => TabBarView(
          children: [
            b.bookmarks.isEmpty
                ? const _Empty(
                    text: 'Saved pages appear here.',
                    icon: Icons.bookmarks_outlined,
                  )
                : ListView.builder(
                    itemCount: b.bookmarks.length,
                    itemBuilder: (context, i) {
                      final item = b.bookmarks[i];
                      return ListTile(
                        leading: const Icon(Icons.language),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          item.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          b.newTab(url: item.url);
                          Navigator.popUntil(context, (r) => r.isFirst);
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => b.removeBookmark(item),
                        ),
                      );
                    },
                  ),
            b.history.isEmpty
                ? const _Empty(
                    text: 'Pages you visit will appear here.',
                    icon: Icons.history,
                  )
                : ListView.builder(
                    itemCount: b.history.length,
                    itemBuilder: (context, i) {
                      final item = b.history[i];
                      return ListTile(
                        leading: const Icon(Icons.language),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          item.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          b.newTab(url: item.url);
                          Navigator.popUntil(context, (r) => r.isFirst);
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => b.removeHistory(item),
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.icon});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Text(text),
      ],
    ),
  );
}
