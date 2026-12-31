import 'dart:ui';

import 'package:flutter/material.dart';

class PrawahAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PrawahAppBar({
    super.key,
    required this.onMenuPressed,
    this.onBackPressed,
    this.onNotificationsPressed,
    this.unreadNotificationCount = 0,
    this.floating = false,
  });

  final VoidCallback onMenuPressed;
  final VoidCallback? onBackPressed;
  final VoidCallback? onNotificationsPressed;
  final int unreadNotificationCount;
  final bool floating;

  @override
  Size get preferredSize =>
      Size.fromHeight(floating ? kToolbarHeight + 20 : kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    if (floating) return _buildFloatingBar();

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

  Widget _buildFloatingBar() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Container(
          key: const Key('floating-prawah-app-bar'),
          height: kToolbarHeight,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFE0E5E8)),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF142B38).withValues(alpha: 0.1),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal:
                          onBackPressed == null &&
                              onNotificationsPressed != null
                          ? 96
                          : 56,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Prawah Sarthi',
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'PT Serif',
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF173B4A),
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 4,
                top: 0,
                bottom: 0,
                child: onBackPressed != null
                    ? Tooltip(
                        message: 'Back to Home',
                        child: BackButton(onPressed: onBackPressed),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Image.asset(
                          key: const Key('common-app-logo'),
                          'assets/images/prawah_saarthi_logo.png',
                          width: 34,
                          height: 34,
                          fit: BoxFit.contain,
                        ),
                      ),
              ),
              Positioned(
                right: 4,
                top: 0,
                bottom: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onBackPressed == null && onNotificationsPressed != null)
                      IconButton(
                        tooltip: 'Notifications',
                        onPressed: onNotificationsPressed,
                        icon: _NotificationBell(count: unreadNotificationCount),
                      ),
                    IconButton(
                      tooltip: 'Open navigation menu',
                      onPressed: onMenuPressed,
                      icon: const _StaggeredMenuIcon(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationBell extends StatelessWidget {
  const _NotificationBell({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Center(
            child: Icon(
              Icons.notifications_none_outlined,
              color: Color(0xFF526670),
              size: 23,
            ),
          ),
          if (count > 0)
            Positioned(
              right: -7,
              top: -5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: const BoxDecoration(
                  color: Color(0xFF3F8C82),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StaggeredMenuIcon extends StatelessWidget {
  const _StaggeredMenuIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(22, 18),
      painter: _StaggeredMenuPainter(),
    );
  }
}

class _StaggeredMenuPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF526670)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(1, 2), Offset(size.width - 6, 2), paint)
      ..drawLine(
        Offset(4, size.height / 2),
        Offset(size.width - 1, size.height / 2),
        paint,
      )
      ..drawLine(
        Offset(1, size.height - 2),
        Offset(size.width - 9, size.height - 2),
        paint,
      );
  }

  @override
  bool shouldRepaint(covariant _StaggeredMenuPainter oldDelegate) => false;
}

class PrawahNavigationDestination {
  const PrawahNavigationDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

class PrawahBottomNavigationBar extends StatelessWidget {
  const PrawahBottomNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final List<PrawahNavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF172E49).withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.95),
                    width: 1,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
                child: Row(
                  children: [
                    for (var index = 0; index < destinations.length; index++)
                      Expanded(
                        child: _NavigationDestinationButton(
                          destination: destinations[index],
                          selected: selectedIndex == index,
                          onTap: () => onDestinationSelected(index),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationDestinationButton extends StatelessWidget {
  const _NavigationDestinationButton({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final PrawahNavigationDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? const Color(0xFF087D68) : const Color(0xFF71808A);
    return InkWell(
      key: Key('navigation-destination-${destination.label.toLowerCase()}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFE2F2EF) : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 22,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        selected ? destination.selectedIcon : destination.icon,
                        color: color,
                        size: 21,
                      ),
                      if (destination.badgeCount > 0)
                        Positioned(
                          right: -13,
                          top: -5,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: const BoxDecoration(
                              color: Color(0xFF3F8C82),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              destination.badgeCount > 99
                                  ? '99+'
                                  : '${destination.badgeCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    destination.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: color,
                      fontSize: 10,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      height: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: 4,
            height: 4,
            child: selected
                ? const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFF087D68),
                      shape: BoxShape.circle,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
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
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
  final int badgeCount;
}

class PrawahNavigationDrawer extends StatelessWidget {
  const PrawahNavigationDrawer({
    super.key,
    required this.items,
    this.displayName,
    this.email,
    this.roleName,
    this.accentColor = const Color(0xFF087D68),
    this.isSigningOut = false,
    this.onSignOut,
  });

  final List<PrawahDrawerItem> items;
  final String? displayName;
  final String? email;
  final String? roleName;
  final Color accentColor;
  final bool isSigningOut;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Drawer(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        width: (MediaQuery.sizeOf(context).width * 0.82).clamp(280.0, 360.0),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 7, 4, 7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFD5DBDD)),
                  borderRadius: BorderRadius.circular(40),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF142B38).withValues(alpha: 0.09),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Image.asset(
                      'assets/images/prawah_saarthi_logo.png',
                      width: 30,
                      height: 30,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Prawah Sarthi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PT Serif',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF173B4A),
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
            ),
            if (displayName != null || email != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFA),
                    border: Border.all(color: const Color(0xFFE2E7E8)),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 25,
                        backgroundColor: accentColor.withValues(alpha: 0.14),
                        child: Text(
                          _initials(displayName),
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName?.trim().isNotEmpty == true
                                  ? displayName!.trim()
                                  : 'Name not available',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF173B4A),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              email?.trim().isNotEmpty == true
                                  ? email!.trim()
                                  : 'Email not available',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF71808A),
                                fontSize: 12,
                              ),
                            ),
                            if (roleName?.trim().isNotEmpty == true) ...[
                              const SizedBox(height: 7),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    roleName!.toUpperCase(),
                                    style: TextStyle(
                                      color: accentColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                children: [
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Material(
                        color: item.selected
                            ? accentColor.withValues(alpha: 0.1)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.of(context).pop();
                            item.onTap();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  item.icon,
                                  color: item.selected
                                      ? accentColor
                                      : const Color(0xFF60717B),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    style: TextStyle(
                                      color: const Color(0xFF263B45),
                                      fontWeight: item.selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (item.badgeCount > 0)
                                  Container(
                                    key: Key(
                                      'drawer-badge-${item.label.toLowerCase().replaceAll(' ', '-')}',
                                    ),
                                    constraints: const BoxConstraints(
                                      minWidth: 22,
                                      minHeight: 22,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: accentColor,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      item.badgeCount > 99
                                          ? '99+'
                                          : '${item.badgeCount}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (onSignOut != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      key: const Key('drawer-sign-out'),
                      onPressed: isSigningOut
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              onSignOut?.call();
                            },
                      icon: isSigningOut
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.logout),
                      label: Text(isSigningOut ? 'Signing Out…' : 'Sign Out'),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFB63D45),
                        minimumSize: const Size.fromHeight(48),
                        alignment: Alignment.centerLeft,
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

  String _initials(String? name) {
    final parts = (name ?? '').trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.take(2).map((part) => part[0].toUpperCase()).join();
  }
}
