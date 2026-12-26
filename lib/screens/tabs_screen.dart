import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/browser_provider.dart';

class TabsScreen extends StatelessWidget {
  const TabsScreen({super.key});

  @override
  Widget build(BuildContext context) => Consumer<BrowserProvider>(
    builder: (context, browser, _) => Scaffold(
      appBar: AppBar(
        title: Text('Tabs · ${browser.tabs.length}'),
        actions: [
          TextButton(
            onPressed: () {
              browser.closeAll();
              Navigator.pop(context);
            },
            child: const Text('Close all'),
          ),
        ],
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          mainAxisExtent: 170,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: browser.tabs.length + 2,
        itemBuilder: (context, index) {
          if (index == browser.tabs.length) {
            return _AddCard(
              label: 'New tab',
              icon: Icons.add,
              onTap: () {
                browser.newTab();
                Navigator.pop(context);
              },
            );
          }
          if (index == browser.tabs.length + 1) {
            return _AddCard(
              label: 'Incognito tab',
              icon: Icons.visibility_off,
              onTap: () {
                browser.newTab(incognito: true);
                Navigator.pop(context);
              },
            );
          }
          final tab = browser.tabs[index];
          return Card(
            clipBehavior: Clip.antiAlias,
            color: index == browser.activeIndex
                ? Theme.of(context).colorScheme.primaryContainer
                : null,
            child: InkWell(
              onTap: () {
                browser.selectTab(index);
                Navigator.pop(context);
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          tab.incognito ? Icons.visibility_off : Icons.language,
                          size: 18,
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => browser.closeTab(index),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      tab.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      tab.url == 'nexora://home' ? 'New tab' : tab.url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _AddCard extends StatelessWidget {
  const _AddCard({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30),
            const SizedBox(height: 8),
            Text(label),
          ],
        ),
      ),
    ),
  );
}
