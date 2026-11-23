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
    final name = widget.account.name.trim();
    return Scaffold(
      body: RestoBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                RestoGlass(
                  dark: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const RestoLogo(),
                        const SizedBox(width: 12),
                        const Text(
                          'EasyResto',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Flexible(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                name.isEmpty ? 'Mon espace' : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (restaurant != null)
                                Text(
                                  restaurant.isReadOnly
                                      ? 'Lecture seule'
                                      : restaurant.roleLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xffc1decd),
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Se déconnecter',
                          color: Colors.white,
                          onPressed: widget.signingOut
                              ? null
                              : widget.onSignOut,
                          icon: const Icon(Icons.logout),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: RestoGlass(
                    child: restaurant == null
                        ? const Center(
                            child: Text(
                              'Aucun établissement associé à ce compte.',
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  8,
                                ),
                                child: list.length == 1
                                    ? Row(
                                        children: [
                                          const Icon(
                                            Icons.storefront_outlined,
                                            color: restoGreen,
                                          ),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Text(
                                              restaurant.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : DropdownButtonFormField<int>(
                                        initialValue: _selected,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                          labelText: 'Établissement',
                                          prefixIcon: Icon(
                                            Icons.storefront_outlined,
                                          ),
                                        ),
                                        items: [
                                          for (var i = 0; i < list.length; i++)
                                            DropdownMenuItem(
                                              value: i,
                                              child: Text(
                                                list[i].name,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                        onChanged: widget.signingOut
                                            ? null
                                            : (index) {
                                                if (index != null)
                                                  setState(
                                                    () => _selected = index,
                                                  );
                                              },
                                      ),
                              ),
                              Expanded(
                                child: _RestaurantWorkspace(
                                  key: ValueKey(restaurant.id),
                                  restaurant: restaurant,
                                  api: widget.api,
                                  onExpired: widget.onExpired,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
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
    super.key,
  });
  final Restaurant restaurant;
  final EasyRestoApi api;
  final VoidCallback onExpired;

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

  @override
  void initState() {
    super.initState();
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
    unawaited(_changes?.cancel());
    super.dispose();
  }

  List<String> _visibleSections(Workspace workspace) => _sections.keys
      .where(
        (key) =>
            workspace.sections.containsKey(key) &&
            (!workspace.restaurant.isReadOnly ||
                const {
                  'orders',
                  'kitchen',
                  'tables',
                  'menu',
                  'reservations',
                }.contains(key)),
      )
      .toList();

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
        if (workspace.restaurant.canServe &&
            const {'orders', 'tables'}.contains(section))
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
                      : () => _compose(workspace),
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
                    if (section == 'kitchen' && constraints.maxWidth >= 650) {
                      return GridView.builder(
                        key: ValueKey('$section:$_page'),
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 440,
                              mainAxisExtent: 195,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760 && sections.length > 1;
        final refresh = IconButton(
          tooltip: 'Actualiser',
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.refresh),
        );
        if (wide) {
          return Row(
            children: [
              NavigationRail(
                selectedIndex: sections.indexOf(section),
                extended: constraints.maxWidth >= 1000,
                labelType: constraints.maxWidth >= 1000
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                leading: refresh,
                backgroundColor: const Color(0x77dceae0),
                scrollable: true,
                onDestinationSelected: _busy
                    ? null
                    : (index) => _load(section: sections[index], page: 1),
                destinations: [
                  for (final key in sections)
                    NavigationRailDestination(
                      icon: Icon(_sections[key]!.$2),
                      label: Text(_sections[key]!.$1),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: section,
                      isExpanded: true,
                      items: [
                        for (final key in sections)
                          DropdownMenuItem(
                            value: key,
                            child: Text(_sections[key]!.$1),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (key) => _load(section: key, page: 1),
                    ),
                  ),
                  refresh,
                ],
              ),
            ),
            Expanded(child: content),
          ],
        );
      },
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
      'orders' => [
        state,
        _value(row, 'tableName'),
      ].where((part) => part.isNotEmpty).join(' · '),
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
      'orders' when status == 'ready' && restaurant.canServe => TextButton(
        onPressed: _busy
            ? null
            : () => _action('order-status', {
                'order': row['number'],
                'status': 'served',
              }),
        child: const Text('Marquer servie'),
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
    if (section == 'orders') {
      final editable = restaurant.canServe && status == 'new';
      final lines =
          (row['items'] as List<Object?>?)?.cast<Json>() ?? const <Json>[];
      return Card(
        child: ExpansionTile(
          key: PageStorageKey('order:${row['number']}'),
          title: Text(title),
          subtitle: Text(subtitle),
          children: [
            if (_value(row, 'note').isNotEmpty)
              ListTile(title: Text(_value(row, 'note'))),
            for (final line in lines)
              ListTile(
                title: Text('${line['quantity']} × ${line['name']}'),
                subtitle: Text(
                  [
                    _statuses[_value(line, 'status')] ?? _value(line, 'status'),
                    _value(line, 'note'),
                  ].where((part) => part.isNotEmpty).join(' · '),
                ),
                trailing: editable && line['status'] != 'cancelled'
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Modifier la quantité',
                            onPressed: _busy
                                ? null
                                : () => _editLine(row, line),
                            icon: const Icon(Icons.edit),
                          ),
                          IconButton(
                            tooltip: 'Retirer le plat',
                            onPressed: _busy
                                ? null
                                : () => _editLine(row, line, cancel: true),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                        ],
                      )
                    : null,
              ),
            if (editable || action != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    if (editable) ...[
                      TextButton(
                        onPressed: _busy || workspace.choices('menu').isEmpty
                            ? null
                            : () => _compose(workspace, order: row),
                        child: const Text('Ajouter des plats'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : () => _cancelOrder(row),
                        child: const Text('Annuler la commande'),
                      ),
                    ],
                    ?action,
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (section == 'kitchen') {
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
