import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_strings.dart';
import '../../data/models/location_model.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/product_viewmodel.dart';
import '../../viewmodels/settings_viewmodel.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _thresholdController;

  @override
  void initState() {
    super.initState();
    _thresholdController = TextEditingController(
      text: context.read<SettingsViewModel>().globalLowStockThreshold.toString(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SettingsViewModel>().loadLocations();
    });
  }

  @override
  void dispose() {
    _thresholdController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final settingsVM = context.watch<SettingsViewModel>();
    final authVM = context.watch<AuthViewModel>();
    final user = authVM.currentUser;
    final textTheme = Theme.of(context).textTheme;

    final myLocation = settingsVM.locations
        .where((l) => l.id == user?.defaultLocationId)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Text(context.tr('profile'), style: textTheme.titleLarge),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(user?.name ?? 'Guest User'),
            subtitle: Text([
              user?.email ?? '',
              '${context.tr('default_location')}: ${myLocation?.name ?? context.tr('none')}',
            ].join('\n')),
            isThreeLine: true,
            trailing: Chip(label: Text(user?.role ?? 'Staff')),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Icons.edit),
              label: Text(context.tr('edit_profile')),
              onPressed: user == null ? null : () => _editProfile(settingsVM.locations),
            ),
          ),
          const Divider(height: 32),

          Text(context.tr('preferences'), style: textTheme.titleLarge),
          SwitchListTile(
            title: Text(context.tr('dark_theme')),
            value: settingsVM.isDarkMode,
            onChanged: settingsVM.toggleTheme,
          ),
          ListTile(
            title: Text(context.tr('language')),
            trailing: DropdownButton<String>(
              value: settingsVM.languageCode,
              items: [
                for (final entry in SettingsViewModel.supportedLanguages.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (code) {
                if (code != null) settingsVM.setLanguage(code);
              },
            ),
          ),
          ListTile(
            title: Text(context.tr('default_threshold')),
            subtitle: Text(context.tr('default_threshold_hint')),
            trailing: SizedBox(
              width: 80,
              child: TextField(
                controller: _thresholdController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                onSubmitted: (val) async {
                  final parsed = int.tryParse(val);
                  final ok = parsed != null && await settingsVM.updateThreshold(parsed);
                  if (!ok) {
                    _thresholdController.text =
                        settingsVM.globalLowStockThreshold.toString();
                    _showMessage('Enter a whole number of 0 or more.');
                  }
                },
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.warning_amber_rounded),
            title: Text(context.tr('product_thresholds')),
            trailing: const Icon(Icons.chevron_right),
            onTap: _editProductThresholds,
          ),
          const Divider(height: 32),

          Row(
            children: [
              Expanded(child: Text(context.tr('locations'), style: textTheme.titleLarge)),
              if (authVM.isManager)
                TextButton.icon(
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(context.tr('add_location')),
                  onPressed: () => _editLocation(null),
                ),
            ],
          ),
          for (final loc in settingsVM.locations)
            ListTile(
              leading: Icon(loc.isWarehouse ? Icons.warehouse : Icons.store),
              title: Text(loc.name),
              subtitle: Text(loc.code),
              trailing: authVM.isManager
                  ? IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: context.tr('edit_location'),
                      onPressed: () => _editLocation(loc),
                    )
                  : null,
            ),
          const Divider(height: 32),

          FilledButton.tonalIcon(
            icon: const Icon(Icons.logout),
            label: Text(context.tr('logout')),
            onPressed: () async {
              await authVM.logout();
              if (context.mounted) Navigator.pushReplacementNamed(context, '/login');
            },
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile(List<LocationModel> locations) async {
    final authVM = context.read<AuthViewModel>();
    final user = authVM.currentUser!;
    final nameController = TextEditingController(text: user.name);
    String? locationId = user.defaultLocationId;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(dialogContext.tr('edit_profile')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(labelText: dialogContext.tr('name')),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: locations.any((l) => l.id == locationId) ? locationId : null,
                decoration: InputDecoration(labelText: dialogContext.tr('default_location')),
                items: [
                  DropdownMenuItem(value: null, child: Text(dialogContext.tr('none'))),
                  for (final l in locations)
                    DropdownMenuItem(value: l.id, child: Text(l.name)),
                ],
                onChanged: (v) => setDialogState(() => locationId = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(dialogContext.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(dialogContext.tr('save')),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text.trim();
    nameController.dispose();
    if (saved != true || name.isEmpty) return;

    final ok = await authVM.updateProfile(name: name, defaultLocationId: locationId);
    if (!ok && mounted && authVM.errorMessage != null) {
      _showMessage(authVM.errorMessage!);
    }
  }

  Future<void> _editLocation(LocationModel? existing) async {
    final settingsVM = context.read<SettingsViewModel>();
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    bool isWarehouse = existing?.isWarehouse ?? false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(dialogContext.tr(existing == null ? 'add_location' : 'edit_location')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(labelText: dialogContext.tr('location_name')),
              ),
              TextField(
                controller: codeController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: dialogContext.tr('location_code')),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(dialogContext.tr('is_warehouse')),
                value: isWarehouse,
                onChanged: (v) => setDialogState(() => isWarehouse = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(dialogContext.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(dialogContext.tr('save')),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text;
    final code = codeController.text;
    nameController.dispose();
    codeController.dispose();
    if (saved != true) return;

    final ok = await settingsVM.saveLocation(
      existing: existing,
      name: name,
      code: code,
      isWarehouse: isWarehouse,
    );
    if (!ok && mounted) _showMessage(settingsVM.errorMessage ?? 'Could not save the location.');
  }

  Future<void> _editProductThresholds() async {
    final productVM = context.read<ProductViewModel>();
    await productVM.loadProducts();
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (sheetContext, scrollController) {
          final vm = sheetContext.watch<ProductViewModel>();
          final products = [...vm.allProducts]
            ..sort((a, b) => a.name.compareTo(b.name));
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(sheetContext.tr('product_thresholds'),
                    style: Theme.of(sheetContext).textTheme.titleMedium),
              ),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: products.length,
                  itemBuilder: (_, i) {
                    final p = products[i];
                    return ListTile(
                      title: Text(p.name),
                      subtitle: Text('${vm.getProductStock(p.id)} ${sheetContext.tr('units')}'),
                      trailing: SizedBox(
                        width: 72,
                        child: TextFormField(
                          key: ValueKey('threshold-${p.id}'),
                          initialValue: p.minStockThreshold.toString(),
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          onFieldSubmitted: (val) async {
                            final parsed = int.tryParse(val);
                            if (parsed == null || parsed < 0) {
                              _showMessage('Enter a whole number of 0 or more.');
                              return;
                            }
                            await vm.updateThreshold(p.id, parsed);
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
