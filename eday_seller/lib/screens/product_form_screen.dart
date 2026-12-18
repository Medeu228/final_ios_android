import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../data/seller_repository.dart';
import '../models/product.dart';
import '../state/products_cubit.dart';
import '../widgets/product_image.dart';
import 'product_actions.dart';

/// Add (product == null) or edit a product. Photo from camera or gallery.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product});

  final Product? product;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  static const _defaultCategories = [
    'Electronics',
    'Clothing',
    'Home',
    'Books',
    'Sports',
    'Accessories',
  ];

  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _category;

  File? _newPhoto; // picked now, not uploaded yet
  late String _existingUrl; // photo that is already on the server
  bool _saving = false;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _title = TextEditingController(text: p?.title ?? '');
    _description = TextEditingController(text: p?.description ?? '');
    _price = TextEditingController(text: p == null ? '' : _priceText(p.price));
    _stock = TextEditingController(text: '${p?.stock ?? 1}');
    _category = TextEditingController(text: p?.category ?? '');
    _existingUrl = p?.imageUrl ?? '';
  }

  static String _priceText(double price) => price == price.roundToDouble()
      ? price.toStringAsFixed(0)
      : price.toStringAsFixed(2);

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _stock.dispose();
    _category.dispose();
    super.dispose();
  }

  // ---------------- photo ----------------

  Future<void> _pick(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280, // big enough for a phone screen
        imageQuality: 80, // JPEG 80% -> a few hundred KB instead of MBs
      );
      if (picked != null && mounted) {
        setState(() => _newPhoto = File(picked.path));
      }
    } on PlatformException catch (e) {
      _snack(e.message ?? 'Could not open the ${source.name}', error: true);
    }
  }

  void _choosePhotoSource() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pick(ImageSource.gallery);
              },
            ),
            if (_newPhoto != null || _existingUrl.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Remove photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() {
                    _newPhoto = null;
                    _existingUrl = '';
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  // ---------------- save ----------------

  static double? _parsePrice(String text) =>
      double.tryParse(text.replaceAll(' ', '').replaceAll(',', '.'));

  void _changeStock(int delta) {
    final current = int.tryParse(_stock.text.trim()) ?? 0;
    final next = (current + delta).clamp(0, 999999);
    setState(() => _stock.text = '$next');
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final input = ProductInput(
      title: _title.text.trim(),
      description: _description.text.trim(),
      price: _parsePrice(_price.text)!,
      stock: int.parse(_stock.text.trim()),
      category: _category.text.trim().isEmpty ? 'Other' : _category.text.trim(),
      imageUrl: _existingUrl,
    );

    setState(() => _saving = true);
    final cubit = context.read<ProductsCubit>();
    try {
      if (_isEdit) {
        await cubit.update(widget.product!, input, photo: _newPhoto);
      } else {
        await cubit.create(input, photo: _newPhoto);
      }
      if (!mounted) return;
      _snack(_isEdit ? 'Changes saved' : '"${input.title}" is on sale now');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final deleted = await confirmDeleteProduct(context, widget.product!);
    if (deleted && mounted) Navigator.of(context).pop();
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: error ? Colors.red.shade700 : null,
        ),
      );
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final myCategories = context.read<ProductsCubit>().state.categories;
    final suggestions = {...myCategories, ..._defaultCategories}.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit product' : 'New product'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'Delete',
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              // ---- photo ----
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Material(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _choosePhotoSource,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_newPhoto != null || _existingUrl.isNotEmpty)
                          ProductImage(
                            file: _newPhoto,
                            url: _existingUrl,
                            borderRadius: 0,
                          )
                        else
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_a_photo_outlined,
                                size: 56,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tap to add a photo',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        if (_newPhoto != null || _existingUrl.isNotEmpty)
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: FilledButton.tonalIcon(
                              onPressed: _choosePhotoSource,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Change'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ---- text fields ----
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 150,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'iPhone 13, 128 GB, blue',
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Condition, size, what is included...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        final price = _parsePrice(v ?? '');
                        if (price == null) return 'Enter a price';
                        if (price <= 0) return 'Must be > 0';
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'Price',
                        suffixText: '₸',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _stock,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      validator: (v) => int.tryParse((v ?? '').trim()) == null
                          ? 'Enter a number'
                          : null,
                      decoration: InputDecoration(
                        labelText: 'In stock',
                        prefixIcon: IconButton(
                          onPressed: () => _changeStock(-1),
                          icon: const Icon(Icons.remove),
                        ),
                        suffixIcon: IconButton(
                          onPressed: () => _changeStock(1),
                          icon: const Icon(Icons.add),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _category,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  hintText: 'Pick one below or type your own',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final category in suggestions)
                    ChoiceChip(
                      label: Text(category),
                      selected: _category.text.trim() == category,
                      onSelected: (_) =>
                          setState(() => _category.text = category),
                    ),
                ],
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Icon(
                          _isEdit ? Icons.save_outlined : Icons.sell_outlined,
                        ),
                  label: Text(
                    _saving
                        ? (_newPhoto != null
                              ? 'Uploading photo...'
                              : 'Saving...')
                        : (_isEdit ? 'Save changes' : 'Put on sale'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
