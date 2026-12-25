import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/product.dart';
import '../utils/constants.dart';
import '../viewmodels/inventory_viewmodel.dart';
import 'widgets.dart';

class ProductFormPage extends StatefulWidget {
  const ProductFormPage({super.key, this.product, this.initialBarcode});
  final Product? product;

  /// Pre-fills the barcode (used by the counter when an unknown barcode is checked in).
  final String? initialBarcode;
  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _qty, _cost, _notes, _date, _barcode;
  late String _category, _unit;
  DateTime? _expiry;
  String? _newImagePath;
  late final String _id;

  @override
  void initState() {
    super.initState();
    final e = widget.product;
    _id = e?.id ?? const Uuid().v4();
    _name = TextEditingController(text: e?.name ?? '');
    _qty = TextEditingController(text: e?.quantity.toString() ?? '');
    _cost = TextEditingController(text: e == null ? '' : e.unitCost.toStringAsFixed(2));
    _notes = TextEditingController(text: e?.notes ?? '');
    _barcode = TextEditingController(text: e?.barcode ?? widget.initialBarcode ?? '');
    _expiry = e?.expiryDate;
    _date = TextEditingController(text: e == null ? '' : DateFormat('d MMM yyyy').format(e.expiryDate));
    _category = e?.category ?? productCategories.first;
    _unit = e?.unit ?? 'pcs';
  }

  @override
  void dispose() {
    for (final c in [_name, _qty, _cost, _notes, _date, _barcode]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 80);
    if (x == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'product_images'))..createSync(recursive: true);
    final saved = await File(x.path).copy(p.join(folder.path, '$_id-${DateTime.now().millisecondsSinceEpoch}.jpg'));
    setState(() => _newImagePath = saved.path);
  }

  void _imageSheet() => showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Wrap(children: [
        ListTile(leading: const Icon(Icons.photo_camera), title: const Text('Take a photo'),
            onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.camera); }),
        ListTile(leading: const Icon(Icons.photo_library), title: const Text('Choose from gallery'),
            onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.gallery); }),
      ]),
    ),
  );

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now.add(const Duration(days: 7)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (d != null) {
      setState(() {
        _expiry = d;
        _date.text = DateFormat('d MMM yyyy').format(d);
      });
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final e = widget.product;
    final item = Product(
      id: _id,
      storeId: e?.storeId ?? context.read<InventoryViewModel>().storeId!,
      name: _name.text.trim(),
      category: _category,
      quantity: int.parse(_qty.text.trim()),
      unit: _unit,
      unitCost: double.parse(_cost.text.trim().isEmpty ? '0' : _cost.text.trim()),
      expiryDate: _expiry!,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      barcode: _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
      // a new photo must be (re)uploaded, so clear the old remote URL
      imageUrl: _newImagePath != null ? null : e?.imageUrl,
      localImagePath: _newImagePath ?? e?.localImagePath,
    );
    await context.read<InventoryViewModel>().save(item);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.product;
    final preview = Product(
      id: _id, storeId: '', name: '', category: '', quantity: 0, unit: '', unitCost: 0,
      expiryDate: DateTime.now(), imageUrl: e?.imageUrl, localImagePath: _newImagePath ?? e?.localImagePath,
    );
    return Scaffold(
      appBar: AppBar(title: Text(e == null ? 'Add product' : 'Edit product')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Center(
                child: InkWell(
                  onTap: _imageSheet,
                  child: Column(children: [
                    ProductThumb(product: preview, size: 120),
                    const SizedBox(height: 4),
                    const Text('Tap to add photo'),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name, textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Product name *'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'Enter a product name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _barcode,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Barcode (optional)', prefixIcon: Icon(Icons.qr_code),
                  helperText: 'Used by the counter to check items in and out',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [for (final c in productCategories) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) => setState(() => _category = v!),
              ),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _qty, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Quantity *'),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      return (n == null || n < 0) ? 'Whole number >= 0' : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [for (final u in productUnits) DropdownMenuItem(value: u, child: Text(u))],
                    onChanged: (v) => setState(() => _unit = v!),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Cost per unit (RM)', prefixText: 'RM '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = double.tryParse(v.trim());
                  return (n == null || n < 0) ? 'Enter a valid amount' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _date, readOnly: true, onTap: _pickDate,
                decoration: const InputDecoration(labelText: 'Expiry date *', suffixIcon: Icon(Icons.calendar_today)),
                validator: (_) => _expiry == null ? 'Select an expiry date' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes, maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save product')),
            ]),
          ),
        ),
      ),
    );
  }
}
