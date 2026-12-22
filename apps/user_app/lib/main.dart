import 'package:app_ui/app_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const FairNexApp());

/// The FairNex user app.
class FairNexApp extends StatelessWidget {
  /// Creates the app.
  const FairNexApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FairNex',
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    home: const Scaffold(body: Center(child: Text('FairNex'))),
  );
}
