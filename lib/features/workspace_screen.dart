import 'dart:async';

import 'package:flutter/material.dart';

import '../core/easyresto_api.dart';
import 'order_dialog.dart';
import 'resto_style.dart';

const _sections = {
  'orders': ('Commandes', Icons.receipt_long_outlined),
  'kitchen': ('Cuisine', Icons.soup_kitchen_outlined),
  'tables': ('Tables', Icons.table_restaurant_outlined),
  'reservations': ('Réservations', Icons.event_outlined),
  'menu': ('Menu', Icons.restaurant_menu),
  'stock': ('Stocks', Icons.inventory_2_outlined),
  'movements': ('Mouvements', Icons.swap_vert),
  'team': ('Équipe', Icons.group_outlined),
};
const _statuses = {
  'new': 'À préparer',
  'queued': 'À préparer',
  'preparing': 'En préparation',
  'ready': 'Prête',
  'served': 'Servie',
  'cancelled': 'Annulée',
  'booked': 'Réservée',
  'seated': 'Installée',
};
String _value(Json row, String key) => row[key]?.toString() ?? '';

class _FloorGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x247fa28d)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FloorGridPainter oldDelegate) => false;
}

class _IsometricTablePainter extends CustomPainter {
  const _IsometricTablePainter({required this.occupied});
  final bool occupied;

  @override
  void paint(Canvas canvas, Size size) {
    final top = Path()
      ..moveTo(size.width * .08, size.height * .36)
      ..lineTo(size.width * .5, size.height * .08)
      ..lineTo(size.width * .92, size.height * .36)
      ..lineTo(size.width * .5, size.height * .64)
      ..close();
    final side = Path()
      ..moveTo(size.width * .08, size.height * .36)
      ..lineTo(size.width * .5, size.height * .64)
      ..lineTo(size.width * .5, size.height * .78)
      ..lineTo(size.width * .08, size.height * .5)
      ..close();
    final farSide = Path()
      ..moveTo(size.width * .5, size.height * .64)
      ..lineTo(size.width * .92, size.height * .36)
      ..lineTo(size.width * .92, size.height * .5)
      ..lineTo(size.width * .5, size.height * .78)
      ..close();
    final accent = occupied
        ? const Color(0xffe88820)
        : const Color(0xff079da4);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * .5, size.height * .89),
        width: size.width * .7,
        height: size.height * .13,
      ),
      Paint()..color = Colors.black.withValues(alpha: .28),
    );
    final legPaint = Paint()
      ..color = accent.withValues(alpha: .72)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (final point in [
      Offset(size.width * .17, size.height * .44),
      Offset(size.width * .83, size.height * .44),
      Offset(size.width * .5, size.height * .7),
    ]) {
      canvas.drawLine(point, Offset(point.dx, size.height * .94), legPaint);
    }
    canvas.drawPath(side, Paint()..color = accent.withValues(alpha: .48));
    canvas.drawPath(farSide, Paint()..color = accent.withValues(alpha: .66));
    canvas.drawPath(top, Paint()..color = accent);
    canvas.drawPath(
      top,
      Paint()
        ..color = Colors.white.withValues(alpha: .72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _IsometricTablePainter oldDelegate) =>
      oldDelegate.occupied != occupied;
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({
    required this.api,
    required this.account,
    required this.onSignOut,
    required this.onExpired,
    required this.signingOut,
    super.key,
  });
  final EasyRestoApi api;
  final Account account;
  final VoidCallback onSignOut;
  final VoidCallback onExpired;
  final bool signingOut;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final list = widget.account.restaurants;
    final restaurant = list.isEmpty ? null : list[_selected];
    final accountName = widget.account.name.trim();
    return Scaffold(
      backgroundColor: const Color(0xff10201c),
      body: RestoBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: restaurant == null
                ? const Center(child: Text('Aucun etablissement associe a ce compte.'))
                : RestoGlass(
                    dark: true,
                    child: _RestaurantWorkspace(
                      key: ValueKey(restaurant.id),
                      restaurant: restaurant,
                      api: widget.api,
                      onExpired: widget.onExpired,
                      accountName: accountName,
                      signingOut: widget.signingOut,
                      onSignOut: widget.onSignOut,
                      restaurants: list,
                      selectedRestaurant: _selected,
                      onRestaurantSelected: (index) =>
                          setState(() => _selected = index),
                    ),
                  ),
                ),
          ),
        ),
    );
  }
}

class _RestaurantWorkspace extends StatefulWidget {
  const _RestaurantWorkspace({
    required this.restaurant,
    required this.api,
    required this.onExpired,
    required this.accountName,
    required this.signingOut,
    required this.onSignOut,
    required this.restaurants,
    required this.selectedRestaurant,
    required this.onRestaurantSelected,
    super.key,
  });
  final Restaurant restaurant;
  final EasyRestoApi api;
  final VoidCallback onExpired;
  final String accountName;
  final bool signingOut;
  final VoidCallback onSignOut;
  final List<Restaurant> restaurants;
  final int selectedRestaurant;
  final ValueChanged<int> onRestaurantSelected;

  @override
  State<_RestaurantWorkspace> createState() => _RestaurantWorkspaceState();
}

class _RestaurantWorkspaceState extends State<_RestaurantWorkspace> {
  Workspace? _workspace;
  String? _section;
  String? _error;
  bool _busy = false;
  bool _refreshing = false;
  int _loadRevision = 0;
  int _page = 1;
  StreamSubscription<void>? _changes;
  Json? _pendingOrder;
  String? _composerTable;
  DateTime _headerTime = DateTime.now();
  Timer? _headerClock;

  @override
  void initState() {
    super.initState();
    _headerClock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _headerTime = DateTime.now());
    });
    _load();
    final api = widget.api;
    if (api is HttpEasyRestoApi) {
      _changes = api.workspaceChanges(widget.restaurant.id).listen((_) {
        if (mounted) unawaited(_load(background: true));
      });
    }
  }

  @override
  void dispose() {
    _headerClock?.cancel();
    unawaited(_changes?.cancel());
    super.dispose();
  }

  List<String> _visibleSections(Workspace workspace) {
    final allowed = switch (workspace.restaurant.role) {
      'floor' => const {'orders', 'tables', 'reservations'},
      'kitchen' => const {'kitchen'},
      _ => null,
    };
    return _sections.keys
        .where(
          (key) =>
              workspace.sections.containsKey(key) &&
              (allowed == null || allowed.contains(key)),
        )
        .toList();
  }

  Future<void> _load({
    String? section,
    int? page,
    bool background = false,
    Future<void> Function()? mutation,
  }) async {
    if (_busy || (background && _refreshing)) return;
    final requested = section ?? _section;
    final requestedPage = page ?? _page;
    if (background) {
      _refreshing = true;
    } else {
      _busy = true;
      setState(() => _error = null);
    }
    final revision = background ? _loadRevision : ++_loadRevision;
    try {
      await mutation?.call();
      final workspace = await widget.api.workspace(
        widget.restaurant.id,
        section: requested,
        page: requestedPage,
      );
      if (!mounted || revision != _loadRevision) return;
      final sections = _visibleSections(workspace);
      final preferred = switch (workspace.restaurant.role) {
        'kitchen' => 'kitchen',
        'floor' => 'tables',
        'inventory' => 'stock',
        _ => 'orders',
      };
      setState(() {
        _workspace = workspace;
        _section = sections.contains(requested)
            ? requested
            : sections.contains(preferred)
            ? preferred
            : sections.firstOrNull;
        _page = _section == requested ? requestedPage : 1;
      });
    } on ApiError catch (error) {
      if (!mounted || revision != _loadRevision) return;
      if (error.code == 'unauthenticated') {
        widget.onExpired();
      } else {
        setState(() {
          if (error.code == 'restaurant_suspended' ||
              error.code == 'restaurant_not_found') {
            _workspace = null;
          }
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted && revision == _loadRevision) {
        setState(() => _error = const ApiError('service_unavailable').message);
      }
    } finally {
      if (background) {
        _refreshing = false;
      } else if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _action(String name, Json body) => _load(
    mutation: () async {
      await widget.api.action(widget.restaurant.id, name, body);
      if (name == 'order') _pendingOrder = null;
    },
  );

  Future<void> _compose(
    Workspace workspace, {
    Json? order,
    String? table,
  }) async {
    final body = await showDialog<Json>(
      context: context,
      builder: (_) => OrderDialog(
        menu: workspace.choices('menu'),
        tables: workspace.choices('tables'),
        order: order,
        table: table,
      ),
    );
    if (!mounted || body == null) return;
    if (_busy) return;
    if (order == null) {
      _pendingOrder = body;
      _action('order', body);
    } else {
      _action('order-add', {..._orderVersion(order), ...body});
    }
  }

  Json _orderVersion(Json order) => {
    'order': order['number'],
    'version': order['version'],
  };

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Retour'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cancelOrder(Json order) async {
    if (await _confirm('Annuler cette commande ?') && mounted) {
      _action('order-status', {
        'order': order['number'],
        'status': 'cancelled',
      });
    }
  }

  Future<void> _editLine(Json order, Json line, {bool cancel = false}) async {
    final body = {..._orderVersion(order), 'item': line['id']};
    if (cancel) {
      if (await _confirm('Retirer ce plat ?') && mounted) {
        _action('order-line', {...body, 'cancel': true});
      }
      return;
    }
    var input = _value(line, 'quantity');
    final form = GlobalKey<FormState>();
    final quantity = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_value(line, 'name')),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: input,
            decoration: const InputDecoration(labelText: 'Quantité'),
            keyboardType: TextInputType.number,
            onChanged: (value) => input = value,
            validator: (value) {
              final amount = int.tryParse(value?.trim() ?? '');
              return amount != null && amount >= 1 && amount <= 65535
                  ? null
                  : 'Saisissez une quantité entre 1 et 65 535.';
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, int.parse(input.trim()));
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (mounted && quantity != null) {
      _action('order-line', {
        ...body,
        'quantity': quantity,
        'note': line['note'],
      });
    }
  }

  Future<void> _movement(Json row) async {
    final values = await showDialog<Json>(
      context: context,
      builder: (_) => _StockMovement(item: row),
    );
    if (mounted && values != null) _action('movement', values);
  }

  @override
  Widget build(BuildContext context) {
    final workspace = _workspace;
    final section = _section;
    if (workspace == null || section == null) {
      if (_busy) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? 'Aucune rubrique disponible.'),
            TextButton(onPressed: _load, child: const Text('Réessayer')),
          ],
        ),
      );
    }
    final sections = _visibleSections(workspace);
    final rows = workspace.sections[section] ?? const [];
    final pagination = workspace.pagination[section] as Json?;
    final content = Column(
      children: [
        if (workspace.restaurant.canServe && section == 'orders')
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed:
                      _busy ||
                          _pendingOrder != null ||
                          workspace.choices('menu').isEmpty
                      ? null
                      : () => _load(section: 'tables', page: 1),
                  icon: const Icon(Icons.add),
                  label: const Text('Nouvelle commande'),
                ),
                if (_pendingOrder case final pending?)
                  TextButton(
                    onPressed: _busy ? null : () => _action('order', pending),
                    child: const Text('Réessayer l’envoi'),
                  ),
                if (_pendingOrder != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() => _pendingOrder = null),
                    child: const Text('Fermer le brouillon'),
                  ),
              ],
            ),
          ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('Aucun élément dans cette rubrique.'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (section == 'tables') {
                      return _tablePlan(rows, workspace);
                    }
                    if (section == 'kitchen' && constraints.maxWidth >= 650) {
                      return GridView.builder(
                        key: ValueKey('$section:$_page'),
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 360,
                              mainAxisExtent: 158,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                        itemCount: rows.length,
                        itemBuilder: (_, index) =>
                            _row(section, rows[index], workspace),
                      );
                    }
                    return ListView.builder(
                      key: ValueKey('$section:$_page'),
                      padding: const EdgeInsets.all(12),
                      itemCount: rows.length,
                      itemBuilder: (_, index) =>
                          _row(section, rows[index], workspace),
                    );
                  },
                ),
        ),
        if (_page > 1 || pagination?['more'] == true)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Précédent',
                onPressed: _busy || _page == 1
                    ? null
                    : () => _load(page: _page - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('Page $_page'),
              IconButton(
                tooltip: 'Suivant',
                onPressed: _busy || pagination?['more'] != true
                    ? null
                    : () => _load(page: _page + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
    final page = _composerTable != null && workspace.restaurant.canServe
        ? OrderDialog(
            menu: workspace.choices('menu'),
            tables: workspace.choices('tables'),
            table: _composerTable,
            inline: true,
            showHeader: false,
            onClose: () => setState(() => _composerTable = null),
            onSubmit: (body) {
              setState(() {
                _pendingOrder = body;
                _composerTable = null;
                _section = 'orders';
                _page = 1;
              });
              _action('order', body);
            },
          )
        : content;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1280;
        return Column(
          children: [
            _appHeader(workspace, sections, section, wide),
            const Divider(height: 1),
            Expanded(child: page),
          ],
        );
      },
    );
  }

  Widget _appHeader(
    Workspace workspace,
    List<String> sections,
    String section,
    bool wide,
  ) {
    final activeTable = _composerTable == null
        ? null
        : workspace.choices('tables')
              .where((table) => table['id'].toString() == _composerTable)
              .firstOrNull;
    final venueName = activeTable?['name']?.toString() ?? widget.restaurant.name;
    final areaName = activeTable?['area']?.toString() ?? widget.restaurant.roleLabel;
    final date = _dateLabel(_headerTime);
    final brand = Row(mainAxisSize: MainAxisSize.min, children: [
      const RestoLogo(size: 38),
      const SizedBox(width: 9),
      const Text('EasyResto', style: TextStyle(
        color: Color(0xfff2f6f3), fontSize: 18, fontWeight: FontWeight.w900,
      )),
    ]);
    final venue = widget.restaurants.length > 1
        ? DropdownButton<int>(
            value: widget.selectedRestaurant,
            underline: const SizedBox.shrink(),
            items: [
              for (var i = 0; i < widget.restaurants.length; i++)
                DropdownMenuItem(value: i, child: Text(widget.restaurants[i].name)),
            ],
            onChanged: widget.signingOut
                ? null
                : (index) {
                    if (index != null) widget.onRestaurantSelected(index);
                  },
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(venueName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xfff2f6f3), fontWeight: FontWeight.w800)),
            Text(areaName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xffc3d0c9), fontSize: 11)),
          ]);
    final tabs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final key in sections)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: ChoiceChip(
              avatar: Icon(_sections[key]!.$2, size: 17,
              color: key == section ? const Color(0xff12231d) : const Color(0xffb8cec1)),
              label: Text(_sections[key]!.$1),
              selected: key == section,
              onSelected: widget.signingOut || _busy
                  ? null
                  : (_) {
                      if (_composerTable != null) {
                        setState(() => _composerTable = null);
                      }
                      _load(section: key, page: 1);
                    },
              selectedColor: const Color(0xffa4ddc1),
              backgroundColor: const Color(0x552e4038),
              labelStyle: TextStyle(
                color: key == section ? const Color(0xff14231e) : const Color(0xffe4eee8),
                fontWeight: FontWeight.w800,
              ),
              side: BorderSide.none,
              showCheckmark: false,
            ),
          ),
      ]),
    );
    final dateChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x5516221d),
        border: Border.all(color: const Color(0x558da99a)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.schedule, size: 17, color: Color(0xffc3d0c9)),
        const SizedBox(width: 6),
        Text(date, style: const TextStyle(color: Color(0xfff2f6f3), fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
    final mode = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: const Color(0xff773a9c), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.point_of_sale, size: 16, color: Colors.white),
        const SizedBox(width: 5),
        Text(workspace.restaurant.role == 'kitchen' ? 'Cuisine' : 'Vente',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
      ]),
    );
    final checkout = Tooltip(
      message: 'Le paiement sera disponible quand l’encaissement sera configuré.',
      child: OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.point_of_sale, size: 17),
        label: const Text('Encaissement'),
        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
      ),
    );
    final settings = IconButton(
      tooltip: 'Réglages à configurer',
      onPressed: null,
      icon: const Icon(Icons.settings_outlined, color: Color(0xffc3d0c9)),
    );
    final signOut = IconButton(
      tooltip: 'Se deconnecter',
      onPressed: widget.signingOut ? null : widget.onSignOut,
      icon: const Icon(Icons.logout, color: Color(0xffe4eee8)),
    );
    final account = Text(widget.accountName.isEmpty ? workspace.restaurant.roleLabel : widget.accountName,
        maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xffd0ddd5), fontSize: 12, fontWeight: FontWeight.w700));
    return Container(
      padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 10, vertical: wide ? 10 : 8),
      decoration: BoxDecoration(
        color: const Color(0xb812201c),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x558da99a)),
      ),
      child: wide
          ? Row(children: [
              brand,
              const SizedBox(width: 16),
            Container(width: 1, height: 34, color: const Color(0x558da99a)),
              const SizedBox(width: 12),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: venue),
              const SizedBox(width: 12),
              Expanded(child: tabs),
              const SizedBox(width: 8),
              dateChip,
              const SizedBox(width: 8),
              mode,
              const SizedBox(width: 8),
              checkout,
              settings,
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: account),
              signOut,
            ])
          : Column(children: [
              Row(children: [brand, const Spacer(), signOut]),
              const SizedBox(height: 6),
              Row(children: [Expanded(child: venue), const SizedBox(width: 8), account]),
              const SizedBox(height: 6),
              Row(children: [Expanded(child: tabs), const SizedBox(width: 6), mode]),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [dateChip, checkout, settings]),
            ]),
    );
  }

  String _dateLabel(DateTime value) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '${value.day} ${months[value.month - 1]} ${value.year} | $hour:$minute';
  }

  Widget _tablePlan(List<Json> tables, Workspace workspace) {
    final areas = <String, List<Json>>{};
    for (final table in tables) {
      areas.putIfAbsent(_value(table, 'area'), () => []).add(table);
    }
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (final entry in areas.entries)
          Card(
            color: const Color(0xaa192923),
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Color(0x558da99a)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      const Icon(Icons.meeting_room_outlined, color: Color(0xffa4ddc1)),
                      const SizedBox(width: 9),
                      Expanded(child: Text(entry.key.isEmpty ? 'Salle' : entry.key,
                          style: const TextStyle(color: Color(0xfff2f6f3), fontSize: 17, fontWeight: FontWeight.w800))),
                      Text('${entry.value.where((t) => const {true, 1, '1'}.contains(t['occupied'])).length} / ${entry.value.length} occupées',
                          style: const TextStyle(color: Color(0xffc3d0c9), fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final placed = constraints.maxWidth >= 600 &&
                        _tablesFitFloorPlan(entry.value, constraints.maxWidth);
                    if (!placed) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [for (final table in entry.value) _floorTable(table, workspace)],
                        ),
                      );
                    }
                    return SizedBox(
                      height: 330,
                      child: Stack(
                        children: [
                          Positioned.fill(child: CustomPaint(painter: _FloorGridPainter())),
                          for (final table in entry.value)
                            Positioned(
                              left: 10 + (constraints.maxWidth - 116).clamp(0.0, double.infinity).toDouble() *
                                  ((double.tryParse(table['x'].toString()) ?? 0) / 100).clamp(0.0, 1.0).toDouble(),
                              top: 10 + 210 *
                                  ((double.tryParse(table['y'].toString()) ?? 0) / 100).clamp(0.0, 1.0).toDouble(),
                              width: 96,
                              child: _floorTable(table, workspace, width: 96),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  bool _tablesFitFloorPlan(List<Json> tables, double width) {
    if (tables.isEmpty || tables.length >= 10 ||
        tables.any((table) => table['x'] == null || table['y'] == null)) {
      return false;
    }
    final xSpan = (width - 116).clamp(0.0, double.infinity).toDouble();
    const ySpan = 210.0;
    for (var i = 0; i < tables.length; i++) {
      final x1 = double.tryParse(tables[i]['x'].toString()) ?? 0;
      final y1 = double.tryParse(tables[i]['y'].toString()) ?? 0;
      for (var j = 0; j < i; j++) {
        final x2 = double.tryParse(tables[j]['x'].toString()) ?? 0;
        final y2 = double.tryParse(tables[j]['y'].toString()) ?? 0;
        final horizontalGap = (x1 - x2).abs() * xSpan / 100;
        final verticalGap = (y1 - y2).abs() * ySpan / 100;
        if (horizontalGap < 104 && verticalGap < 116) return false;
      }
    }
    return true;
  }

  Widget _floorTable(Json table, Workspace workspace, {double width = 116}) {
    final occupied = const {true, 1, '1'}.contains(table['occupied']);
    return SizedBox(
      width: width,
      child: Material(
        color: occupied ? const Color(0xff392b1d) : const Color(0xff1b342c),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: workspace.restaurant.canServe
              ? () => setState(() => _composerTable = _value(table, 'id'))
              : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: occupied ? const Color(0xffe88820) : const Color(0xff079da4), width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 54,
                  height: 38,
                  child: CustomPaint(
                    painter: _IsometricTablePainter(occupied: occupied),
                  ),
                ),
                const SizedBox(height: 4),
                Text(_value(table, 'name'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xfff2f6f3), fontWeight: FontWeight.w800)),
                Text('${_value(table, 'seats')} places', style: const TextStyle(color: Color(0xffc3d0c9), fontSize: 11)),
                Text(occupied ? 'Occupée' : 'Libre', style: TextStyle(
                    color: occupied ? const Color(0xffffca83) : const Color(0xffa4ddc1),
                    fontSize: 11, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String section, Json row, Workspace workspace) {
    final restaurant = workspace.restaurant;
    final status = _value(row, 'status');
    final state = _statuses[status] ?? status;
    final title = switch (section) {
      'orders' => 'Commande #${row['number']}',
      'kitchen' => '${row['quantity']} × ${row['name']}',
      _ => _value(row, 'name'),
    };
    final subtitle = switch (section) {
      'orders' => _value(row, 'tableName').isEmpty
          ? 'A emporter'
          : _value(row, 'tableName'),
      'kitchen' => [
        'Commande #${row['number']} · $state',
        _value(row, 'tableName'),
        _value(row, 'orderNote'),
        _value(row, 'note'),
      ].where((part) => part.isNotEmpty).join('\n'),
      'tables' =>
        '${row['seats']} places · ${const {true, 1, '1'}.contains(row['occupied']) ? 'Occupée' : 'Libre'}',
      'stock' => '${row['quantity']} ${row['unit']}',
      'movements' => '${row['kind']} · ${row['delta']}',
      'menu' => '${row['price']} ${row['currency']}',
      'team' => _value(row, 'email'),
      _ => state,
    };
    final next = switch (status) {
      'queued' => 'preparing',
      'preparing' => 'ready',
      _ => null,
    };
    final Widget? action = switch (section) {
      'kitchen' when next != null && restaurant.canUpdateKitchen => TextButton(
        onPressed: _busy
            ? null
            : () => _action('ticket', {'item': row['id'], 'status': next}),
        child: Text(next == 'preparing' ? 'Préparer' : 'Marquer prêt'),
      ),
      'orders' when status == 'ready' && restaurant.canServe => FilledButton.icon(
        onPressed: _busy
            ? null
            : () => _action('order-status', {
                'order': row['number'],
                'status': 'served',
              }),
        icon: const Icon(Icons.check_circle_outline, size: 18),
        label: const Text('Servir'),
        style: FilledButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: const Color(0xff16814f),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        ),
      ),
      'tables' when restaurant.canServe => TextButton(
        onPressed:
            _busy || _pendingOrder != null || workspace.choices('menu').isEmpty
            ? null
            : () => _compose(workspace, table: _value(row, 'id')),
        child: const Text('Commander'),
      ),
      'stock' when restaurant.canMoveStock => TextButton(
        onPressed: _busy ? null : () => _movement(row),
        child: const Text('Mouvement'),
      ),
      _ => null,
    };
    if (section == 'kitchen') {
      final preparing = status == 'preparing';
      final accent = switch (status) {
        'ready' => const Color(0xff4fce91),
        'preparing' => const Color(0xffffc65c),
        _ => const Color(0xff5bd0d4),
      };
      final details = [
        'Commande #${row['number']}',
        _value(row, 'tableName'),
      ].where((part) => part.isNotEmpty).join('  ·  ');
      final note = [
        _value(row, 'orderNote'),
        _value(row, 'note'),
      ].where((part) => part.isNotEmpty).join('  ·  ');
      return AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: const Color(0xb51a2a24),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: .72)),
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5)),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 34,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: const Color(0xfff2f6f3),
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Container(
                      key: ValueKey(status),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        state,
                        style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(details, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xffc3d0c9), fontSize: 13)),
              if (note.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(note, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xffffcb83), fontSize: 12)),
              ],
              const Spacer(),
              Align(
                alignment: Alignment.centerRight,
                child: action == null
                    ? const SizedBox(height: 36)
                    : FilledButton.tonalIcon(
                        onPressed: _busy
                            ? null
                            : () => _action('ticket', {
                                'item': row['id'],
                                'status': next,
                              }),
                        icon: Icon(preparing ? Icons.done_all : Icons.soup_kitchen_outlined, size: 18),
                        label: Text(preparing ? 'Marquer prêt' : 'Préparer'),
                        style: FilledButton.styleFrom(
                          foregroundColor: preparing
                              ? const Color(0xff263238)
                              : Colors.white,
                          backgroundColor: accent,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    }
    if (section == 'orders') {
      final editable = restaurant.canServe && status == 'new';
      final lines =
          (row['items'] as List<Object?>?)?.cast<Json>() ?? const <Json>[];
      final statusColor = switch (status) {
        'ready' => const Color(0xff169b5e),
        'preparing' => const Color(0xffe3a21b),
        'cancelled' => const Color(0xffc53c4a),
        'served' => const Color(0xff71828a),
        _ => const Color(0xff079da4),
      };
      final statusTextColor = status == 'preparing'
          ? const Color(0xff241b08)
          : Colors.white;
      return Card(
        color: const Color(0xb51a2a24),
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: statusColor, width: status == 'ready' ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: PageStorageKey('order:${row['number']}'),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: const Color(0xfff2f6f3),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: status == 'ready'
                      ? const [BoxShadow(color: Color(0x5532d583), blurRadius: 9)]
                      : null,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (status == 'ready') ...[
                    const Icon(Icons.check_circle, size: 15, color: Colors.white),
                    const SizedBox(width: 5),
                  ],
                  Text(state.toUpperCase(), style: TextStyle(
                    color: statusTextColor,
                    fontSize: 11,
                    letterSpacing: .35,
                    fontWeight: FontWeight.w900,
                  )),
                ]),
              ),
            ],
          ),
          subtitle: subtitle.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(subtitle,
                      style: const TextStyle(color: Color(0xffc3d0c9), fontSize: 13)),
                ),
          trailing: action ??
              const Icon(Icons.expand_more, color: Color(0xffc3d0c9)),
          children: [
            if (_value(row, 'note').isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0x664c351d),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text('Note : ${_value(row, 'note')}',
                      style: const TextStyle(color: Color(0xffffcb83))),
                ),
              ),
            for (final line in lines)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(
                  '${line['quantity']} x ${line['name']}',
                  style: const TextStyle(color: Color(0xfff2f6f3), fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  [
                    _statuses[_value(line, 'status')] ?? _value(line, 'status'),
                    _value(line, 'note'),
                  ].where((part) => part.isNotEmpty).join(' · '),
                  style: const TextStyle(color: Color(0xffc3d0c9)),
                ),
                trailing: editable && line['status'] != 'cancelled'
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Modifier la quantite',
                            onPressed: _busy ? null : () => _editLine(row, line),
                            icon: const Icon(Icons.edit, color: Color(0xff087f88)),
                          ),
                          IconButton(
                            tooltip: 'Retirer le plat',
                            onPressed: _busy
                                ? null
                                : () => _editLine(row, line, cancel: true),
                            icon: const Icon(Icons.remove_circle_outline, color: Color(0xffc53c4a)),
                          ),
                        ],
                      )
                    : null,
              ),
            if (editable)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(spacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: _busy || workspace.choices('menu').isEmpty
                        ? null
                        : () => _compose(workspace, order: row),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter des plats'),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _cancelOrder(row),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Annuler'),
                  ),
                ]),
              ),
          ],
        ),
      );
    }    if (section == 'kitchen') {
      return Card(
        child: ListTile(
          title: Text(title),
          subtitle: Text(
            subtitle,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: action,
        ),
      );
    }
    return Card(
      child: ListTile(
        title: Text(title.isEmpty ? '—' : title),
        subtitle: subtitle.isEmpty ? null : Text(subtitle),
        trailing: action,
      ),
    );
  }
}

class _StockMovement extends StatefulWidget {
  const _StockMovement({required this.item});
  final Json item;

  @override
  State<_StockMovement> createState() => _StockMovementState();
}

class _StockMovementState extends State<_StockMovement> {
  final _form = GlobalKey<FormState>();
  String _kind = 'receipt';
  String _quantity = '';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_value(widget.item, 'name')),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type de mouvement'),
              items: const [
                DropdownMenuItem(value: 'receipt', child: Text('Entrée')),
                DropdownMenuItem(value: 'usage', child: Text('Sortie')),
                DropdownMenuItem(value: 'count', child: Text('Comptage')),
              ],
              onChanged: (kind) {
                if (kind != null) setState(() => _kind = kind);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: InputDecoration(
                labelText: 'Quantité (${widget.item['unit']})',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (value) =>
                  _quantity = value.trim().replaceAll(',', '.'),
              validator: (_) =>
                  RegExp(r'^\d{1,9}(\.\d{1,3})?$').hasMatch(_quantity)
                  ? null
                  : 'Saisissez une quantité valide.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, {
                'item': widget.item['id'],
                'kind': _kind,
                'quantity': _quantity,
              });
            }
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
