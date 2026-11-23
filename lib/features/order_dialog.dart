import 'dart:math';

import 'package:flutter/material.dart';

import '../core/easyresto_api.dart';
import 'resto_style.dart';

String orderRequestId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class OrderDialog extends StatefulWidget {
  const OrderDialog({
    required this.menu,
    required this.tables,
    this.order,
    this.table,
    super.key,
  });

  final List<Json> menu;
  final List<Json> tables;
  final Json? order;
  final String? table;

  @override
  State<OrderDialog> createState() => _OrderDialogState();
}

const _categories = {
  'Entrées': Icons.soup_kitchen_outlined,
  'Plats': Icons.restaurant_outlined,
  'Desserts': Icons.cake_outlined,
  'Boissons': Icons.local_bar_outlined,
};

String _categoryOf(Json item) {
  final name = item['category']?.toString().trim();
  if (name == null || name.isEmpty) return 'Plats';
  final normalized = name
      .toLowerCase()
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll('œ', 'oe');
  if (RegExp(r'^(entree|starter|appetizer|hors.d.oeuvre)').hasMatch(normalized))
    return 'Entrées';
  if (RegExp(r'^(plat|main)').hasMatch(normalized)) return 'Plats';
  if (RegExp(r'^dessert').hasMatch(normalized)) return 'Desserts';
  if (RegExp(
    r'^(boisson|drink|beverage|vin|biere|cocktail|aperitif|cafe|the|soft)',
  ).hasMatch(normalized))
    return 'Boissons';
  return name;
}

class _OrderLine {
  _OrderLine(this.item);
  final Json item;
  int quantity = 1;
  String option = '';
  String note = '';

  Json toJson() => {
    'id': item['id'].toString(),
    'quantity': quantity,
    'note': [option, note.trim()].where((part) => part.isNotEmpty).join(' · '),
  };
}

class _OrderDialogState extends State<OrderDialog> {
  late String? _table = widget.table;
  late bool _choosingTable = widget.order == null && widget.table == null;
  late final _catalog = <String, List<Json>>{
    for (final category in _categories.keys) category: [],
  };
  final _lines = <String, _OrderLine>{};
  bool _reviewing = false;
  String? _category;
  String _note = '';

  @override
  void initState() {
    super.initState();
    for (final item in widget.menu) {
      _catalog.putIfAbsent(_categoryOf(item), () => []).add(item);
    }
  }

  String get _tableName =>
      (widget.order?['tableName'] ??
              widget.tables
                  .where((row) => row['id'].toString() == _table)
                  .firstOrNull?['name'])
          ?.toString() ??
      'À emporter';

  double _price(Json item) => double.tryParse(item['price'].toString()) ?? 0;
  String _money(double amount, String currency) =>
      '${amount.toStringAsFixed(2).replaceAll('.', ',')} ${currency == 'EUR' ? '€' : currency}';

  int get _count => _lines.values.fold(0, (sum, line) => sum + line.quantity);

  void _increment(Json item) {
    final id = item['id'].toString();
    setState(() {
      final line = _lines[id];
      if (line == null) {
        if (_lines.length < 50) _lines[id] = _OrderLine(item);
      } else if (line.quantity < 65535) {
        line.quantity++;
      }
    });
  }

  void _decrement(String id) {
    final line = _lines[id];
    if (line == null) return;
    setState(() {
      if (line.quantity == 1) {
        _lines.remove(id);
      } else {
        line.quantity--;
      }
    });
  }

  void _send() {
    if (_lines.isEmpty) return;
    Navigator.pop(context, <String, Object?>{
      if (widget.order == null) ...{
        'table': _table,
        'requestId': orderRequestId(),
        'note': _note.trim(),
      },
      'items': [for (final line in _lines.values) line.toJson()],
    });
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.order != null;
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: SizedBox(
        width: 1000,
        height: 700,
        child: RestoGlass(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 740;
              final review = _reviewing && !wide;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Row(
                      children: [
                        const RestoLogo(size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            editing
                                ? 'Ajouter des articles'
                                : 'Nouvelle commande',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Fermer',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (!_choosingTable)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.table_restaurant_outlined,
                            color: restoGreen,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _tableName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (!editing)
                            TextButton(
                              onPressed: () => setState(() {
                                _choosingTable = true;
                                _reviewing = false;
                              }),
                              child: const Text('Modifier la table'),
                            ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: _choosingTable
                        ? _tablePicker(wide)
                        : wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 3, child: _menu()),
                              const VerticalDivider(width: 1),
                              Expanded(flex: 2, child: _basket()),
                            ],
                          )
                        : review
                        ? _basket()
                        : _menu(),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: _choosingTable
                        ? FilledButton.icon(
                            onPressed: _table == null
                                ? null
                                : () => setState(() => _choosingTable = false),
                            icon: const Icon(Icons.arrow_forward),
                            label: const Text('Voir le menu'),
                          )
                        : Row(
                            children: [
                              if (review) ...[
                                IconButton(
                                  tooltip: 'Retour au menu',
                                  onPressed: () =>
                                      setState(() => _reviewing = false),
                                  icon: const Icon(Icons.arrow_back),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _lines.isEmpty
                                      ? null
                                      : wide || review
                                      ? _send
                                      : () => setState(() => _reviewing = true),
                                  icon: Icon(
                                    wide || review
                                        ? Icons.send_outlined
                                        : Icons.shopping_basket_outlined,
                                  ),
                                  label: Text(
                                    wide || review
                                        ? editing
                                              ? 'Ajouter à la commande'
                                              : 'Envoyer en cuisine'
                                        : 'Votre commande · $_count',
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _tablePicker(bool wide) {
    final theme = Theme.of(context);
    final tables = [
      ...widget.tables,
      <String, Object?>{'id': '', 'name': 'À emporter'},
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Choisir une table',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        if (wide)
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth / 180).floor().clamp(2, 5);
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final table in tables)
                    SizedBox(
                      width:
                          (constraints.maxWidth - (columns - 1) * 10) / columns,
                      child: _tableOption(table),
                    ),
                ],
              );
            },
          )
        else
          for (final table in tables) _tableOption(table),
      ],
    );
  }

  Widget _tableOption(Json table) {
    final id = table['id'].toString();
    final selected = _table == id;
    final occupied = const {true, 1, '1'}.contains(table['occupied']);
    final info = [
      if (table['area'] != null) table['area'],
      if (table['seats'] != null) '${table['seats']} places',
      if (table.containsKey('occupied')) occupied ? 'Occupée' : 'Libre',
    ].join(' · ');
    return Card(
      color: selected ? const Color(0xffd8e9df) : const Color(0xbfffffff),
      child: ListTile(
        selected: selected,
        leading: Icon(
          id.isEmpty
              ? Icons.takeout_dining_outlined
              : Icons.table_restaurant_outlined,
          color: restoGreen,
        ),
        title: Text(
          table['name'].toString(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: info.isEmpty ? null : Text(info),
        trailing: selected
            ? const Icon(Icons.check_circle, color: restoGreen)
            : null,
        onTap: () => setState(() => _table = id),
      ),
    );
  }

  Widget _menu() {
    final active =
        _category ??
        _catalog.entries
            .where((entry) => entry.value.isNotEmpty)
            .firstOrNull
            ?.key ??
        'Plats';
    final items = _catalog[active] ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              for (final label in _catalog.keys)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    avatar: Icon(
                      _categories[label] ?? Icons.restaurant_menu,
                      size: 17,
                    ),
                    label: Text(label),
                    selected: label == active,
                    onSelected: (_) => setState(() => _category = label),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Aucun article disponible dans cette catégorie.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  key: ValueKey(active),
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final id = item['id'].toString();
                    final quantity = _lines[id]?.quantity ?? 0;
                    final currency = item['currency']?.toString() ?? 'EUR';
                    return Card(
                      child: ListTile(
                        title: Text(
                          item['name'].toString(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          [
                            if (item['description']
                                case final String description
                                when description.trim().isNotEmpty)
                              description,
                            if (item['allergens'] case final String allergens
                                when allergens.trim().isNotEmpty)
                              'Allergènes · $allergens',
                            _money(_price(item), currency),
                          ].join('\n'),
                        ),
                        trailing: _quantityControls(item, quantity),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _quantityControls(Json item, int quantity) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (quantity > 0) ...[
        IconButton(
          tooltip: 'Retirer ${item['name']}',
          onPressed: () => _decrement(item['id'].toString()),
          icon: const Icon(Icons.remove),
        ),
        Text('$quantity', style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
      IconButton.filledTonal(
        tooltip: 'Ajouter ${item['name']}',
        onPressed: quantity >= 65535 || (quantity == 0 && _lines.length >= 50)
            ? null
            : () => _increment(item),
        icon: const Icon(Icons.add),
      ),
    ],
  );

  Widget _basket() {
    final currency = widget.menu.firstOrNull?['currency']?.toString() ?? 'EUR';
    final total = _lines.values.fold<double>(
      0,
      (sum, line) => sum + _price(line.item) * line.quantity,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'Votre commande',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              if (_lines.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Ajoutez un article depuis le menu.'),
                ),
              for (final line in _lines.values)
                Card(
                  key: ValueKey(line.item['id']),
                  child: ExpansionTile(
                    visualDensity: VisualDensity.compact,
                    title: Text(
                      line.item['name'].toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${line.quantity} × ${_money(_price(line.item), currency)}',
                    ),
                    children: [_lineDetails(line)],
                  ),
                ),
              if (widget.order == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: TextFormField(
                    initialValue: _note,
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Note de commande',
                    ),
                    onChanged: (value) => _note = value,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                _money(total, currency),
                style: const TextStyle(
                  color: restoGreen,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _lineDetails(_OrderLine line) {
    final options = (line.item['optionsText']?.toString() ?? '')
        .split(RegExp(r'\r?\n'))
        .map((text) => text.trim())
        .where((text) => text.isNotEmpty)
        .toSet();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _quantityControls(line.item, line.quantity),
          ),
          if (options.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: line.option,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Option du plat'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Sans option')),
                for (final option in options)
                  DropdownMenuItem(
                    value: option,
                    child: Text(option, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => line.option = value ?? '',
            ),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: line.note,
            decoration: const InputDecoration(labelText: 'Note de préparation'),
            maxLength: options.isEmpty ? 500 : 340,
            onChanged: (value) => line.note = value,
          ),
        ],
      ),
    );
  }
}
