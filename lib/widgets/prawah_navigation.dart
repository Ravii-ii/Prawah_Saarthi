import 'package:flutter/material.dart';

class PrawahAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PrawahAppBar({
    super.key,
    required this.onMenuPressed,
    this.onBackPressed,
  });

  final VoidCallback onMenuPressed;
  final VoidCallback? onBackPressed;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final statusBarColor = Theme.of(context).appBarTheme.backgroundColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: statusBarColor,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: kToolbarHeight,
            child: Stack(
              children: [
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 56),
                    child: Text(
                      'Prawah Sarthi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'PT Serif',
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        fontStyle: FontStyle.italic,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                if (onBackPressed != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    bottom: 8,
                    child: IconButton(
                      tooltip: 'Back to Home',
                      onPressed: onBackPressed,
                      icon: const Icon(Icons.arrow_back),
                    ),
                  ),
                Positioned(
                  right: 8,
                  top: 8,
                  bottom: 8,
                  child: IconButton(
                    tooltip: 'Open navigation menu',
                    onPressed: onMenuPressed,
                    icon: const Icon(Icons.menu),
                  ),
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SizedBox(
                    height: 1,
                    child: ColoredBox(color: Color(0xFFDDE3E1)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PrawahDrawerItem {
  const PrawahDrawerItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
}

class PrawahNavigationDrawer extends StatelessWidget {
  const PrawahNavigationDrawer({super.key, required this.items});

  final List<PrawahDrawerItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Drawer(
        width: (MediaQuery.sizeOf(context).width * 0.82).clamp(280.0, 360.0),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Prawah Sarthi',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close navigation menu',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                children: [
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        selected: item.selected,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        selectedTileColor: theme.colorScheme.primaryContainer,
                        leading: Icon(item.icon),
                        title: Text(
                          item.label,
                          style: TextStyle(
                            fontWeight: item.selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          item.onTap();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
