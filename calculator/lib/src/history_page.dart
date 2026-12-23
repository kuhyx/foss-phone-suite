import 'package:design_system/design_system.dart';
import 'package:kuhy_calculator/src/calculator.dart';
import 'package:material_ui/material_ui.dart';

/// Past sums, newest first; a tap puts the result into the current line.
class HistoryPage extends StatelessWidget {
  const new({required this.calculator, super.key});

  final Calculator calculator;

  Future<void> _clear(BuildContext context) async {
    final sure = await confirmDestructive(
      context,
      title: 'Clear history?',
      message: 'All past calculations will be deleted.',
      confirmLabel: 'Clear',
    );
    if (sure) calculator.clearHistory();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: calculator,
    builder: (context, _) {
      final entries = calculator.history;
      return Scaffold(
        appBar: AppBar(
          title: const Text('History'),
          actions: [
            if (entries.isNotEmpty)
              IconButton(
                tooltip: 'Clear history',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _clear(context),
              ),
          ],
        ),
        body: entries.isEmpty
            ? const EmptyState(
                icon: Icons.history,
                title: 'No history yet',
                message: 'Finished calculations appear here.',
              )
            : ListView.builder(
                itemCount: entries.length,
                itemBuilder: (context, i) => ListTile(
                  title: Text(entries[i].result, textAlign: TextAlign.end),
                  subtitle: Text(entries[i].expression, textAlign: TextAlign.end),
                  onTap: () {
                    calculator.type(entries[i].result);
                    Navigator.of(context).pop();
                  },
                ),
              ),
      );
    },
  );
}
