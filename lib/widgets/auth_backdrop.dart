// lib/widgets/auth_backdrop.dart
import 'package:material_ui/material_ui.dart';

/// Full-screen editorial backdrop shared by the authentication screens.
///
/// Shows the Lumos lifestyle image with a dark gradient overlay so the
/// transparent app bar and the white form card stay readable.
class AuthBackdrop extends StatelessWidget {
  final Widget child;

  const AuthBackdrop({super.key, required this.child});

  static const String _imageAsset = 'assets/images/auth_background.jpg';

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          _imageAsset,
          fit: BoxFit.cover,
          alignment: Alignment.center,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xE6000000), Color(0x73000000), Color(0xB3000000)],
              stops: [0.0, 0.45, 1.0],
            ),
          ),
        ),
        child,
      ],
    );
  }
}
