import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/pearl_bottom_navigation.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _modules = [
    _Module('Chats', Icons.chat_bubble_outline, 'Private and group conversations'),
    _Module('Calls', Icons.call_outlined, 'Voice and video communication'),
    _Module('Moments', Icons.auto_awesome_outlined, 'Temporary updates and stories'),
    _Module('Communities', Icons.groups_outlined, 'Interest-based spaces'),
    _Module('Circles', Icons.hub_outlined, 'Private groups for people you know'),
    _Module('Connect', Icons.people_outline, 'Discover people with privacy controls'),
    _Module('Translate', Icons.translate, 'Language assistance'),
    _Module('Pearl AI', Icons.auto_awesome, 'Writing and productivity assistance'),
    _Module('Vault', Icons.lock_outline, 'Private personal files'),
    _Module('Pearl Lite', Icons.data_saver_on, 'Low-data experience'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pearl Unity'),
        actions: [
          IconButton(
            tooltip: 'Account and security',
            onPressed: () => context.push('/account-security'),
            icon: const Icon(Icons.security_outlined),
          ),
        ],
      ),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 0),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF111111), Color(0xFF292929)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0x1A111111), blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  DecoratedBox(decoration: BoxDecoration(color: Color(0xFFF9D21B), borderRadius: BorderRadius.all(Radius.circular(8))), child: Padding(padding: EdgeInsets.all(8), child: Icon(Icons.diamond_outlined, color: Color(0xFF111111)))),
                  SizedBox(width: 10),
                  Text('PEARL UNITY', style: TextStyle(color: Color(0xFFF9D21B), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                ]),
                SizedBox(height: 16),
                Text('One world. One connection.', style: TextStyle(
                  color: Colors.white, fontSize: 24, height: 1.15, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                Text('A communication ecosystem built with a Ugandan spirit and a global outlook.',
                  style: TextStyle(color: Colors.white70)),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Explore Pearl Unity', style: Theme.of(context).textTheme.titleLarge),
            const Text('10 modules', style: TextStyle(color: Color(0xFF737373), fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _modules.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12,
              childAspectRatio: 1.35,
            ),
            itemBuilder: (context, index) {
              final item = _modules[index];
              final available = item.name == 'Chats';
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: available ? () => context.push('/chats') : () {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${item.name} is planned for a future Pearl Unity release.')));
                },
                child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color: const Color(0xFFFFF5C7), borderRadius: BorderRadius.circular(12)), child: Icon(item.icon, color: const Color(0xFF111111))),
                        if (!available) Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFF2F2F0), borderRadius: BorderRadius.circular(20)), child: const Text('SOON', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF737373)))),
                      ]),
                      const Spacer(),
                      Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(item.description, maxLines: 2,
                        style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ));
            },
          ),
          const SizedBox(height: 18),
          const Card(color: Color(0xFFFFF9E3), child: Padding(padding: EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.info_outline, color: Color(0xFF8A6A00)), SizedBox(width: 10), Expanded(child: Text('Pearl Unity is growing. Chats are available now; other modules are clearly marked as coming soon until their features are ready.'))]))),
        ],
      ),
    );
  }
}

class _Module {
  const _Module(this.name, this.icon, this.description);
  final String name;
  final IconData icon;
  final String description;
}
