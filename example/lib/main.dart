import 'package:material_ui/material_ui.dart';
import 'package:capture_guard/capture_guard.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Lets automated checks start with the protection already on.
  bool _protected = const bool.fromEnvironment('PROTECT');
  String? _error;

  @override
  Widget build(BuildContext context) => CaptureGuardScope(
    enabled: _protected,
    placeholder: const CapturePlaceholder(),
    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
    appSwitcherPlaceholder: const Center(child: FlutterLogo(size: 120)),
    appSwitcherBackgroundColor: Theme.of(context).colorScheme.surface,
    androidMessage: 'Screenshots are disabled to keep your data safe.',
    onError: (error) => setState(() => _error = '$error'),
    child: Scaffold(
      appBar: AppBar(title: const Text('Capture Guard')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('Protect this app'),
            subtitle: Text(_error ?? 'Turn it on, then take a screenshot'),
            value: _protected,
            onChanged: (value) => setState(() => _protected = value),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.credit_card),
              title: Text('SECRET CONTENT'),
              subtitle: Text('4242 4242 4242 4242'),
            ),
          ),
          const TextField(decoration: InputDecoration(labelText: 'Type here')),
        ],
      ),
    ),
  );
}

/// Any widget works here: it is what iOS screenshots will show.
class CapturePlaceholder extends StatelessWidget {
  const CapturePlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.visibility_off, size: 96, color: color),
            const SizedBox(height: 24),
            Text(
              'Nice try!',
              style: theme.textTheme.headlineMedium?.copyWith(color: color),
            ),
            const SizedBox(height: 8),
            Text(
              'Screenshots are disabled to keep your data safe.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
