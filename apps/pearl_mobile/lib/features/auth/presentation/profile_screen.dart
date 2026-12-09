import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/pearl_theme.dart';
import 'auth_providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of Pearl Unity?'),
        content: const Text('You can sign in again whenever you are ready.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _signingOut = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sign out. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authRepositoryProvider);
    final user = repository.currentUser;
    final email = user?.email;
    final phone = user?.phone;
    final verified = repository.isEmailVerified;
    final phoneVerified = repository.isPhoneVerified;
    final displayName = (user?.userMetadata?['display_name'] as String?)?.trim();
    final title = displayName?.isNotEmpty == true
        ? displayName!
        : (email?.split('@').first ?? 'Pearl Unity member');
    final initial = title.isNotEmpty ? title.characters.first.toUpperCase() : 'P';

    return Scaffold(
      appBar: AppBar(title: const Text('Your profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: PearlTheme.black,
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [PearlTheme.black, Color(0xFF29231A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: PearlTheme.yellow,
                      foregroundColor: PearlTheme.black,
                      child: Text(initial, style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w900,
                      )),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: PearlTheme.white,
                              fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(email ?? phone ?? 'Pearl Unity account',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFD7D3CA), fontSize: 12)),
                        ],
                      ),
                    ),
                    const Icon(Icons.diamond_outlined, color: PearlTheme.yellow, size: 27),
                  ],
                ),
                const SizedBox(height: 20),
                const _FlagStripe(),
                const SizedBox(height: 12),
                const Text('One world. One connection.',
                  style: TextStyle(color: PearlTheme.white,
                    fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 3),
                const Text('Inspired by Uganda. Built for everyone.',
                  style: TextStyle(color: Color(0xFFD7D3CA), fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text('Account status', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                _StatusRow(
                  icon: Icons.email_outlined,
                  title: 'Email address',
                  detail: email ?? 'No email linked',
                  verified: verified,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _StatusRow(
                  icon: Icons.phone_android,
                  title: 'Phone number',
                  detail: phone ?? 'No phone linked',
                  verified: phoneVerified,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text('Your account', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          _ProfileAction(
            icon: Icons.shield_outlined,
            title: 'Account & security',
            subtitle: 'Password, verification and privacy controls',
            onTap: () => context.push('/account-security'),
          ),
          _ProfileAction(
            icon: Icons.devices_outlined,
            title: 'Device sessions',
            subtitle: 'Review active sign-in sessions',
            onTap: () => context.push('/device-sessions'),
          ),
          _ProfileAction(
            icon: Icons.block_outlined,
            title: 'Blocked users',
            subtitle: 'Manage people you have blocked',
            onTap: () => context.push('/blocked-users'),
          ),
          _ProfileAction(
            icon: Icons.notifications_outlined,
            title: 'Notifications',
            subtitle: 'Activity and notification preferences',
            onTap: () => context.push('/notifications'),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _signingOut ? null : _signOut,
            icon: _signingOut
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.logout),
            label: Text(_signingOut ? 'Signing out…' : 'Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: PearlTheme.red,
              side: const BorderSide(color: PearlTheme.redSoft),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.verified,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool verified;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: PearlTheme.muted),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: Icon(
      verified ? Icons.verified_rounded : Icons.info_outline_rounded,
      color: verified ? const Color(0xFF238653) : PearlTheme.muted,
      size: 20,
    ),
  );
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: PearlTheme.goldSoft,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: PearlTheme.black),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

class _FlagStripe extends StatelessWidget {
  const _FlagStripe();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: const SizedBox(
      height: 5,
      child: Row(
        children: [
          Expanded(child: ColoredBox(color: PearlTheme.black)),
          Expanded(child: ColoredBox(color: PearlTheme.yellow)),
          Expanded(child: ColoredBox(color: PearlTheme.red)),
          Expanded(child: ColoredBox(color: PearlTheme.black)),
          Expanded(child: ColoredBox(color: PearlTheme.yellow)),
          Expanded(child: ColoredBox(color: PearlTheme.red)),
        ],
      ),
    ),
  );
}
