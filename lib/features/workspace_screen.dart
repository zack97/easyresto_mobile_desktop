/// Navigation : Poste restaurant natif : commandes, cuisine, salle, stocks et equipe.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/easyresto_api.dart';
import 'order_dialog.dart';
import 'resto_style.dart';
import 'workspace_forms.dart';

/// Navigation principale et libelles des sections accessibles selon le role.
const _sections = {
  'orders': ('Commandes', Icons.receipt_long_outlined),
  'checkout': ('Additions', Icons.receipt_long_outlined),
  'kitchen': ('Cuisine', Icons.soup_kitchen_outlined),
  'tables': ('Tables', Icons.table_restaurant_outlined),
  'reservations': ('Réservations', Icons.event_outlined),
  'stock': ('Stocks', Icons.inventory_2_outlined),
  'movements': ('Mouvements', Icons.swap_vert_outlined),
  'settings': ('Paramètres', Icons.settings_outlined),
};
const _alertChannel = MethodChannel('com.easyresto/alerts');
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
double _number(Object? value) => double.tryParse(value?.toString() ?? '') ?? 0;
bool _paymentConfirmed(Json order) =>
    const {true, 1, '1'}.contains(order['paymentConfirmed']);
String _money(double value, String currency) =>
    '${value.toStringAsFixed(2).replaceAll('.', ',')} ${currency == 'EUR' ? '\u20ac' : currency}';

class _FloorGridPainter extends CustomPainter {
  /// Dessine cette representation sur le canvas.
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

  /// shouldRepaint : compare les parametres visuels pour savoir si le canvas doit etre redessine.
  @override
  bool shouldRepaint(covariant _FloorGridPainter oldDelegate) => false;
}

class _IsometricTablePainter extends CustomPainter {
  const _IsometricTablePainter({required this.occupied});
  final bool occupied;

  /// Dessine cette representation sur le canvas.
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
    final accent = occupied ? const Color(0xffe88820) : const Color(0xff079da4);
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

  /// shouldRepaint : compare les parametres visuels pour savoir si le canvas doit etre redessine.
  @override
  bool shouldRepaint(covariant _IsometricTablePainter oldDelegate) =>
      oldDelegate.occupied != occupied;
}

/// Choix de letablissement puis affichage de son espace de travail.
class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({
    required this.api,
    required this.account,
    required this.onSignOut,
    required this.onExpired,
    required this.signingOut,
    this.darkMode = true,
    this.onThemeChanged,
    super.key,
  });
  final EasyRestoApi api;
  final Account account;
  final VoidCallback onSignOut;
  final VoidCallback onExpired;
  final bool signingOut;
  final bool darkMode;
  final ValueChanged<bool>? onThemeChanged;

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  int _selected = 0;

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final list = widget.account.restaurants;
    final restaurant = list.isEmpty ? null : list[_selected];
    final accountName = widget.account.name.trim();
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RestoBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: restaurant == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Aucun établissement associé à ce compte.'),
                        TextButton(
                          onPressed: widget.signingOut
                              ? null
                              : widget.onSignOut,
                          child: const Text('Se déconnecter'),
                        ),
                      ],
                    ),
                  )
                : RestoGlass(
                    child: _RestaurantWorkspace(
                      key: ValueKey(restaurant.id),
                      restaurant: restaurant,
                      api: widget.api,
                      onExpired: widget.onExpired,
                      accountName: accountName,
                      signingOut: widget.signingOut,
                      darkMode: widget.darkMode,
                      onThemeChanged: widget.onThemeChanged,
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
    required this.darkMode,
    required this.onThemeChanged,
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
  final bool darkMode;
  final ValueChanged<bool>? onThemeChanged;
  final VoidCallback onSignOut;
  final List<Restaurant> restaurants;
  final int selectedRestaurant;
  final ValueChanged<int> onRestaurantSelected;

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  State<_RestaurantWorkspace> createState() => _RestaurantWorkspaceState();
}

/// Charge les donnees, relaie les actions metier et construit les vues natives.
class _RestaurantWorkspaceState extends State<_RestaurantWorkspace> {
  Workspace? _workspace;
  String? _section;
  String? _error;
  bool _busy = false;
  bool _refreshing = false;
  int _loadRevision = 0;
  int _page = 1;
  String _orderFilter = 'all';
  String _kitchenFilter = 'all';
  String _stockFilter = 'all';
  String _stockQuery = '';
  String? _selectedTableArea;
  StreamSubscription<void>? _changes;
  Json? _pendingOrder;
  String? _composerTable;
  DateTime _headerTime = DateTime.now();
  Timer? _headerClock;
  final List<_WorkspaceAlert> _alerts = [];
  int _unreadAlerts = 0;

  /// Initialise les donnees et abonnements du composant.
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

  /// Libere les ressources et ecouteurs detenus par le composant.
  @override
  void dispose() {
    _headerClock?.cancel();
    unawaited(_changes?.cancel());
    super.dispose();
  }

  /// _visibleSections : regroupe le traitement de _visibleSections dans ce flux.
  List<String> _visibleSections(Workspace workspace) {
    final allowed = switch (workspace.restaurant.role) {
      'owner' || 'manager' => const {
        'orders',
        'kitchen',
        'tables',
        'checkout',
        'stock',
        'movements',
        'reservations',
        'settings',
      },
      'floor' => const {
        'orders',
        'tables',
        'checkout',
        'reservations',
        'settings',
      },
      'kitchen' => const {'kitchen'},
      'inventory' => const {'stock', 'movements', 'settings'},
      _ => const {'settings'},
    };
    return _sections.keys
        .where(
          (key) =>
              allowed.contains(key) &&
              (key == 'settings' || workspace.sections.containsKey(key)),
        )
        .toList();
  }

  // Charge les donnees des sections et traite les erreurs de session ou d acces.
  Future<bool> _load({
    String? section,
    int? page,
    bool background = false,
    Future<void> Function()? mutation,
  }) async {
    if (_busy || (background && _refreshing)) return false;
    final requested = section ?? _section;
    final requestedPage = page ?? _page;
    if (background) {
      _refreshing = true;
    } else {
      _busy = true;
      setState(() => _error = null);
    }
    final revision = background ? _loadRevision : ++_loadRevision;
    var mutationApplied = false;
    try {
      await mutation?.call();
      mutationApplied = mutation != null;
      final workspace = await widget.api.workspace(
        widget.restaurant.id,
        section: requested,
        page: requestedPage,
      );
      if (!mounted || revision != _loadRevision) return mutationApplied;
      if (background) _announceWorkspaceChanges(_workspace, workspace);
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
      return true;
    } on ApiError catch (error) {
      if (!mounted || revision != _loadRevision) return mutationApplied;
      if (error.code == 'unauthenticated') {
        widget.onExpired();
      } else {
        setState(() {
          if (const {
            'restaurant_suspended',
            'restaurant_pending_approval',
            'restaurant_rejected',
            'restaurant_not_found',
            'subscription_inactive',
          }.contains(error.code)) {
            _workspace = null;
            _composerTable = null;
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
    return mutationApplied;
  }

  /// _announceWorkspaceChanges : regroupe le traitement de _announceWorkspaceChanges dans ce flux.
  void _announceWorkspaceChanges(Workspace? previous, Workspace current) {
    if (previous == null) return;
    final notifications = <_WorkspaceAlert>[];
    if (current.restaurant.role == 'kitchen') {
      final oldLines = {
        for (final item in previous.sections['kitchen'] ?? const <Json>[])
          _value(item, 'id'): item,
      };
      final queuedByOrder = <String, List<String>>{};
      for (final item in current.sections['kitchen'] ?? const <Json>[]) {
        if (_value(item, 'status') != 'queued') continue;
        final old = oldLines[_value(item, 'id')];
        if (old == null || _value(old, 'status') != 'queued') {
          queuedByOrder
              .putIfAbsent(_value(item, 'number'), () => [])
              .add(_value(item, 'name'));
        }
      }
      for (final entry in queuedByOrder.entries) {
        notifications.add(
          _WorkspaceAlert(
            title: 'Nouvelle commande en cuisine',
            detail: 'Commande #${entry.key} · ${entry.value.join(', ')}',
            createdAt: DateTime.now(),
          ),
        );
      }
    } else {
      final oldOrders = {
        for (final order in previous.sections['orders'] ?? const <Json>[])
          _value(order, 'number'): order,
      };
      for (final order in current.sections['orders'] ?? const <Json>[]) {
        final number = _value(order, 'number');
        final old = oldOrders[number];
        final status = _value(order, 'status');
        if (old == null && status == 'new') {
          notifications.add(
            _WorkspaceAlert(
              title: 'Nouvelle commande',
              detail: 'Commande #$number · ${_value(order, 'tableName')}',
              createdAt: DateTime.now(),
            ),
          );
        } else if (old != null &&
            _value(old, 'status') != 'ready' &&
            status == 'ready') {
          notifications.add(
            _WorkspaceAlert(
              title: 'Commande prête à servir',
              detail: 'Commande #$number · ${_value(order, 'tableName')}',
              createdAt: DateTime.now(),
            ),
          );
        }
      }
      final oldReservations = {
        for (final reservation
            in previous.sections['reservations'] ?? const <Json>[])
          _value(reservation, 'id'): reservation,
      };
      for (final reservation
          in current.sections['reservations'] ?? const <Json>[]) {
        if (!oldReservations.containsKey(_value(reservation, 'id')) &&
            _value(reservation, 'status') == 'booked') {
          notifications.add(
            _WorkspaceAlert(
              title: 'Nouvelle réservation',
              detail:
                  '${_value(reservation, 'name')} · ${_value(reservation, 'tableName')}',
              createdAt: DateTime.now(),
            ),
          );
        }
      }
    }
    if (notifications.isEmpty) return;
    setState(() {
      _alerts.insertAll(0, notifications);
      if (_alerts.length > 30) _alerts.removeRange(30, _alerts.length);
      _unreadAlerts += notifications.length;
    });
    unawaited(_ringNotification());
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(notifications.first.title),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// _ringNotification : regroupe le traitement de _ringNotification dans ce flux.
  Future<void> _ringNotification() async {
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _alertChannel.invokeMethod<void>('ringIncoming');
        for (var i = 0; i < 6; i++) {
          await HapticFeedback.heavyImpact();
          if (i < 5) {
            await Future<void>.delayed(const Duration(milliseconds: 850));
          }
        }
        return;
      } on MissingPluginException {
        // Keep the Flutter sound fallback for builds without the native channel.
      } on PlatformException {
        // Keep the Flutter sound fallback if the native tone cannot start.
      }
    }
    for (var i = 0; i < 6; i++) {
      await SystemSound.play(
        mobile ? SystemSoundType.click : SystemSoundType.alert,
      );
      if (mobile) {
        await HapticFeedback.heavyImpact();
      }
      if (i < 5) await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  /// _showNotifications : regroupe le traitement de _showNotifications dans ce flux.
  void _showNotifications() {
    setState(() => _unreadAlerts = 0);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notifications'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: _alerts.isEmpty
              ? const Center(child: Text('Aucune notification.'))
              : ListView.separated(
                  itemCount: _alerts.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final alert = _alerts[index];
                    return ListTile(
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: Text(alert.title),
                      subtitle: Text(alert.detail),
                      trailing: Text(
                        '${alert.createdAt.hour.toString().padLeft(2, '0')}:${alert.createdAt.minute.toString().padLeft(2, '0')}',
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  // Relie une action de l interface a l API puis recharge la section concernee.
  Future<bool> _action(String name, Json body, {String? refreshSection}) =>
      _load(
        section: refreshSection,
        mutation: () async {
          await widget.api.action(widget.restaurant.id, name, body);
        },
      );

  /// _sendPendingOrder : regroupe le traitement de _sendPendingOrder dans ce flux.
  Future<void> _sendPendingOrder(Json body) async {
    final deferred = body['paymentMethod'] == 'counter';
    Json? receipt;
    final sent = await _load(
      section: deferred ? 'orders' : 'checkout',
      page: 1,
      mutation: () async {
        final response = await widget.api.action(
          widget.restaurant.id,
          'order',
          body,
        );
        _pendingOrder = null;
        receipt = response['receipt'] as Json?;
      },
    );
    if (!sent || !mounted || deferred) return;
    final order = receipt;
    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Commande envoyée. Le serveur n’a pas retourné l’addition.',
          ),
        ),
      );
      return;
    }
    await _printCheckoutTicket(order);
  }

  /// _edit : regroupe le traitement de _edit dans ce flux.
  Future<void> _edit(String action, Workspace workspace, [Json? row]) async {
    final edit = workspaceEdit(action, workspace, row);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WorkspaceActionDialog(
        title: edit.title,
        fields: edit.fields,
        submit: (values) async {
          if (action == 'reservation') {
            final start = values['startsAt'] as int;
            final end = values['endsAt'] as int;
            if (start <= DateTime.now().millisecondsSinceEpoch ~/ 1000 ||
                end <= start ||
                end - start > 43200) {
              return 'Choisissez une arrivée à venir et une durée de 12 heures maximum.';
            }
          }
          if (action == 'order-transfer' && values['table'] == 'takeaway') {
            values['table'] = null;
          }
          final saved = await _action(action, {...edit.ids, ...values});
          return saved ? null : _error ?? 'Réessayez dans un instant.';
        },
      ),
    );
  }

  /// _editAreas : regroupe le traitement de _editAreas dans ce flux.
  Future<void> _editAreas(Workspace workspace) async {
    final rows = workspace.choices('areas');
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Zones de salle'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, -1),
            child: const Text('Ajouter une zone'),
          ),
          for (var index = 0; index < rows.length; index++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, index),
              child: Text(_value(rows[index], 'name')),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    await _edit('area', workspace, selected == -1 ? null : rows[selected]);
  }

  /// _confirmAction : regroupe le traitement de _confirmAction dans ce flux.
  Future<void> _confirmAction(String question, String action, Json body) async {
    if (await _confirm(question) && mounted) await _action(action, body);
  }

  /// _printCheckoutTicket : regroupe le traitement de _printCheckoutTicket dans ce flux.
  Future<void> _printCheckoutTicket(Json order) async {
    final items =
        (order['items'] as List<Object?>?)
            ?.cast<Json>()
            .where((item) => _value(item, 'status') != 'cancelled')
            .toList() ??
        const <Json>[];
    final currency = _value(order, 'currency').isEmpty
        ? 'EUR'
        : _value(order, 'currency');
    final number = order['number'].toString();
    final payment = orderPaymentMethods[order['paymentMethod']];
    final deferred = order['paymentMethod'] == 'counter';
    final paymentConfirmed = _paymentConfirmed(order);
    final tableName = _value(order, 'tableName');
    final version = _number(order['version']).toInt();
    final issuedAt = version > 0
        ? DateTime.fromMillisecondsSinceEpoch(
            version * 1000,
            isUtc: true,
          ).toLocal()
        : DateTime.now();
    final timestamp =
        '${issuedAt.year.toString().padLeft(4, '0')}-'
        '${issuedAt.month.toString().padLeft(2, '0')}-'
        '${issuedAt.day.toString().padLeft(2, '0')}  '
        '${issuedAt.hour.toString().padLeft(2, '0')}:'
        '${issuedAt.minute.toString().padLeft(2, '0')}';
    final format = pdf.PdfPageFormat(
      80 * pdf.PdfPageFormat.mm,
      (105 + items.length * 9) * pdf.PdfPageFormat.mm,
      marginAll: 4 * pdf.PdfPageFormat.mm,
    );
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Center(
              child: pw.Text(
                widget.restaurant.name,
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Center(
              child: pw.Text(
                'ADDITION PROVISOIRE',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Center(
              child: pw.Text(
                'Document non fiscal',
                style: const pw.TextStyle(fontSize: 8),
              ),
            ),
            pw.Center(
              child: pw.Text(
                'ADD-${number.padLeft(6, '0')}',
                style: const pw.TextStyle(fontSize: 8),
              ),
            ),
            pw.SizedBox(height: 7),
            pw.Text(
              'Date : $timestamp',
              style: const pw.TextStyle(fontSize: 8),
            ),
            pw.Text(
              tableName.isEmpty ? 'Table : A emporter' : 'Table : $tableName',
              style: const pw.TextStyle(fontSize: 8),
            ),
            if (deferred)
              pw.Text(
                paymentConfirmed
                    ? 'Règlement enregistré'
                    : tableName.isEmpty
                    ? 'À régler au comptoir'
                    : 'À régler au comptoir ou à table',
                style: const pw.TextStyle(fontSize: 8),
              )
            else if (payment != null)
              pw.Text(
                '${_paymentConfirmed(order) ? 'Règlement confirmé' : 'Mode de paiement'} : $payment',
                style: const pw.TextStyle(fontSize: 8),
              ),
            pw.Divider(),
            for (final item in items)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        '${_number(item['quantity']).toStringAsFixed(0)} x ${_value(item, 'name')}',
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    ),
                    pw.Text(
                      _money(
                        _number(item['quantity']) * _number(item['unitPrice']),
                        currency,
                      ),
                      style: const pw.TextStyle(fontSize: 8),
                    ),
                  ],
                ),
              ),
            pw.Divider(),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    deferred
                        ? (paymentConfirmed ? 'TOTAL RÉGLÉ' : 'TOTAL À PAYER')
                        : 'TOTAL TVAC',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Text(
                  _money(_number(order['total']), currency),
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 9),
            pw.Center(
              child: pw.Text(
                'Merci pour votre visite !',
                style: const pw.TextStyle(fontSize: 8),
              ),
            ),
            pw.Center(
              child: pw.Text(
                'Powered by EASYRESTOS',
                style: const pw.TextStyle(fontSize: 7),
              ),
            ),
          ],
        ),
      ),
    );
    try {
      await Printing.layoutPdf(
        name: 'ADD-${number.padLeft(6, '0')}',
        format: format,
        onLayout: (_) => document.save(),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d’ouvrir l’impression.')),
        );
      }
    }
  }

  /// _compose : regroupe le traitement de _compose dans ce flux.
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
        darkMode: widget.darkMode,
        onThemeChanged: widget.onThemeChanged,
      ),
    );
    if (!mounted || body == null) return;
    if (_busy) return;
    if (order == null) {
      _pendingOrder = body;
      await _sendPendingOrder(body);
    } else {
      _action('order-add', {..._orderVersion(order), ...body});
    }
  }

  /// _orderVersion : regroupe le traitement de _orderVersion dans ce flux.
  Json _orderVersion(Json order) => {
    'order': order['number'],
    'version': order['version'],
  };

  /// _confirm : regroupe le traitement de _confirm dans ce flux.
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

  /// _cancelOrder : regroupe le traitement de _cancelOrder dans ce flux.
  Future<void> _cancelOrder(Json order) async {
    if (await _confirm('Annuler cette commande ?') && mounted) {
      _action('order-status', {
        'order': order['number'],
        'status': 'cancelled',
      });
    }
  }

  /// _editLine : regroupe le traitement de _editLine dans ce flux.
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

  /// _movement : regroupe le traitement de _movement dans ce flux.
  Future<void> _movement(Json row) async {
    final values = await showDialog<Json>(
      context: context,
      builder: (_) => _StockMovement(item: row),
    );
    if (mounted && values != null) _action('movement', values);
  }

  /// _sectionActions : regroupe le traitement de _sectionActions dans ce flux.
  List<Widget> _sectionActions(String section, Workspace workspace) {
    final restaurant = workspace.restaurant;
    final canOrder =
        _pendingOrder == null && workspace.choices('menu').isNotEmpty;
    /// button : regroupe le traitement de button dans ce flux.
    Widget button(String label, VoidCallback? callback) =>
        OutlinedButton(onPressed: _busy ? null : callback, child: Text(label));
    return switch (section) {
      'tables' => [
        if (restaurant.canServe)
          button(
            'Commande à emporter',
            canOrder ? () => setState(() => _composerTable = '') : null,
          ),
        if (restaurant.canManage) ...[
          button('Zones', () => _editAreas(workspace)),
          button(
            'Ajouter une table',
            workspace.choices('areas').isNotEmpty
                ? () => _edit('table', workspace)
                : null,
          ),
        ],
      ],
      'reservations' when restaurant.canServe => [
        button(
          'Nouvelle réservation',
          workspace.choices('tables').isNotEmpty
              ? () => _edit('reservation', workspace)
              : null,
        ),
      ],
      'stock' when restaurant.canMoveStock => [
        button('Ajouter un article', () => _edit('stock', workspace)),
      ],
      _ => const [],
    };
  }

  /// _settings : regroupe le traitement de _settings dans ce flux.
  Widget _settings(Workspace workspace) {
    final settings = workspace.options['settings'] as Json?;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: ListTile(
            title: const Text('Apparence'),
            trailing: RestoThemeSelector(
              darkMode: widget.darkMode,
              onChanged: widget.onThemeChanged,
            ),
          ),
        ),
        if (workspace.restaurant.canManage && settings != null)
          Card(
            child: ListTile(
              title: Text(workspace.restaurant.name),
              subtitle: Text(
                [
                  for (final key in ['timezone', 'currency', 'language'])
                    _value(settings, key),
                ].join(' · '),
              ),
              trailing: TextButton(
                onPressed: _busy ? null : () => _edit('settings', workspace),
                child: const Text('Modifier'),
              ),
            ),
          ),
      ],
    );
  }

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final workspace = _workspace;
    final section = _section;
    if (workspace == null || section == null) {
      if (_busy) return const Center(child: CircularProgressIndicator());
      final unavailable = Workspace(
        restaurant: widget.restaurant,
        sections: const {},
        pagination: const {},
      );
      return Column(
        children: [
          _appHeader(
            workspace ?? unavailable,
            const [],
            '',
            MediaQuery.sizeOf(context).width >= 1280,
          ),
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error ?? 'Aucune rubrique disponible.'),
                  TextButton(onPressed: _load, child: const Text('Réessayer')),
                ],
              ),
            ),
          ),
        ],
      );
    }
    final sections = _visibleSections(workspace);
    final rows = workspace.sections[section] ?? const [];
    final pagination = workspace.pagination[section] as Json?;
    final sectionActions = _sectionActions(section, workspace);
    final content = Column(
      children: [
        if (sectionActions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(spacing: 8, runSpacing: 4, children: sectionActions),
          ),
        if (workspace.restaurant.canServe &&
            (section == 'orders' ||
                section == 'tables' && _pendingOrder != null))
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                if (section == 'orders')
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
                    onPressed: _busy ? null : () => _sendPendingOrder(pending),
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
          child: section == 'settings'
              ? _settings(workspace)
              : section == 'kitchen'
              ? _kitchenView(rows, workspace)
              : section == 'stock'
              ? _stockView(rows, workspace)
              : section == 'movements'
              ? _movementHistoryView(rows)
              : section == 'orders' && rows.isNotEmpty
              ? _ordersView(rows, workspace)
              : rows.isEmpty
              ? const Center(child: Text('Aucun élément dans cette rubrique.'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (section == 'tables') {
                      return _tablePlan(rows, workspace);
                    }
                    if (section == 'checkout' && constraints.maxWidth >= 650) {
                      return GridView.builder(
                        key: ValueKey('$section:$_page'),
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 420,
                              mainAxisExtent: 480,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                        itemCount: rows.length,
                        itemBuilder: (_, index) =>
                            _row(section, rows[index], workspace),
                      );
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
            darkMode: widget.darkMode,
            onThemeChanged: widget.onThemeChanged,
            onClose: () => setState(() => _composerTable = null),
            onSubmit: (body) {
              setState(() {
                _pendingOrder = body;
                _composerTable = null;
                _section = 'orders';
                _page = 1;
              });
              _sendPendingOrder(body);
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

  // Vues metier : stocks, mouvements, cuisine, commandes et plan de salle.
  // Vues metier du poste : chaque constructeur ci-dessous rend une section.
  Widget _stockView(List<Json> rows, Workspace workspace) {
    final outRows = rows.where((row) => _number(row['quantity']) <= 0).length;
    final lowRows = rows
        .where(
          (row) =>
              const {true, 1, '1'}.contains(row['low']) &&
              _number(row['quantity']) > 0,
        )
        .length;
    final visible = rows.where((row) {
      final quantity = _number(row['quantity']);
      final isOut = quantity <= 0;
      final isLow = const {true, 1, '1'}.contains(row['low']);
      final matchesFilter = switch (_stockFilter) {
        'low' => isLow && !isOut,
        'out' => isOut,
        _ => true,
      };
      return matchesFilter &&
          _value(
            row,
            'name',
          ).toLowerCase().contains(_stockQuery.trim().toLowerCase());
    }).toList();
    final filterOptions = <(String, String, int)>[
      ('all', 'Tous', rows.length),
      ('low', 'À surveiller', lowRows),
      ('out', 'Épuisés', outRows),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Row(
            children: [
              _stockMetric(
                'Articles suivis',
                rows.length,
                restoAccentColor(context),
                Icons.inventory_2_outlined,
              ),
              const SizedBox(width: 8),
              _stockMetric(
                'Sous le seuil',
                lowRows,
                const Color(0xffd98722),
                Icons.warning_amber_outlined,
              ),
              const SizedBox(width: 8),
              _stockMetric(
                'Épuisés',
                outRows,
                const Color(0xffc44848),
                Icons.remove_shopping_cart_outlined,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(
            onChanged: (value) => setState(() => _stockQuery = value),
            decoration: InputDecoration(
              hintText: 'Rechercher un article',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: restoPanelColor(context),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: restoPanelBorder(context)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: restoPanelBorder(context)),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            children: [
              for (final option in filterOptions)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${option.$2} · ${option.$3}'),
                    selected: _stockFilter == option.$1,
                    onSelected: (_) => setState(() => _stockFilter = option.$1),
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _stockFilter == option.$1
                          ? Theme.of(context).colorScheme.onPrimary
                          : restoMutedColor(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    rows.isEmpty
                        ? 'Aucun article de stock pour le moment.'
                        : 'Aucun article ne correspond à ces filtres.',
                    style: TextStyle(color: restoMutedColor(context)),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 760) {
                      final cardWidth = ((constraints.maxWidth - 44) / 2).clamp(
                        320.0,
                        480.0,
                      );
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            for (final row in visible)
                              SizedBox(
                                width: cardWidth,
                                child: _stockCard(row, workspace),
                              ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                      itemCount: visible.length,
                      itemBuilder: (_, index) =>
                          _stockCard(visible[index], workspace),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// _stockMetric : regroupe le traitement de _stockMetric dans ce flux.
  Widget _stockMetric(String label, int value, Color color, IconData icon) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
          decoration: BoxDecoration(
            color: restoPanelColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: restoPanelBorder(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$value',
                      style: TextStyle(
                        color: restoTextColor(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: restoMutedColor(context),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  /// _stockCard : regroupe le traitement de _stockCard dans ce flux.
  Widget _stockCard(Json row, Workspace workspace) {
    final quantity = _number(row['quantity']);
    final threshold = double.tryParse(row['threshold']?.toString() ?? '');
    final isOut = quantity <= 0;
    final isLow = const {true, 1, '1'}.contains(row['low']);
    final color = isOut
        ? const Color(0xffc44848)
        : isLow
        ? const Color(0xffd98722)
        : const Color(0xff16814f);
    final label = isOut
        ? 'Épuisé'
        : isLow
        ? 'Stock bas'
        : 'Disponible';
    final unit = _value(row, 'unit');
    final amount = quantity
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'\.0+$'), '')
        .replaceFirst(RegExp(r'(\.\d*?)0+$'), r'$1')
        .replaceAll('.', ',');
    final progress = threshold != null && threshold > 0
        ? (quantity / (threshold * 2)).clamp(0.0, 1.0).toDouble()
        : null;
    return Card(
      color: restoPanelColor(context),
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: restoPanelBorder(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 13, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.inventory_2_outlined, color: color),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    _value(row, 'name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: restoTextColor(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$amount $unit',
                  style: TextStyle(
                    color: restoTextColor(context),
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const Spacer(),
                if (threshold != null)
                  Text(
                    'Seuil : ${threshold.toStringAsFixed(3).replaceFirst(RegExp(r'\.0+$'), '').replaceAll('.', ',')} $unit',
                    style: TextStyle(
                      color: restoMutedColor(context),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: color,
                  backgroundColor: color.withValues(alpha: .12),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    threshold == null
                        ? 'Aucun seuil défini'
                        : isLow
                        ? 'À réapprovisionner'
                        : 'Niveau satisfaisant',
                    style: TextStyle(
                      color: restoMutedColor(context),
                      fontSize: 11,
                    ),
                  ),
                ),
                if (workspace.restaurant.canMoveStock)
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _movement(row),
                    icon: const Icon(Icons.swap_vert, size: 18),
                    label: const Text('Mouvement'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                if (workspace.restaurant.canManage)
                  IconButton(
                    tooltip: 'Modifier l’article',
                    onPressed: _busy
                        ? null
                        : () => _edit('stock', workspace, row),
                    icon: const Icon(Icons.edit_outlined),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _movementHistoryView(List<Json> rows) {
    String kindLabel(String kind) => switch (kind) {
      'receipt' => 'Réception',
      'usage' => 'Utilisation',
      'count' => 'Comptage',
      'correction' => 'Correction',
      _ => kind,
    };
    if (rows.isEmpty)
      return Center(
        child: Text(
          'Aucun mouvement enregistré.',
          style: TextStyle(color: restoMutedColor(context)),
        ),
      );
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final row = rows[index];
        final delta = _number(row['delta']);
        final positive = delta >= 0;
        final color = positive
            ? const Color(0xff16814f)
            : const Color(0xffc44848);
        final parsedDate = DateTime.tryParse(_value(row, 'date'));
        final dateLabel = parsedDate == null
            ? _value(row, 'date')
            : '${parsedDate.day.toString().padLeft(2, '0')}/${parsedDate.month.toString().padLeft(2, '0')}/${parsedDate.year} · ${parsedDate.hour.toString().padLeft(2, '0')}:${parsedDate.minute.toString().padLeft(2, '0')}';
        return Card(
          color: restoPanelColor(context),
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
            side: BorderSide(color: restoPanelBorder(context)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    positive ? Icons.south_west : Icons.north_east,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _value(row, 'name'),
                        style: TextStyle(
                          color: restoTextColor(context),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${kindLabel(_value(row, 'kind'))} · $dateLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: restoMutedColor(context),
                          fontSize: 11,
                        ),
                      ),
                      if (_value(row, 'note').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _value(row, 'note'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: restoMutedColor(context),
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${positive ? '+' : ''}${delta.toStringAsFixed(3).replaceFirst(RegExp(r'\.0+$'), '').replaceAll('.', ',')} ${_value(row, 'unit')}',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'Solde ${_number(row['balance']).toStringAsFixed(3).replaceFirst(RegExp(r'\.0+$'), '').replaceAll('.', ',')} ${_value(row, 'unit')}',
                      style: TextStyle(
                        color: restoMutedColor(context),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// _kitchenView : regroupe le traitement de _kitchenView dans ce flux.
  Widget _kitchenView(List<Json> rows, Workspace workspace) {
    final visible = _kitchenFilter == 'all'
        ? rows
        : rows.where((row) => _value(row, 'status') == _kitchenFilter).toList();
    final queued = rows
        .where((row) => _value(row, 'status') == 'queued')
        .length;
    final preparing = rows
        .where((row) => _value(row, 'status') == 'preparing')
        .length;
    final ready = rows.where((row) => _value(row, 'status') == 'ready').length;
    final filters = <(String, String)>[
      ('all', 'Tous les tickets'),
      ('queued', 'À lancer'),
      ('preparing', 'En préparation'),
      ('ready', 'Prêts'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 620;
              final metrics = <(String, int, Color, IconData)>[
                (
                  'À lancer',
                  queued,
                  const Color(0xff079da4),
                  Icons.notifications_active_outlined,
                ),
                (
                  'En cours',
                  preparing,
                  const Color(0xffdf9a20),
                  Icons.soup_kitchen_outlined,
                ),
                (
                  'Prêts à envoyer',
                  ready,
                  const Color(0xff16814f),
                  Icons.done_all,
                ),
              ];
              /// metric : regroupe le traitement de metric dans ce flux.
              Widget metric((String, int, Color, IconData) item) => Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 11 : 16,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: restoPanelColor(context),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: restoPanelBorder(context)),
                ),
                child: Row(
                  children: [
                    Icon(item.$4, color: item.$3, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.$2}',
                            style: TextStyle(
                              color: restoTextColor(context),
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            item.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: restoMutedColor(context),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
              if (compact) {
                return Row(
                  children: [
                    for (var i = 0; i < metrics.length; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: i == metrics.length - 1 ? 0 : 7,
                          ),
                          child: metric(metrics[i]),
                        ),
                      ),
                  ],
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < metrics.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: i == metrics.length - 1 ? 0 : 10,
                        ),
                        child: metric(metrics[i]),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            children: [
              for (final filter in filters)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      '${filter.$2} · ${filter.$1 == 'all' ? rows.length : rows.where((row) => _value(row, 'status') == filter.$1).length}',
                    ),
                    selected: _kitchenFilter == filter.$1,
                    onSelected: (_) =>
                        setState(() => _kitchenFilter = filter.$1),
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _kitchenFilter == filter.$1
                          ? Theme.of(context).colorScheme.onPrimary
                          : restoMutedColor(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    rows.isEmpty
                        ? 'Aucun ticket en cuisine pour le moment.'
                        : 'Aucun ticket dans cette étape.',
                    style: TextStyle(color: restoMutedColor(context)),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 700) {
                      return GridView.builder(
                        key: ValueKey('kitchen:$_page:$_kitchenFilter'),
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 400,
                              mainAxisExtent: 218,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 10,
                            ),
                        itemCount: visible.length,
                        itemBuilder: (_, index) =>
                            _row('kitchen', visible[index], workspace),
                      );
                    }
                    return ListView.builder(
                      key: ValueKey('kitchen:$_page:$_kitchenFilter'),
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                      itemCount: visible.length,
                      itemBuilder: (_, index) => SizedBox(
                        height: 218,
                        child: _row('kitchen', visible[index], workspace),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// _ordersView : regroupe le traitement de _ordersView dans ce flux.
  Widget _ordersView(List<Json> rows, Workspace workspace) {
    final visible = _orderFilter == 'all'
        ? rows
        : rows.where((row) => _value(row, 'status') == _orderFilter).toList();
    final counts = {
      'new': rows.where((row) => _value(row, 'status') == 'new').length,
      'preparing': rows
          .where((row) => _value(row, 'status') == 'preparing')
          .length,
      'ready': rows.where((row) => _value(row, 'status') == 'ready').length,
      'served': rows.where((row) => _value(row, 'status') == 'served').length,
    };
    final filters = <(String, String)>[
      ('all', 'Toutes'),
      ('new', 'À préparer'),
      ('preparing', 'En préparation'),
      ('ready', 'Prêtes'),
      ('served', 'Servies'),
      ('cancelled', 'Annulées'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 620;
              final metrics = <(String, String, Color, IconData)>[
                (
                  'À préparer',
                  '${counts['new']}',
                  const Color(0xff079da4),
                  Icons.receipt_long_outlined,
                ),
                (
                  'En cuisine',
                  '${counts['preparing']}',
                  const Color(0xffdf9a20),
                  Icons.soup_kitchen_outlined,
                ),
                (
                  'Prêtes',
                  '${counts['ready']}',
                  const Color(0xff16814f),
                  Icons.check_circle_outline,
                ),
                (
                  'Servies',
                  '${counts['served']}',
                  restoMutedColor(context),
                  Icons.done_all,
                ),
              ];
              /// metric : regroupe le traitement de metric dans ce flux.
              Widget metric((String, String, Color, IconData) item) =>
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 10 : 14,
                      vertical: 12,
                    ),
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: restoPanelColor(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: restoPanelBorder(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(item.$4, color: item.$3, size: compact ? 18 : 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.$2,
                                style: TextStyle(
                                  color: restoTextColor(context),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                item.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: restoMutedColor(context),
                                  fontSize: compact ? 10 : 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
              if (compact) {
                return Wrap(
                  spacing: 0,
                  runSpacing: 0,
                  children: [
                    for (var i = 0; i < metrics.length; i++)
                      SizedBox(
                        width: (constraints.maxWidth - 8) / 2,
                        child: metric(metrics[i]),
                      ),
                  ],
                );
              }
              return Row(
                children: [
                  for (final item in metrics) Expanded(child: metric(item)),
                ],
              );
            },
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            children: [
              for (final filter in filters)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      filter.$1 == 'all'
                          ? 'Toutes · ${rows.length}'
                          : '${filter.$2} · ${rows.where((row) => _value(row, 'status') == filter.$1).length}',
                    ),
                    selected: _orderFilter == filter.$1,
                    onSelected: (_) => setState(() => _orderFilter = filter.$1),
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _orderFilter == filter.$1
                          ? Theme.of(context).colorScheme.onPrimary
                          : restoMutedColor(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    'Aucune commande dans cette étape.',
                    style: TextStyle(color: restoMutedColor(context)),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 700) {
                      final cardWidth = ((constraints.maxWidth - 40) / 2).clamp(
                        300.0,
                        440.0,
                      );
                      return SingleChildScrollView(
                        key: ValueKey('orders:$_page:$_orderFilter'),
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            for (final order in visible)
                              SizedBox(
                                width: cardWidth,
                                child: _row('orders', order, workspace),
                              ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      key: ValueKey('orders:$_page:$_orderFilter'),
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                      itemCount: visible.length,
                      itemBuilder: (_, index) =>
                          _row('orders', visible[index], workspace),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// _appHeader : regroupe le traitement de _appHeader dans ce flux.
  Widget _appHeader(
    Workspace workspace,
    List<String> sections,
    String section,
    bool wide,
  ) {
    final dark = restoIsDark(context);
    final primaryText = restoTextColor(context);
    final mutedText = restoMutedColor(context);
    final accent = restoAccentColor(context);
    final activeTable = _composerTable == null
        ? null
        : workspace
              .choices('tables')
              .where((table) => table['id'].toString() == _composerTable)
              .firstOrNull;
    final venueName =
        activeTable?['name']?.toString() ?? workspace.restaurant.name;
    final areaName =
        activeTable?['area']?.toString() ?? workspace.restaurant.roleLabel;
    final date = _dateLabel(_headerTime);
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const RestoLogo(size: 38),
        const SizedBox(width: 9),
        RestoBrandText(
          style: TextStyle(
            color: primaryText,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
    final venue = widget.restaurants.length > 1
        ? DropdownButton<int>(
            value: widget.selectedRestaurant,
            underline: const SizedBox.shrink(),
            items: [
              for (var i = 0; i < widget.restaurants.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    i == widget.selectedRestaurant
                        ? workspace.restaurant.name
                        : widget.restaurants[i].name,
                  ),
                ),
            ],
            onChanged: widget.signingOut
                ? null
                : (index) {
                    if (index != null) widget.onRestaurantSelected(index);
                  },
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                venueName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: primaryText,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                areaName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: mutedText, fontSize: 11),
              ),
            ],
          );
    final tabs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final key in sections.where((key) => key != 'checkout'))
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                avatar: Icon(
                  _sections[key]!.$2,
                  size: 17,
                  color: key == section ? accent : mutedText,
                ),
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
                selectedColor: Colors.transparent,
                backgroundColor: Colors.transparent,
                pressElevation: 0,
                labelStyle: TextStyle(
                  color: key == section ? accent : primaryText,
                  fontWeight: FontWeight.w800,
                ),
                side: BorderSide.none,
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
    final dateChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: dark ? const Color(0x5516221d) : const Color(0xeef9fbf6),
        border: Border.all(color: restoPanelBorder(context)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: 17, color: mutedText),
          const SizedBox(width: 6),
          Text(
            date,
            style: TextStyle(
              color: primaryText,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    final checkout = sections.contains('checkout')
        ? section == 'checkout'
              ? FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _load(section: 'orders', page: 1),
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: const Text('Additions'),
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: dark
                        ? const Color(0xff14231e)
                        : Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _load(section: 'checkout', page: 1),
                  icon: const Icon(Icons.point_of_sale_outlined, size: 17),
                  label: const Text('Additions'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryText,
                    side: BorderSide(color: restoPanelBorder(context)),
                    visualDensity: VisualDensity.compact,
                  ),
                )
        : const SizedBox.shrink();
    final themeSelector = RestoThemeSelector(
      darkMode: widget.darkMode,
      onChanged: widget.onThemeChanged,
    );
    final notificationButton = IconButton(
      tooltip: 'Notifications',
      onPressed: _showNotifications,
      icon: Badge(
        isLabelVisible: _unreadAlerts > 0,
        label: Text('$_unreadAlerts'),
        child: Icon(Icons.notifications_outlined, color: primaryText),
      ),
    );
    final signOut = IconButton(
      tooltip: 'Se deconnecter',
      onPressed: widget.signingOut ? null : widget.onSignOut,
      icon: Icon(Icons.logout, color: primaryText),
    );
    final account = Text(
      widget.accountName.isEmpty
          ? workspace.restaurant.roleLabel
          : widget.accountName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: mutedText,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: wide ? 16 : 10,
        vertical: wide ? 10 : 8,
      ),
      decoration: BoxDecoration(
        color: restoPanelColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: restoPanelBorder(context)),
      ),
      child: wide
          ? Row(
              children: [
                brand,
                const SizedBox(width: 16),
                Container(
                  width: 1,
                  height: 34,
                  color: restoPanelBorder(context),
                ),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: venue,
                ),
                const SizedBox(width: 12),
                Expanded(child: tabs),
                const SizedBox(width: 8),
                dateChip,
                const SizedBox(width: 8),
                checkout,
                notificationButton,
                themeSelector,
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: account,
                ),
                signOut,
              ],
            )
          : Column(
              children: [
                Row(children: [brand, const Spacer(), signOut]),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: venue),
                    const SizedBox(width: 8),
                    account,
                  ],
                ),
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: tabs),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    dateChip,
                    checkout,
                    notificationButton,
                    themeSelector,
                  ],
                ),
              ],
            ),
    );
  }

  /// _dateLabel : regroupe le traitement de _dateLabel dans ce flux.
  String _dateLabel(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '${value.day} ${months[value.month - 1]} ${value.year} | $hour:$minute';
  }

  /// _tablePlan : regroupe le traitement de _tablePlan dans ce flux.
  Widget _tablePlan(List<Json> tables, Workspace workspace) {
    final areas = <String, List<Json>>{};
    for (final table in tables) {
      areas.putIfAbsent(_value(table, 'area'), () => []).add(table);
    }
    final areaNames = areas.keys.toList()..sort();
    final selectedArea = areaNames.contains(_selectedTableArea)
        ? _selectedTableArea!
        : areaNames.firstOrNull;
    if (selectedArea != _selectedTableArea) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedTableArea = selectedArea);
      });
    }
    final unavailable = tables
        .where((table) => const {true, 1, '1'}.contains(table['occupied']))
        .length;
    final occupied = tables
        .where(
          (table) => const {true, 1, '1'}.contains(table['hasActiveOrder']),
        )
        .length;
    final held = tables
        .where((table) => const {true, 1, '1'}.contains(table['held']))
        .length;
    final selectedTables = selectedArea == null
        ? const <Json>[]
        : areas[selectedArea] ?? const <Json>[];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: Row(
            children: [
              _tableMetric(
                'Libres',
                tables.length - unavailable,
                const Color(0xff16814f),
                Icons.event_available_outlined,
              ),
              const SizedBox(width: 8),
              _tableMetric(
                'Occupées',
                occupied,
                const Color(0xffd98722),
                Icons.people_alt_outlined,
              ),
              const SizedBox(width: 8),
              _tableMetric(
                'Réservées',
                held,
                const Color(0xff5877c7),
                Icons.bookmark_border,
              ),
            ],
          ),
        ),
        if (areaNames.length > 1)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              children: [
                for (final area in areaNames)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$area · ${areas[area]!.length}'),
                      selected: area == selectedArea,
                      onSelected: (_) =>
                          setState(() => _selectedTableArea = area),
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: area == selectedArea
                            ? Theme.of(context).colorScheme.onPrimary
                            : restoMutedColor(context),
                      ),
                    ),
                  ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 8),
            child: Row(
              children: [
                Icon(
                  Icons.meeting_room_outlined,
                  color: restoAccentColor(context),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  selectedArea?.isNotEmpty == true ? selectedArea! : 'Salle',
                  style: TextStyle(
                    color: restoTextColor(context),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '$occupied / ${tables.length} occupées',
                  style: TextStyle(
                    color: restoMutedColor(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: selectedTables.isEmpty
              ? Center(
                  child: Text(
                    'Aucune table dans cette zone.',
                    style: TextStyle(color: restoMutedColor(context)),
                  ),
                )
              : _tablePlanForAreas(selectedTables, workspace),
        ),
      ],
    );
  }

  /// _tableMetric : regroupe le traitement de _tableMetric dans ce flux.
  Widget _tableMetric(String label, int value, Color color, IconData icon) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            color: restoPanelColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: restoPanelBorder(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$value',
                      style: TextStyle(
                        color: restoTextColor(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: restoMutedColor(context),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  /// _tablePlanForAreas : regroupe le traitement de _tablePlanForAreas dans ce flux.
  Widget _tablePlanForAreas(List<Json> tables, Workspace workspace) {
    final areas = <String, List<Json>>{};
    for (final table in tables) {
      areas.putIfAbsent(_value(table, 'area'), () => []).add(table);
    }
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (final entry in areas.entries)
          Card(
            color: restoPanelColor(context),
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: restoPanelBorder(context)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.meeting_room_outlined,
                        color: restoAccentColor(context),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          entry.key.isEmpty ? 'Salle' : entry.key,
                          style: TextStyle(
                            color: restoTextColor(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${entry.value.where((t) => const {true, 1, '1'}.contains(t['occupied'])).length} / ${entry.value.length} occupées',
                        style: TextStyle(
                          color: restoMutedColor(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final placed =
                        constraints.maxWidth >= 600 &&
                        _tablesFitFloorPlan(entry.value, constraints.maxWidth);
                    if (!placed) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final table in entry.value)
                              _floorTable(table, workspace, width: 154),
                          ],
                        ),
                      );
                    }
                    return SizedBox(
                      height: 330,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(painter: _FloorGridPainter()),
                          ),
                          for (final table in entry.value)
                            Positioned(
                              left:
                                  10 +
                                  (constraints.maxWidth - 116)
                                          .clamp(0.0, double.infinity)
                                          .toDouble() *
                                      ((double.tryParse(
                                                    table['x'].toString(),
                                                  ) ??
                                                  0) /
                                              100)
                                          .clamp(0.0, 1.0)
                                          .toDouble(),
                              top:
                                  10 +
                                  210 *
                                      ((double.tryParse(
                                                    table['y'].toString(),
                                                  ) ??
                                                  0) /
                                              100)
                                          .clamp(0.0, 1.0)
                                          .toDouble(),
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

  /// _tablesFitFloorPlan : regroupe le traitement de _tablesFitFloorPlan dans ce flux.
  bool _tablesFitFloorPlan(List<Json> tables, double width) {
    if (tables.isEmpty ||
        tables.length >= 10 ||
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

  /// _floorTable : regroupe le traitement de _floorTable dans ce flux.
  Widget _floorTable(Json table, Workspace workspace, {double width = 116}) {
    final dark = restoIsDark(context);
    final occupied = const {true, 1, '1'}.contains(table['occupied']);
    final canEdit = workspace.restaurant.canManage;
    final canRelease =
        workspace.restaurant.canServe &&
        const {true, 1, '1'}.contains(table['held']) &&
        !const {true, 1, '1'}.contains(table['hasActiveOrder']);
    return SizedBox(
      width: width,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Material(
            color: occupied
                ? (dark ? const Color(0xff392b1d) : const Color(0xfffff0e2))
                : (dark ? const Color(0xff1b342c) : const Color(0xffe8f6f5)),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: !_busy ? () => _showTableDetails(table, workspace) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: occupied
                        ? const Color(0xffe88820)
                        : const Color(0xff079da4),
                    width: 1.5,
                  ),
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
                    Text(
                      _value(table, 'name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: restoTextColor(context),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${_value(table, 'seats')} places',
                      style: TextStyle(
                        color: restoMutedColor(context),
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      occupied ? 'Occupée' : 'Libre',
                      style: TextStyle(
                        color: occupied
                            ? (dark
                                  ? const Color(0xffffca83)
                                  : const Color(0xffa45505))
                            : restoAccentColor(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (canEdit || canRelease)
            Positioned(
              top: 0,
              right: 0,
              child: PopupMenuButton<String>(
                enabled: !_busy,
                tooltip: 'Actions : ${_value(table, 'name')}',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 140),
                icon: const Icon(Icons.more_vert, size: 18),
                onSelected: (choice) {
                  if (choice == 'edit') {
                    _edit('table', workspace, table);
                  } else {
                    _confirmAction('Libérer cette table ?', 'table-release', {
                      'table': table['id'],
                    });
                  }
                },
                itemBuilder: (_) => [
                  if (canEdit)
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Modifier la table'),
                    ),
                  if (canRelease)
                    const PopupMenuItem(
                      value: 'release',
                      child: Text('Libérer la table'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// _showTableDetails : regroupe le traitement de _showTableDetails dans ce flux.
  Future<void> _showTableDetails(Json table, Workspace workspace) async {
    final occupied = const {true, 1, '1'}.contains(table['occupied']);
    final held = const {true, 1, '1'}.contains(table['held']);
    final activeOrder = const {true, 1, '1'}.contains(table['hasActiveOrder']);
    final canCreateOrder =
        workspace.restaurant.canServe &&
        !occupied &&
        _pendingOrder == null &&
        workspace.choices('menu').isNotEmpty;
    final canRelease = workspace.restaurant.canServe && held && !activeOrder;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color:
                          (occupied
                                  ? const Color(0xffd98722)
                                  : const Color(0xff16814f))
                              .withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.table_restaurant_outlined,
                      color: occupied
                          ? const Color(0xffd98722)
                          : const Color(0xff16814f),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Table ${_value(table, 'name')}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${_value(table, 'area')} · ${_value(table, 'seats')} places',
                          style: TextStyle(color: restoMutedColor(context)),
                        ),
                      ],
                    ),
                  ),
                  Chip(
                    avatar: Icon(
                      occupied ? Icons.circle : Icons.check_circle,
                      size: 12,
                      color: occupied
                          ? const Color(0xffd98722)
                          : const Color(0xff16814f),
                    ),
                    label: Text(
                      held && !activeOrder
                          ? 'Réservée'
                          : occupied
                          ? 'Occupée'
                          : 'Libre',
                    ),
                    side: BorderSide.none,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (canCreateOrder)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    setState(() => _composerTable = _value(table, 'id'));
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Prendre une commande'),
                )
              else if (activeOrder)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    setState(() {
                      _section = 'orders';
                      _page = 1;
                      _orderFilter = 'all';
                    });
                    _load(section: 'orders', page: 1);
                  },
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Ouvrir les commandes'),
                )
              else if (!occupied && workspace.choices('menu').isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Ajoutez des articles au menu avant de prendre une commande.',
                  ),
                ),
              if (canRelease)
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          Navigator.pop(sheetContext);
                          _action('table-release', {'table': table['id']});
                        },
                  icon: const Icon(Icons.event_busy_outlined),
                  label: const Text('Libérer la table'),
                ),
              if (workspace.restaurant.canManage)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _edit('table', workspace, table);
                  },
                  icon: const Icon(Icons.tune),
                  label: const Text('Modifier la table'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// _checkoutTicket : regroupe le traitement de _checkoutTicket dans ce flux.
  Widget _checkoutTicket(Json order) {
    final dark = restoIsDark(context);
    final primaryText = restoTextColor(context);
    final mutedText = restoMutedColor(context);
    final accent = restoAccentColor(context);
    final currency = _value(order, 'currency').isEmpty
        ? 'EUR'
        : _value(order, 'currency');
    final items =
        (order['items'] as List<Object?>?)
            ?.cast<Json>()
            .where((item) => _value(item, 'status') != 'cancelled')
            .toList() ??
        const <Json>[];
    final total = _number(order['total']);
    final payment = orderPaymentMethods[order['paymentMethod']];
    final paymentConfirmed = _paymentConfirmed(order);
    final canRecordPayment =
        order['paymentMethod'] == 'counter' &&
        order['status'] == 'served' &&
        !paymentConfirmed;
    return Card(
      color: restoPanelColor(context),
      margin: const EdgeInsets.all(6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: accent, width: 1.3),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Ticket #${order['number']}',
                    style: TextStyle(
                      color: primaryText,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0x338cdbb4)
                        : const Color(0xffe2f0e7),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    'NON FISCAL',
                    style: TextStyle(
                      color: accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _value(order, 'tableName').isEmpty
                  ? 'À emporter'
                  : 'Table ${_value(order, 'tableName')}',
              style: TextStyle(color: mutedText),
            ),
            const SizedBox(height: 4),
            Text(
              'ADDITION PROVISOIRE · ADD-${order['number'].toString().padLeft(6, '0')}',
              style: TextStyle(
                color: mutedText,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              payment == null
                  ? 'Document non fiscal'
                  : 'Document non fiscal · $payment',
              style: TextStyle(color: mutedText, fontSize: 11),
            ),
            Divider(height: 22, color: restoPanelBorder(context)),
            Flexible(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).width < 650 ? 120 : 150,
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 7),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final quantity = _number(item['quantity']);
                    final unitPrice = _number(item['unitPrice']);
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${quantity.toStringAsFixed(0)} × ${_value(item, 'name')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: primaryText),
                          ),
                        ),
                        Text(
                          _money(quantity * unitPrice, currency),
                          style: TextStyle(
                            color: primaryText,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            Divider(height: 20, color: restoPanelBorder(context)),
            Row(
              children: [
                Expanded(
                  child: Text(
                    paymentConfirmed ? 'TOTAL RÉGLÉ' : 'TOTAL À PAYER',
                    style: TextStyle(
                      color: mutedText,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .5,
                    ),
                  ),
                ),
                Text(
                  _money(total, currency),
                  style: TextStyle(
                    color: accent,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _printCheckoutTicket(order),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('Imprimer l’addition'),
            ),
            if (canRecordPayment)
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _confirmAction(
                        'Confirmer le règlement de ${_money(total, currency)} ?',
                        'order-payment',
                        {'order': order['number']},
                      ),
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Marquer comme réglée'),
              ),
          ],
        ),
      ),
    );
  }

  /// _row : regroupe le traitement de _row dans ce flux.
  Widget _row(String section, Json row, Workspace workspace) {
    final dark = restoIsDark(context);
    final primaryText = restoTextColor(context);
    final mutedText = restoMutedColor(context);
    final restaurant = workspace.restaurant;
    final status = _value(row, 'status');
    final state = _statuses[status] ?? status;
    final title = switch (section) {
      'orders' => 'Commande #${row['number']}',
      'checkout' => 'Ticket #${row['number']}',
      'kitchen' => '${row['quantity']} × ${row['name']}',
      _ => _value(row, 'name'),
    };
    final subtitle = switch (section) {
      'orders' || 'checkout' =>
        _value(row, 'tableName').isEmpty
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
      'reservations' => [
        _value(row, 'tableName'),
        '${row['guests']} personne(s)',
        if (workspaceDate(row['startsAt']) case final start?)
          workspaceTime(context, start),
        if (workspaceDate(row['endsAt']) case final end?)
          'Fin : ${workspaceTime(context, end)}',
        _value(row, 'contact'),
        state,
      ].where((part) => part.isNotEmpty).join(' · '),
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
      'orders' when status == 'ready' && restaurant.canServe =>
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _action('order-status', {
                  'order': row['number'],
                  'status': 'served',
                }, refreshSection: 'checkout'),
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
      'stock' when restaurant.canMoveStock => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: _busy ? null : () => _movement(row),
            child: const Text('Mouvement'),
          ),
          IconButton(
            tooltip: 'Modifier l’article',
            onPressed: _busy ? null : () => _edit('stock', workspace, row),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      'reservations' when restaurant.canServe && status == 'booked' =>
        PopupMenuButton<String>(
          enabled: !_busy,
          tooltip: 'Actions de réservation',
          onSelected: (choice) {
            if (choice == 'edit') {
              _edit('reservation', workspace, row);
            } else if (choice == 'seated') {
              _action('reservation-status', {
                'reservation': row['id'],
                'status': choice,
              });
            } else {
              _confirmAction(
                'Annuler cette réservation ?',
                'reservation-status',
                {'reservation': row['id'], 'status': choice},
              );
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('Modifier')),
            PopupMenuItem(value: 'seated', child: Text('Installer')),
            PopupMenuItem(value: 'cancelled', child: Text('Annuler')),
          ],
        ),
      _ => null,
    };
    if (section == 'checkout') return _checkoutTicket(row);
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
          color: restoPanelColor(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: .72)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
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
                      style: TextStyle(
                        color: primaryText,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        state,
                        style: TextStyle(
                          color: accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                details,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: mutedText, fontSize: 13),
              ),
              if (note.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: dark
                        ? const Color(0xffffcb83)
                        : const Color(0xff9a610d),
                    fontSize: 12,
                  ),
                ),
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
                        icon: Icon(
                          preparing
                              ? Icons.done_all
                              : Icons.soup_kitchen_outlined,
                          size: 18,
                        ),
                        label: Text(preparing ? 'Marquer prêt' : 'Préparer'),
                        style: FilledButton.styleFrom(
                          foregroundColor: preparing
                              ? const Color(0xff263238)
                              : Colors.white,
                          backgroundColor: accent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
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
      final editableLines = editable && !_paymentConfirmed(row);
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
        color: restoPanelColor(context),
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: statusColor,
            width: status == 'ready' ? 2 : 1,
          ),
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
                  style: TextStyle(
                    color: primaryText,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: status == 'ready'
                      ? const [
                          BoxShadow(color: Color(0x5532d583), blurRadius: 9),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (status == 'ready') ...[
                      const Icon(
                        Icons.check_circle,
                        size: 15,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      state.toUpperCase(),
                      style: TextStyle(
                        color: statusTextColor,
                        fontSize: 11,
                        letterSpacing: .35,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          subtitle: subtitle.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    subtitle,
                    style: TextStyle(color: mutedText, fontSize: 13),
                  ),
                ),
          trailing: action ?? Icon(Icons.expand_more, color: mutedText),
          children: [
            if (_value(row, 'note').isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0x664c351d)
                        : const Color(0xfffff5e8),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    'Note : ${_value(row, 'note')}',
                    style: TextStyle(
                      color: dark
                          ? const Color(0xffffcb83)
                          : const Color(0xff8b570d),
                    ),
                  ),
                ),
              ),
            for (final line in lines)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(
                  '${line['quantity']} x ${line['name']}',
                  style: TextStyle(
                    color: primaryText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  [
                    _statuses[_value(line, 'status')] ?? _value(line, 'status'),
                    _value(line, 'note'),
                  ].where((part) => part.isNotEmpty).join(' · '),
                  style: TextStyle(color: mutedText),
                ),
                trailing: editableLines && line['status'] != 'cancelled'
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Modifier la quantite',
                            onPressed: _busy
                                ? null
                                : () => _editLine(row, line),
                            icon: const Icon(
                              Icons.edit,
                              color: Color(0xff087f88),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Retirer le plat',
                            onPressed: _busy
                                ? null
                                : () => _editLine(row, line, cancel: true),
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: Color(0xffc53c4a),
                            ),
                          ),
                        ],
                      )
                    : null,
              ),
            if (editable)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  children: [
                    if (editableLines)
                      OutlinedButton.icon(
                        onPressed: _busy || workspace.choices('menu').isEmpty
                            ? null
                            : () => _compose(workspace, order: row),
                        icon: const Icon(Icons.add),
                        label: const Text('Ajouter des plats'),
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _edit('order-note', workspace, row),
                      child: const Text('Modifier la note'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _edit('order-transfer', workspace, row),
                      child: const Text('Transférer'),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _cancelOrder(row),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Annuler'),
                    ),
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

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  State<_StockMovement> createState() => _StockMovementState();
}

class _StockMovementState extends State<_StockMovement> {
  final _form = GlobalKey<FormState>();
  String _kind = 'receipt';
  String _quantity = '';
  String _note = '';

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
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
            TextFormField(
              decoration: const InputDecoration(
                labelText: 'Note (facultative)',
              ),
              maxLength: 500,
              onChanged: (value) => _note = value.trim(),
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
                'note': _note,
              });
            }
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _WorkspaceAlert {
  const _WorkspaceAlert({
    required this.title,
    required this.detail,
    required this.createdAt,
  });

  final String title;
  final String detail;
  final DateTime createdAt;
}
