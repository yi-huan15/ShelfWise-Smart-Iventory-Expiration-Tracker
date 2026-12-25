import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../viewmodels/inventory_viewmodel.dart';
import 'product_form_page.dart';

enum CounterMode { checkOut, checkIn }

class _Entry {
  final String text;
  final Color color;
  final IconData icon;
  final DateTime at = DateTime.now();
  _Entry(this.text, this.color, this.icon);
}

/// Shop counter: scan (or type) a barcode to CHECK OUT (sell) or CHECK IN (restock).
/// Check-out takes stock from the batch that expires first. Everything works offline and
/// syncs later; stock movements are applied on the server as +/- so several tills can
/// sell the same item at the same time.
class ScanCounterPage extends StatefulWidget {
  const ScanCounterPage({super.key});
  @override
  State<ScanCounterPage> createState() => _ScanCounterPageState();
}

class _ScanCounterPageState extends State<ScanCounterPage> {
  final _cam = MobileScannerController(detectionSpeed: DetectionSpeed.normal);
  final _manual = TextEditingController();
  final _log = <_Entry>[];
  CounterMode _mode = CounterMode.checkOut;
  int _qty = 1;
  bool _busy = false;
  String? _lastCode;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  _Entry? _latest;

  @override
  void dispose() {
    _cam.dispose();
    _manual.dispose();
    super.dispose();
  }

  void _add(String text, Color color, IconData icon) {
    final e = _Entry(text, color, icon);
    setState(() {
      _latest = e;
      _log.insert(0, e);
      if (_log.length > 50) _log.removeLast();
    });
  }

  Future<void> _handle(String raw) async {
    final code = raw.trim();
    if (code.isEmpty || _busy) return;
    final now = DateTime.now();
    // the camera sees the same barcode many times per second: ignore repeats within 1.5 s
    if (code == _lastCode && now.difference(_lastAt) < const Duration(milliseconds: 1500)) return;
    _lastCode = code;
    _lastAt = now;
    _busy = true;
    try {
      final vm = context.read<InventoryViewModel>();
      if (_mode == CounterMode.checkOut) {
        final o = await vm.checkOut(code, qty: _qty);
        switch (o.status) {
          case CounterStatus.ok:
            HapticFeedback.lightImpact();
            _add(o.message, Colors.green.shade700, Icons.check_circle);
          case CounterStatus.short:
            HapticFeedback.heavyImpact();
            _add(o.message, Colors.orange.shade800, Icons.warning_amber);
          case CounterStatus.outOfStock:
            HapticFeedback.heavyImpact();
            _add(o.message, Colors.red.shade700, Icons.remove_shopping_cart);
          case CounterStatus.notFound:
            HapticFeedback.heavyImpact();
            _add(o.message, Colors.red.shade700, Icons.help_outline);
        }
        if (o.warning != null) _add(o.warning!, Colors.red.shade700, Icons.dangerous_outlined);
      } else {
        await _checkIn(vm, code);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _checkIn(InventoryViewModel vm, String code) async {
    final batches = vm.batchesFor(code);
    if (batches.isEmpty) {
      _add('New barcode $code - fill in the product details', Colors.blueGrey, Icons.add_box_outlined);
      final added = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (_) => ProductFormPage(initialBarcode: code)));
      if (added == true) _add('New product added (barcode $code)', Colors.green.shade700, Icons.check_circle);
      return;
    }
    final latest = batches.last; // default expiry = newest known batch
    var qty = 1;
    var expiry = latest.expiryDate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Check in: ${latest.name}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Text('Quantity'),
              const Spacer(),
              IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: qty > 1 ? () => setD(() => qty--) : null),
              Text('$qty', style: Theme.of(ctx).textTheme.titleMedium),
              IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => setD(() => qty++)),
            ]),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text('Expiry ${DateFormat('d MMM yyyy').format(expiry)}'),
              subtitle: const Text('Same date = same batch. A new date creates a new batch.'),
              onTap: () async {
                final d = await showDatePicker(
                  context: ctx, initialDate: expiry,
                  firstDate: DateTime.now().subtract(const Duration(days: 30)),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                );
                if (d != null) setD(() => expiry = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Check in')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final o = await vm.checkIn(code, qty, expiry);
    if (o != null) {
      HapticFeedback.lightImpact();
      _add(o.message, Colors.green.shade700, Icons.add_circle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final out = _mode == CounterMode.checkOut;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Counter'),
        actions: [
          IconButton(icon: const Icon(Icons.flashlight_on_outlined), tooltip: 'Torch', onPressed: () => _cam.toggleTorch()),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<CounterMode>(
                segments: const [
                  ButtonSegment(value: CounterMode.checkOut, icon: Icon(Icons.shopping_cart_checkout), label: Text('Check out (sell)')),
                  ButtonSegment(value: CounterMode.checkIn, icon: Icon(Icons.inventory), label: Text('Check in (restock)')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
            ),
            SizedBox(
              height: 190,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: MobileScanner(
                  controller: _cam,
                  onDetect: (capture) {
                    final code = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
                    if (code != null) _handle(code);
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _manual,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Type barcode', prefixIcon: Icon(Icons.keyboard), isDense: true),
                    onSubmitted: (v) { _handle(v); _manual.clear(); },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: () { _handle(_manual.text); _manual.clear(); }, child: Text(out ? 'Sell' : 'Add')),
              ]),
            ),
            if (out)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('Quantity per scan'),
                IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: _qty > 1 ? () => setState(() => _qty--) : null),
                Text('$_qty', style: Theme.of(context).textTheme.titleMedium),
                IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => setState(() => _qty++)),
              ]),
            if (_latest != null)
              Card(
                color: _latest!.color.withOpacity(0.12),
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: ListTile(
                  leading: Icon(_latest!.icon, color: _latest!.color, size: 32),
                  title: Text(_latest!.text, style: TextStyle(color: _latest!.color, fontWeight: FontWeight.w600)),
                ),
              ),
            const Divider(),
            Expanded(
              child: _log.isEmpty
                  ? const Center(child: Text('Scan a barcode or type it to begin.'))
                  : ListView.builder(
                      itemCount: _log.length,
                      itemBuilder: (_, i) {
                        final e = _log[i];
                        return ListTile(
                          dense: true,
                          leading: Icon(e.icon, color: e.color, size: 20),
                          title: Text(e.text),
                          trailing: Text(DateFormat('HH:mm:ss').format(e.at), style: Theme.of(context).textTheme.bodySmall),
                        );
                      },
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}
