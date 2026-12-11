/// Navigation : Catalogue, panier et envoi des commandes natives.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/easyresto_api.dart';
import 'resto_style.dart';

const orderPaymentMethods = {
  'counter': 'Paiement après le service',
  'card': 'Paiement par carte',
  'cash': 'Paiement en espèces',
};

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
    this.inline = false,
    this.showHeader = true,
    this.darkMode = true,
    this.onThemeChanged,
    this.onSubmit,
    this.onClose,
    super.key,
  });

  final List<Json> menu;
  final List<Json> tables;
  final Json? order;
  final String? table;
  final bool inline;
  final bool showHeader;
  final bool darkMode;
  final ValueChanged<bool>? onThemeChanged;
  final ValueChanged<Json>? onSubmit;
  final VoidCallback? onClose;

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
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
      .replaceAll('Å“', 'oe');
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

  /// toJson : regroupe le traitement de toJson dans ce flux.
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
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  /// Initialise les donnees et abonnements du composant.
  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    for (final item in widget.menu) {
      _catalog.putIfAbsent(_categoryOf(item), () => []).add(item);
    }
  }

  /// Libere les ressources et ecouteurs detenus par le composant.
  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  String get _tableName =>
      (widget.order?['tableName'] ??
              widget.tables
                  .where((row) => row['id'].toString() == _table)
                  .firstOrNull?['name'])
          ?.toString() ??
      'À emporter';

  String get _tableArea => widget.tables
      .where((row) => row['id'].toString() == _table)
      .firstOrNull?['area']
      ?.toString() ??
      'Salle';

  String get _dateLabel {
    const months = [
      'Jan', 'Fev', 'Mar', 'Avr', 'Mai', 'Juin',
      'Juil', 'Aout', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hour = _now.hour.toString().padLeft(2, '0');
    final minute = _now.minute.toString().padLeft(2, '0');
    return '${_now.day} ${months[_now.month - 1]} ${_now.year}  |  $hour:$minute';
  }

  double _price(Json item) => double.tryParse(item['price'].toString()) ?? 0;
  String _money(double amount, String currency) =>
      '${amount.toStringAsFixed(2).replaceAll('.', ',')} ${currency == 'EUR' ? '€' : currency}';

  int get _count => _lines.values.fold(0, (sum, line) => sum + line.quantity);

  String get _currency => widget.menu.firstOrNull?['currency']?.toString() ?? 'EUR';

  int get _totalCents => _lines.values.fold(
    0,
    (sum, line) => sum + (_price(line.item) * 100).round() * line.quantity,
  );

  /// _increment : regroupe le traitement de _increment dans ce flux.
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

  /// _decrement : regroupe le traitement de _decrement dans ce flux.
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

  /// _send : regroupe le traitement de _send dans ce flux.
  Future<void> _send() async {
    if (_lines.isEmpty) return;
    String? paymentMethod;
    final totalCents = _totalCents;
    if (widget.order == null) {
      paymentMethod = await _choosePayment(totalCents);
      if (!mounted || paymentMethod == null) return;
    }
    final body = <String, Object?>{
      if (widget.order == null) ...{
        'table': _table,
        'requestId': orderRequestId(),
        'note': _note.trim(),
        'paymentMethod': paymentMethod,
        if (paymentMethod == 'card') 'paymentConfirmed': true,
        'expectedTotalCents': totalCents,
        'currency': _currency,
      },
      'items': [for (final line in _lines.values) line.toJson()],
    };
    if (widget.inline) {
      widget.onSubmit?.call(body);
    } else {
      Navigator.pop(context, body);
    }
  }

  Future<String?> _choosePayment(int totalCents) {
    final deferredPayment = _table?.isNotEmpty == true
        ? 'Après le service, le client peut présenter son ticket au comptoir ou régler à table.'
        : 'Le client pourra régler au comptoir en présentant son ticket.';
    var method = 'counter';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const Text('Mode de règlement'),
          content: RadioGroup<String>(
            groupValue: method,
            onChanged: (value) {
              if (value != null) update(() => method = value);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Total de la commande : ${_money(totalCents / 100, _currency)}'),
                for (final option in ['counter', 'card'])
                  RadioListTile<String>(
                    value: option,
                    title: Text(orderPaymentMethods[option]!),
                    contentPadding: EdgeInsets.zero,
                  ),
                Text(method == 'card'
                    ? 'Après le paiement sur votre terminal, validez pour envoyer la commande en cuisine.'
                    : deferredPayment),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Retour'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, method),
              child: Text(method == 'card'
                  ? 'Valider la carte et envoyer'
                  : 'Envoyer en cuisine'),
            ),
          ],
        ),
      ),
    );
  }

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final editing = widget.order != null;
    final baseTheme = Theme.of(context);
    final dark = restoIsDark(context);
    final textColor = restoTextColor(context);
    final theme = baseTheme.copyWith(
      brightness: baseTheme.brightness,
      colorScheme: baseTheme.colorScheme.copyWith(
        brightness: baseTheme.brightness,
        primary: dark ? const Color(0xff8cdbb4) : restoGreen,
        onPrimary: dark ? const Color(0xff12231d) : Colors.white,
        onSurface: textColor,
        surface: dark ? const Color(0xff172821) : const Color(0xfff9fbf6),
      ),
      textTheme: baseTheme.textTheme.apply(
        bodyColor: textColor,
        displayColor: textColor,
      ),
    );
    final surface = RestoGlass(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 740;
              final review = _reviewing && !wide;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showHeader) ...[
                    _posHeader(wide: wide, editing: editing),
                    const Divider(height: 1),
                  ],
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
                                        ? editing ? Icons.send_outlined : Icons.point_of_sale_outlined
                                        : Icons.shopping_basket_outlined,
                                  ),
                                  label: Text(
                                    wide || review
                                        ? editing
                                              ? 'Ajouter à la commande'
                                              : 'Choisir le paiement'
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
        );
    return Theme(
      data: theme,
      child: widget.inline
          ? SizedBox.expand(child: surface)
          : Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 14,
              ),
              child: SizedBox(
                width: min(1000.0, MediaQuery.sizeOf(context).width - 24),
                height: min(700.0, MediaQuery.sizeOf(context).height - 28),
                child: surface,
              ),
            ),
    );
  }

  /// _posHeader : regroupe le traitement de _posHeader dans ce flux.
  Widget _posHeader({required bool wide, required bool editing}) {
    final dark = restoIsDark(context);
    final accent = restoAccentColor(context);
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const RestoLogo(size: 38),
        const SizedBox(width: 9),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            RestoBrandText(style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            Text(editing ? 'Modifier le ticket' : 'Point de vente',
                style: TextStyle(color: restoMutedColor(context), fontSize: 11)),
          ],
        ),
      ],
    );
    final room = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: editing ? null : () => setState(() => _choosingTable = true),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: dark ? const Color(0x55283f35) : const Color(0xffe7f5f2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? const Color(0x668cdbb4) : const Color(0xffb7ddd5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.table_restaurant_outlined, color: accent, size: 20),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_tableArea, style: TextStyle(fontSize: 11, color: restoMutedColor(context))),
                Text(_tableName, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
            if (!editing) ...[
              const SizedBox(width: 8),
              Icon(Icons.swap_horiz, size: 19, color: accent),
            ],
          ],
        ),
      ),
    );
    final date = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: dark ? const Color(0x5516221d) : const Color(0xfff5f6f2),
        border: Border.all(
          color: dark ? const Color(0x558da99a) : const Color(0xffd7ded9),
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.schedule, size: 17, color: restoMutedColor(context)),
        const SizedBox(width: 7),
        Text(_dateLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
    final close = IconButton(
      tooltip: 'Fermer',
      onPressed: widget.inline ? widget.onClose : () => Navigator.pop(context),
      icon: const Icon(Icons.close),
    );
    final themeSelector = RestoThemeSelector(
      darkMode: widget.darkMode,
      onChanged: widget.onThemeChanged,
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(children: [
          brand,
          const SizedBox(width: 16),
          room,
          const Spacer(),
          date,
          const SizedBox(width: 12),
          themeSelector,
          close,
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      child: Column(children: [
        Row(children: [brand, const Spacer(), themeSelector, close]),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8,
            children: [room, date]),
      ]),
    );
  }

  /// _tablePicker : regroupe le traitement de _tablePicker dans ce flux.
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

  /// _tableOption : regroupe le traitement de _tableOption dans ce flux.
  Widget _tableOption(Json table) {
    final dark = restoIsDark(context);
    final id = table['id'].toString();
    final selected = _table == id;
    final occupied = const {true, 1, '1'}.contains(table['occupied']);
    final info = [
      if (table['area'] != null) table['area'],
      if (table['seats'] != null) '${table['seats']} places',
      if (table.containsKey('occupied')) occupied ? 'Occupée' : 'Libre',
    ].join(' · ');
    return Card(
      color: selected
          ? (dark ? const Color(0xff29483a) : const Color(0xffd8e9df))
          : restoPanelColor(context),
      child: ListTile(
        selected: selected,
        leading: Icon(
          id.isEmpty
              ? Icons.takeout_dining_outlined
              : Icons.table_restaurant_outlined,
          color: restoAccentColor(context),
        ),
        title: Text(
          table['name'].toString(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: info.isEmpty ? null : Text(info),
        trailing: selected
            ? Icon(Icons.check_circle, color: restoAccentColor(context))
            : null,
        onTap: () => setState(() => _table = id),
      ),
    );
  }

  /// _menu : regroupe le traitement de _menu dans ce flux.
  Widget _menu() {
    final dark = restoIsDark(context);
    final active =
        _category ??
        _catalog.entries
            .where((entry) => entry.value.isNotEmpty)
            .firstOrNull
            ?.key ??
        'Plats';
    final items = _catalog[active] ?? const [];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final grid = items.isEmpty
        ? const Center(child: Text('Aucun article disponible dans cette categorie.'))
        : GridView.builder(
            key: ValueKey(active),
            padding: const EdgeInsets.all(12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: wide ? 3 : 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.35,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) =>
                _productTile(items[index], index, active),
          );

    if (wide) {
      return Row(
        children: [
          SizedBox(
            width: 112,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 12, 6, 12),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 4, 10),
                  child: Text('MENU', style: TextStyle(
                    color: dark ? const Color(0xffa4ddc1) : restoGreen,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1, fontSize: 12,
                  )),
                ),
                for (final label in _catalog.keys)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
      color: label == active
                          ? const Color(0xff235748)
                          : (dark ? const Color(0xaa25362f) : const Color(0xffedf3f0)),
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: () => setState(() => _category = label),
                        child: SizedBox(
                          height: 78,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(_categories[label] ?? Icons.restaurant_menu,
                                  color: label == active
                                      ? (dark ? const Color(0xffa4ddc1) : Colors.white)
                                      : restoMutedColor(context)),
                              const SizedBox(height: 5),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: Text(label, maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: label == active
                                          ? Colors.white
                                          : restoTextColor(context),
                                      fontSize: 11, fontWeight: FontWeight.w700,
                                    )),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: grid),
        ],
      );
    }

    return Column(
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
                    avatar: Icon(_categories[label] ?? Icons.restaurant_menu,
                        size: 17),
                    label: Text(label),
                    selected: label == active,
                    onSelected: (_) => setState(() => _category = label),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: grid),
      ],
    );
  }
  /// _productTile : regroupe le traitement de _productTile dans ce flux.
  Widget _productTile(Json item, int index, String category) {
    const colors = [
      Color(0xff1769c2),
      Color(0xff743bb2),
      Color(0xffdf4c1e),
      Color(0xffbd2834),
      Color(0xff27844a),
      Color(0xff087f88),
      Color(0xff384fb5),
      Color(0xffa63d72),
    ];
    final id = item['id'].toString();
    final quantity = _lines[id]?.quantity ?? 0;
    final color = colors[index % colors.length];
    final description = item['description']?.toString().trim() ?? '';
    return AnimatedScale(
      scale: quantity > 0 ? 1 : .985,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: Material(
        color: color,
        elevation: quantity > 0 ? 8 : 3,
        shadowColor: color.withValues(alpha: .38),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: quantity >= 65535 || (quantity == 0 && _lines.length >= 50)
              ? null
              : () => _increment(item),
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -30,
                child: Icon(
                  _categories[category] ?? Icons.restaurant,
                  size: 112,
                  color: Colors.white.withValues(alpha: .08),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          item['name'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                          ),
                        ),
                      ),
                    ),
                    if (description.isNotEmpty)
                      Text(
                        description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .82),
                          fontSize: 10,
                        ),
                      ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _money(
                              _price(item),
                              item['currency']?.toString() ?? 'EUR',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.add_circle_outline,
                          color: Colors.white,
                          size: 19,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (quantity > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'x $quantity',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// _quantityControls : regroupe le traitement de _quantityControls dans ce flux.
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

  /// _basket : regroupe le traitement de _basket dans ce flux.
  Widget _basket() {
    final accent = restoAccentColor(context);
    final currency = _currency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xff235748),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text('N° com.', style: TextStyle(
                    color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800,
                  )),
                ),
                Text(
                  widget.order?['number']?.toString() ?? 'NOUVELLE',
                  style: const TextStyle(
                    color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900,
                    letterSpacing: .6,
                  ),
                ),
              ],
            ),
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
                _money(_totalCents / 100, currency),
                style: TextStyle(
                  color: accent,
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

  /// _lineDetails : regroupe le traitement de _lineDetails dans ce flux.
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
