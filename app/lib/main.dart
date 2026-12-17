import 'package:material_ui/material_ui.dart';

import 'flavor.dart';

void main() {
  runApp(const FogWalkApp());
}

/// FogWalk 앱의 루트 위젯이다.
class FogWalkApp extends StatelessWidget {
  const FogWalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    final title = isDemoBuild ? 'FogWalk (Demo)' : 'FogWalk';
    return MaterialApp(
      title: title,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F4E5F)),
      ),
      home: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: Text('FogWalk')),
      ),
    );
  }
}
