import 'package:flutter/material.dart';

import '../models/user_role.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.name,
    required this.role,
    required this.municipalId,
    required this.email,
    required this.phone,
    required this.isSigningOut,
    required this.onSignOut,
  });

  final String? name;
  final UserRole? role;
  final String? municipalId;
  final String? email;
  final String? phone;
  final bool isSigningOut;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final appearance = _ProfileAppearance.forRole(role);
    final displayName = _value(name);
    final roleLabel = role?.label ?? 'Not added';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          key: const Key('profile-card'),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF152B3A).withValues(alpha: 0.1),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              children: [
                SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: ClipRect(
                    child: Transform.scale(
                      scale: 1.05,
                      child: Image.asset(
                        key: const Key('profile-header-image'),
                        appearance.headerAsset,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 54, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            displayName,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: const Color(0xFF173B4A),
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: appearance.lightAccent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                roleLabel.toUpperCase(),
                                key: const Key('profile-role-pill'),
                                style: TextStyle(
                                  color: appearance.accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          _ProfileDetailRow(
                            icon: Icons.badge_outlined,
                            label: 'Municipal ID',
                            value: municipalId,
                            appearance: appearance,
                          ),
                          const Divider(height: 20, color: Color(0xFFE6EAEC)),
                          _ProfileDetailRow(
                            icon: Icons.email_outlined,
                            label: 'Email',
                            value: email,
                            appearance: appearance,
                          ),
                          const Divider(height: 20, color: Color(0xFFE6EAEC)),
                          _ProfileDetailRow(
                            icon: Icons.phone_outlined,
                            label: 'Phone',
                            value: phone,
                            appearance: appearance,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: -44,
                      child: Container(
                        key: const Key('profile-avatar-frame'),
                        width: 88,
                        height: 88,
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: CircleAvatar(
                          key: const Key('profile-initials-avatar'),
                          backgroundColor: appearance.lightAccent,
                          foregroundColor: appearance.accent,
                          child: Text(
                            _initials(name),
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('profile-sign-out'),
            onPressed: isSigningOut ? null : onSignOut,
            icon: isSigningOut
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout),
            label: Text(isSigningOut ? 'Signing out...' : 'Sign out'),
            style: FilledButton.styleFrom(
              foregroundColor: const Color(0xFFB3261E),
              backgroundColor: const Color(0xFFFCE8E6),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileDetailRow extends StatelessWidget {
  const _ProfileDetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.appearance,
  });

  final IconData icon;
  final String label;
  final String? value;
  final _ProfileAppearance appearance;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: appearance.lightAccent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: appearance.accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Color(0xFF71808A), fontSize: 12),
              ),
              const SizedBox(height: 3),
              Text(
                _value(value),
                style: const TextStyle(
                  color: Color(0xFF173B4A),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileAppearance {
  const _ProfileAppearance({
    required this.headerAsset,
    required this.accent,
    this.background,
  });

  final String headerAsset;
  final Color accent;
  final Color? background;

  Color get lightAccent => background ?? accent.withValues(alpha: 0.1);

  factory _ProfileAppearance.forRole(UserRole? role) => switch (role) {
    UserRole.supervisor => const _ProfileAppearance(
      headerAsset: 'assets/images/card_purple.png',
      accent: Color(0xFF7653A5),
    ),
    UserRole.fieldWorker => const _ProfileAppearance(
      headerAsset: 'assets/images/card_orange.png',
      accent: Color(0xFFB36B19),
    ),
    UserRole.crewLeader => const _ProfileAppearance(
      headerAsset: 'assets/images/card_green.png',
      accent: Color(0xFF39805A),
    ),
    UserRole.inspector => const _ProfileAppearance(
      headerAsset: 'assets/images/card_blue.png',
      accent: Color(0xFF1E3A8A),
      background: Color(0xFFE8EEFB),
    ),
    null => const _ProfileAppearance(
      headerAsset: 'assets/images/card_green.png',
      accent: Color(0xFF39805A),
    ),
  };
}

String _value(String? value) =>
    value?.trim().isNotEmpty == true ? value!.trim() : 'Not added';

String _initials(String? name) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((part) => part[0].toUpperCase()).join();
}
