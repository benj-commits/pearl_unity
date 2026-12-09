import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/pearl_theme.dart';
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
        title: const Row(
          children: [
            Icon(Icons.diamond_outlined, color: PearlTheme.red, size: 25),
            SizedBox(width: 9),
            Text('Pearl Unity'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Account and security',
            onPressed: () => context.push('/account-security'),
            icon: const Icon(Icons.shield_outlined),
          ),
          const SizedBox(width: 6),
        ],
      ),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 0),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          _UgandaWelcomeCard(onExplore: () => context.push('/chats')),
          const SizedBox(height: 25),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Your Pearl space', style: Theme.of(context).textTheme.titleLarge),
              const Text('10 experiences', style: TextStyle(color: PearlTheme.muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 13),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _modules.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.27,
            ),
            itemBuilder: (context, index) {
              final item = _modules[index];
              final available = item.name == 'Chats' || item.name == 'Connect';
              return Material(
                color: PearlTheme.white,
                borderRadius: BorderRadius.circular(21),
                child: InkWell(
                  borderRadius: BorderRadius.circular(21),
                  onTap: available
                      ? () => context.push(item.name == 'Connect' ? '/connect' : '/chats')
                      : () => ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('${item.name} is planned for a future Pearl Unity release.')),
                          ),
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(21),
                      border: Border.all(color: PearlTheme.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: available ? PearlTheme.goldSoft : (item.name == 'Calls' || item.name == 'Communities' ? PearlTheme.greenSoft : PearlTheme.redSoft),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(item.icon, color: PearlTheme.black, size: 21),
                            ),
                            if (!available)
                              const Text(
                                'SOON',
                                style: TextStyle(
                                  fontSize: 9,
                                  letterSpacing: .7,
                                  fontWeight: FontWeight.w800,
                                  color: PearlTheme.muted,
                                ),
                              )
                            else
                              const Icon(Icons.arrow_outward, size: 17, color: PearlTheme.red),
                          ],
                        ),
                        const Spacer(),
                        Text(item.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text(
                          item.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: PearlTheme.goldSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.public, color: PearlTheme.black),
                SizedBox(width: 11),
                Expanded(
                  child: Text(
                    'Rooted in Uganda, open to the world. More Pearl experiences will appear here as they become ready.',
                    style: TextStyle(color: PearlTheme.black, height: 1.4, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UgandaWelcomeCard extends StatelessWidget {
  const _UgandaWelcomeCard({required this.onExplore});

  final VoidCallback onExplore;

  static const _lakeImage =
      'https://commons.wikimedia.org/wiki/Special:FilePath/Lake_Bunyonyi,_Uganda.jpg?width=1600';

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        boxShadow: const [
          BoxShadow(color: Color(0x22111111), blurRadius: 22, offset: Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(27),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.network(
                _lakeImage,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const ColoredBox(color: PearlTheme.black),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      PearlTheme.black.withValues(alpha: .88),
                      PearlTheme.black.withValues(alpha: .56),
                      const Color(0xFF17130D).withValues(alpha: .82),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(21, 21, 21, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: PearlTheme.yellow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.diamond_outlined, color: PearlTheme.black, size: 22),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Text(
                          'PEARL UNITY',
                          style: TextStyle(
                            color: PearlTheme.yellow,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      const _UgandaFlagMark(),
                    ],
                  ),
                  const SizedBox(height: 25),
                  const Text(
                    'One world.\nOne connection.',
                    style: TextStyle(
                      color: PearlTheme.white,
                      fontSize: 29,
                      height: 1.08,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.8,
                    ),
                  ),
                  const SizedBox(height: 11),
                  const Text(
                    'Inspired by Uganda. Built for everyone.',
                    style: TextStyle(color: Color(0xFFE7E3DA), fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: onExplore,
                        style: FilledButton.styleFrom(
                          backgroundColor: PearlTheme.yellow,
                          foregroundColor: PearlTheme.black,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                        ),
                        child: const Text('Start connecting'),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'UGANDA 🇺🇬',
                        style: TextStyle(color: Color(0xFFE9E5DC), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 23),
                  const _FlagStripe(),
                  const SizedBox(height: 10),
                  const Text(
                    'Lake Bunyonyi, Uganda · Photo: flowcomm / Wikimedia Commons · CC BY 2.0',
                    maxLines: 2,
                    style: TextStyle(color: Color(0xFFD7D3CA), fontSize: 8, height: 1.3),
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

class _UgandaFlagMark extends StatelessWidget {
  const _UgandaFlagMark();

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: PearlTheme.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.public, color: PearlTheme.white, size: 23),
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

class _Module {
  const _Module(this.name, this.icon, this.description);
  final String name;
  final IconData icon;
  final String description;
}
