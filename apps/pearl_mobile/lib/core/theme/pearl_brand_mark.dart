import 'package:material_ui/material_ui.dart';

/// Pearl Unity's distinctive pearl-and-unity brand mark.
class PearlBrandMark extends StatelessWidget {
  const PearlBrandMark({super.key, this.size = 76});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Pearl Unity',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .25),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF39207D), Color(0xFF100B35)],
          ),
          border: Border.all(color: const Color(0xFFFFD45A), width: size * .012),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF211052).withValues(alpha: .20),
              blurRadius: size * .18,
              offset: Offset(0, size * .07),
            ),
          ],
        ),
        padding: EdgeInsets.all(size * .13),
        child: CustomPaint(painter: _PearlUnityMarkPainter()),
      ),
    );
  }
}

class _PearlUnityMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gold = Paint()..color = const Color(0xFFFFC928);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    final pearl = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFFFFFFFF), Color(0xFFF4E7C8), Color(0xFFB99A62)],
      ).createShader(Rect.fromCircle(
        center: Offset(size.width * .50, size.height * .58),
        radius: size.width * .16,
      ));

    // Three people form a single, welcoming community.
    canvas.drawCircle(Offset(size.width * .25, size.height * .23), size.width * .085, gold);
    canvas.drawCircle(Offset(size.width * .75, size.height * .23), size.width * .085, gold);
    canvas.drawCircle(Offset(size.width * .50, size.height * .12), size.width * .10, gold);

    final left = Path()
      ..moveTo(size.width * .10, size.height * .67)
      ..quadraticBezierTo(size.width * .10, size.height * .39, size.width * .34, size.height * .39)
      ..quadraticBezierTo(size.width * .42, size.height * .39, size.width * .46, size.height * .52)
      ..lineTo(size.width * .38, size.height * .76)
      ..lineTo(size.width * .18, size.height * .76)
      ..close();
    final right = Path()
      ..moveTo(size.width * .90, size.height * .67)
      ..quadraticBezierTo(size.width * .90, size.height * .39, size.width * .66, size.height * .39)
      ..quadraticBezierTo(size.width * .58, size.height * .39, size.width * .54, size.height * .52)
      ..lineTo(size.width * .62, size.height * .76)
      ..lineTo(size.width * .82, size.height * .76)
      ..close();
    canvas.drawPath(left, gold);
    canvas.drawPath(right, gold);

    // The white joining arc represents unity around the central pearl.
    final arc = Path()
      ..moveTo(size.width * .17, size.height * .58)
      ..cubicTo(size.width * .30, size.height * .83, size.width * .70, size.height * .83, size.width * .83, size.height * .58);
    canvas.drawPath(
      arc,
      Paint()
        ..color = white.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .075
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(size.width * .50, size.height * .58), size.width * .17, pearl);

    // A fine gold orbit gives the mark a recognisable silhouette at small sizes.
    final orbit = Path()
      ..moveTo(size.width * .08, size.height * .88)
      ..quadraticBezierTo(size.width * .50, size.height * .98, size.width * .92, size.height * .88);
    canvas.drawPath(
      orbit,
      Paint()
        ..color = gold.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .045
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
