import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Primary navigation shared by the main Pearl Unity destinations.
class PearlBottomNavigation extends StatelessWidget {
  const PearlBottomNavigation({super.key, required this.currentIndex});

  final int currentIndex;

  static const _destinations = [
    ('Home', Icons.home_outlined, '/home'),
    ('Chats', Icons.chat_bubble_outline, '/chats'),
    ('Activity', Icons.notifications_none, '/notifications'),
    ('Profile', Icons.person_outline, '/account-security'),
  ];

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: currentIndex,
      onDestinationSelected: (index) {
        final destination = _destinations[index];
        context.go(destination.$3);
      },
      destinations: [
        for (final destination in _destinations)
          NavigationDestination(
            icon: Icon(destination.$2),
            label: destination.$1,
          ),
      ],
    );
  }
}
