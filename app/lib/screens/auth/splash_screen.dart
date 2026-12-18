import 'package:material_ui/material_ui.dart';

import '../../theme/colors.dart';
import '../../widgets/common.dart';

/// 01 · Splash. The session restores the saved login meanwhile.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: SdColors.teal,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SdLogo(size: 84, onDark: true),
          SizedBox(height: 18),
          Text('swoopdry',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5)),
          SizedBox(height: 6),
          Text('Laundry, picked up in minutes',
              style: TextStyle(color: Color(0xFFB9D6D3), fontSize: 14.5)),
          SizedBox(height: 36),
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: SdColors.lime),
          ),
        ]),
      ),
    );
  }
}
