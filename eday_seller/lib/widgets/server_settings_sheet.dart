import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../data/server_config.dart';

/// Opens the sheet and applies the new address to the repository + saves it.
/// Returns true if the address changed.
Future<bool> openServerSettings(BuildContext context) async {
  final repository = context.read<SellerRepository>();
  final config = context.read<ServerConfig>();
  final url = await showServerSettingsSheet(context, repository.baseUrl);
  if (url == null || url == repository.baseUrl) return false;
  repository.baseUrl = url;
  await config.save(url);
  return true;
}

/// Bottom sheet: server address + presets + "Test connection".
/// Returns the new URL (already normalized) or null if closed.
Future<String?> showServerSettingsSheet(
  BuildContext context,
  String currentUrl,
) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ServerSettingsSheet(currentUrl: currentUrl),
  );
}

class _ServerSettingsSheet extends StatefulWidget {
  const _ServerSettingsSheet({required this.currentUrl});

  final String currentUrl;

  @override
  State<_ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends State<_ServerSettingsSheet> {
  late final _controller = TextEditingController(text: widget.currentUrl);
  bool _testing = false;
  String? _result;
  bool _ok = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final url = ServerConfig.normalize(_controller.text);
    _controller.text = url;
    setState(() {
      _testing = true;
      _result = null;
    });
    try {
      await SellerRepository(baseUrl: url).ping();
      _ok = true;
      _result = 'Connected to $url';
    } on ApiException catch (e) {
      _ok = false;
      _result = e.message;
    }
    if (mounted) setState(() => _testing = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Server address',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'The laptop runs the server (npm start in shop/server). '
              'Both apps and the website use the same database.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'API address',
                hintText: 'http://192.168.137.1:3000/api',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
            ),
            const SizedBox(height: 12),
            for (final preset in ServerConfig.presets)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bolt_outlined),
                title: Text(preset.label),
                subtitle: Text('${preset.url}\n${preset.hint}'),
                isThreeLine: true,
                onTap: () => setState(() {
                  _controller.text = preset.url;
                  _result = null;
                }),
              ),
            if (_result != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_ok ? Colors.green : Colors.red).withValues(
                    alpha: 0.1,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      _ok ? Icons.check_circle : Icons.error_outline,
                      color: _ok ? Colors.green : Colors.red,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_result!)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _testing ? null : _test,
                    icon: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('Test'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context)
                            .pop(ServerConfig.normalize(_controller.text)),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
