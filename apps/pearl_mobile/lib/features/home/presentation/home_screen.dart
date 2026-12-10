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
              final available = true;
              final accent = _moduleAccent(item.name);
              return Material(
                color: PearlTheme.black,
                borderRadius: BorderRadius.circular(21),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  borderRadius: BorderRadius.circular(21),
                  onTap: available
                      ? () => context.push(_moduleRoute(item.name))
                      : null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        _moduleScenery(item.name),
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            ColoredBox(color: accent),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              PearlTheme.black.withValues(alpha: .28),
                              PearlTheme.black.withValues(alpha: .80),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: PearlTheme.white.withValues(alpha: .92),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(item.icon, color: PearlTheme.black, size: 21),
                                ),
                                if (false)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: PearlTheme.white.withValues(alpha: .88),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text('SOON', style: TextStyle(
                                      fontSize: 9, letterSpacing: .7,
                                      fontWeight: FontWeight.w900, color: PearlTheme.black,
                                    )),
                                  )
                                else
                                  const Icon(Icons.arrow_outward, size: 18, color: PearlTheme.yellow),
                              ],
                            ),
                            const Spacer(),
                            Text(item.name, style: const TextStyle(
                              color: PearlTheme.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              shadows: [Shadow(color: PearlTheme.black, blurRadius: 8)],
                            )),
                            const SizedBox(height: 4),
                            Text(
                              item.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFF3F0E8),
                                fontSize: 11,
                                height: 1.25,
                                shadows: [Shadow(color: PearlTheme.black, blurRadius: 8)],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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


String _moduleRoute(String name) {
  switch (name) {
    case 'Chats': return '/chats';
    case 'Connect': return '/connect';
    case 'Pearl AI': return '/pearl-ai';
    case 'Pearl Lite': return '/pearl-lite';
    default: return '/${name.toLowerCase()}';
  }
}

String _moduleScenery(String name) {
  const photos = {
    'Chats': 'photo-1500530855697-b586d89ba3ee',
    'Calls': 'photo-1470252649378-9c29740c9fa8',
    'Moments': 'photo-1501785888041-af3ef285b470',
    'Communities': 'photo-1441974231531-c6227db76b6e',
    'Circles': 'photo-1470770841072-f978cf4d019e',
    'Connect': 'photo-1500534623283-312aade485b7',
    'Translate': 'photo-1518837695005-2083093ee35b',
    'Pearl AI': 'photo-1519681393784-d120267933ba',
    'Vault': 'photo-1500534314209-a25ddb2bd429',
    'Pearl Lite': 'photo-1464822759023-fed622ff2c3b',
  };
  final photo = photos[name] ?? 'photo-1500530855697-b586d89ba3ee';
  return 'https://images.unsplash.com/$photo?w=900&q=85&fit=crop';
}

Color _moduleAccent(String name) {
  switch (name) {
    case 'Calls':
    case 'Communities':
    case 'Circles':
      return PearlTheme.landscapeGreen;
    case 'Moments':
    case 'Pearl AI':
      return PearlTheme.heritageBlue;
    case 'Vault':
      return PearlTheme.black;
    case 'Translate':
    case 'Pearl Lite':
      return PearlTheme.red;
    default:
      return PearlTheme.black;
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
