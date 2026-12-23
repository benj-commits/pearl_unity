import 'package:material_ui/material_ui.dart';

import '../theme/pearl_theme.dart';

class PearlAuthHeader extends StatelessWidget {
  const PearlAuthHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: PearlTheme.goldSoft,
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Icon(
              Icons.diamond_outlined,
              color: PearlTheme.black,
              size: 31,
            ),
          ),
          const SizedBox(width: 13),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PEARL UNITY', style: TextStyle(
                color: PearlTheme.black,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.6,
                fontSize: 13,
              )),
              SizedBox(height: 5),
              Text('ONE WORLD. ONE CONNECTION.', style: TextStyle(
                color: PearlTheme.muted,
                fontWeight: FontWeight.w700,
                letterSpacing: .7,
                fontSize: 8,
              )),
            ],
          ),
        ],
      ),
      const SizedBox(height: 27),
      Text(title, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 18),
      ClipRRect(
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
      ),
    ],
  );
}
