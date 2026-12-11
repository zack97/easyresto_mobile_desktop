/// Navigation : Champs et dialogues des actions du poste natif.

import 'package:flutter/material.dart';

import '../core/easyresto_api.dart';

Map<String, String> workspaceChoices(List<Json> rows) => {
  for (final row in rows) row['id'].toString(): row['name'].toString(),
};

DateTime? workspaceDate(Object? seconds) {
  final value = double.tryParse(seconds?.toString() ?? '');
  if (value == null || !value.isFinite || value < 0 || value > 2147483647) {
    return null;
  }
  return DateTime.fromMillisecondsSinceEpoch((value * 1000).round());
}

String workspaceTime(BuildContext context, DateTime date) =>
    '${MaterialLocalizations.of(context).formatCompactDate(date)} · '
    '${TimeOfDay.fromDateTime(date).format(context)}';

enum WorkspaceFieldType { text, number, choice, date }

typedef WorkspaceEdit = ({String title, List<WorkspaceField> fields, Json ids});

WorkspaceEdit workspaceEdit(
  String action,
  Workspace workspace, [
  Json? existing,
]) {
  final row = existing ?? const <String, Object?>{};
  final editing = existing != null;
  final now = DateTime.now();
  final starts =
      workspaceDate(row['startsAt']) ?? now.add(const Duration(minutes: 30));
  final ends =
      workspaceDate(row['endsAt']) ?? starts.add(const Duration(hours: 1));
  const choice = WorkspaceFieldType.choice;
  const number = WorkspaceFieldType.number;
  const date = WorkspaceFieldType.date;
  switch (action) {
    case 'area':
      return (
        title: editing ? 'Modifier la zone' : 'Ajouter une zone',
        ids: {if (editing) 'area': row['id']},
        fields: [
          WorkspaceField('name', 'Nom', initial: row['name'], maxLength: 100),
          WorkspaceField(
            'sortOrder',
            'Ordre d?affichage',
            initial: row['sortOrder'] ?? 0,
            type: number,
            maximum: 65535,
          ),
        ],
      );
    case 'table':
      return (
        title: editing ? 'Modifier la table' : 'Ajouter une table',
        ids: {if (editing) 'table': row['id']},
        fields: [
          WorkspaceField(
            'name',
            'Nom de la table',
            initial: row['name'],
            maxLength: 40,
          ),
          WorkspaceField(
            'area',
            'Zone',
            type: choice,
            initial:
                row['areaId'] ?? workspace.choices('areas').firstOrNull?['id'],
            choices: workspaceChoices(workspace.choices('areas')),
          ),
          WorkspaceField(
            'seats',
            'Nombre de places',
            type: number,
            initial: row['seats'] ?? 2,
            minimum: 1,
            maximum: 65535,
          ),
          WorkspaceField(
            'x',
            'Position horizontale (%)',
            type: number,
            initial: row['x'] ?? 0,
            decimals: 2,
            maximum: 100,
          ),
          WorkspaceField(
            'y',
            'Position verticale (%)',
            type: number,
            initial: row['y'] ?? 0,
            decimals: 2,
            maximum: 100,
          ),
        ],
      );
    case 'stock':
      return (
        title: editing ? 'Modifier l’article' : 'Ajouter un article',
        ids: {if (editing) 'item': row['id']},
        fields: [
          WorkspaceField('name', 'Nom', initial: row['name'], maxLength: 150),
          WorkspaceField('unit', 'Unité', initial: row['unit'], maxLength: 24),
          WorkspaceField(
            'threshold',
            'Seuil d’alerte',
            type: number,
            initial: row['threshold'],
            required: false,
            decimals: 3,
            maximum: 999999999.999,
          ),
        ],
      );
    case 'reservation':
      return (
        title: editing ? 'Modifier la réservation' : 'Nouvelle réservation',
        ids: {if (editing) 'reservation': row['id']},
        fields: [
          WorkspaceField(
            'name',
            'Nom de la réservation',
            initial: row['name'],
            maxLength: 100,
          ),
          WorkspaceField(
            'contact',
            'Coordonnées',
            initial: row['contact'],
            required: false,
            maxLength: 150,
          ),
          WorkspaceField(
            'table',
            'Table',
            type: choice,
            initial: row['tableId'],
            choices: {
              for (final table in workspace.choices('tables'))
                table['id'].toString():
                    '${table['name']} · ${table['seats']} places',
            },
          ),
          WorkspaceField(
            'guests',
            'Nombre de personnes',
            type: number,
            initial: row['guests'] ?? 2,
            minimum: 1,
            maximum: 65535,
          ),
          WorkspaceField(
            'startsAt',
            'Arrivée (heure locale)',
            type: date,
            initial: starts,
          ),
          WorkspaceField(
            'endsAt',
            'Départ prévu (heure locale)',
            type: date,
            initial: ends,
          ),
        ],
      );
    case 'order-note':
      return (
        title: 'Modifier la note',
        ids: {'order': row['number'], 'version': row['version']},
        fields: [
          WorkspaceField(
            'note',
            'Note',
            initial: row['note'],
            required: false,
            maxLength: 500,
          ),
        ],
      );
    case 'order-transfer':
      return (
        title: 'Transférer la commande',
        ids: {'order': row['number'], 'version': row['version']},
        fields: [
          WorkspaceField(
            'table',
            'Destination',
            type: choice,
            initial: row['tableId'] ?? 'takeaway',
            choices: {
              'takeaway': 'À emporter',
              ...workspaceChoices(workspace.choices('tables')),
            },
          ),
        ],
      );
    case 'settings':
      final settings = workspace.options['settings'] as Json? ?? const {};
      return (
        title: 'Paramètres de l’établissement',
        ids: const {},
        fields: [
          WorkspaceField(
            'name',
            'Nom',
            initial: workspace.restaurant.name,
            maxLength: 150,
          ),
          WorkspaceField(
            'timezone',
            'Fuseau horaire (ex. Europe/Brussels)',
            initial: settings['timezone'],
            maxLength: 64,
          ),
          WorkspaceField(
            'currency',
            'Devise (code à trois lettres)',
            initial: settings['currency'],
            maxLength: 3,
          ),
          WorkspaceField(
            'language',
            'Langue',
            type: choice,
            initial: settings['language'],
            choices: const {'fr': 'Français', 'en': 'English'},
          ),
        ],
      );
    default:
      throw ArgumentError.value(action, 'action');
  }
}

class WorkspaceField {
  const WorkspaceField(
    this.key,
    this.label, {
    this.initial,
    this.type = WorkspaceFieldType.text,
    this.required = true,
    this.maxLength,
    this.choices = const {},
    this.decimals = 0,
    this.minimum = 0,
    this.maximum,
  });

  final String key;
  final String label;
  final Object? initial;
  final WorkspaceFieldType type;
  final bool required;
  final int? maxLength;
  final Map<String, String> choices;
  final int decimals;
  final num minimum;
  final num? maximum;

  String? validate(String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) return required ? 'Renseignez ce champ.' : null;
    if (type == WorkspaceFieldType.number) {
      final normalized = value.replaceAll(',', '.');
      final pattern = decimals == 0
          ? r'^\d+$'
          : '^\\d+(\\.\\d{1,$decimals})?\$';
      final number = num.tryParse(normalized);
      if (!RegExp(pattern).hasMatch(normalized) ||
          number == null ||
          number < minimum ||
          (maximum != null && number > maximum!)) {
        return 'Saisissez une valeur valide.';
      }
    }
    return null;
  }
}

class WorkspaceActionDialog extends StatefulWidget {
  const WorkspaceActionDialog({
    required this.title,
    required this.fields,
    required this.submit,
    super.key,
  });

  final String title;
  final List<WorkspaceField> fields;
  final Future<String?> Function(Json values) submit;

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  State<WorkspaceActionDialog> createState() => _WorkspaceActionDialogState();
}

class _WorkspaceActionDialogState extends State<WorkspaceActionDialog> {
  final _form = GlobalKey<FormState>();
  late final _values = <String, Object?>{
    for (final field in widget.fields) field.key: field.initial,
  };
  bool _busy = false;
  String? _error;

  /// _submit : regroupe le traitement de _submit dans ce flux.
  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.submit({
      for (final entry in _values.entries)
        entry.key: switch (entry.value) {
          DateTime date => date.millisecondsSinceEpoch ~/ 1000,
          _ => entry.value,
        },
    });
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _error = error;
        _busy = false;
      });
    }
  }

  /// _field : regroupe le traitement de _field dans ce flux.
  Widget _field(WorkspaceField field) {
    final value = _values[field.key];
    final decoration = InputDecoration(labelText: field.label);
    switch (field.type) {
      case WorkspaceFieldType.choice:
        final selected = value?.toString();
        return DropdownButtonFormField<String>(
          initialValue: field.choices.containsKey(selected) ? selected : null,
          isExpanded: true,
          decoration: decoration,
          items: [
            for (final option in field.choices.entries)
              DropdownMenuItem(value: option.key, child: Text(option.value)),
          ],
          onChanged: _busy ? null : (value) => _values[field.key] = value,
          onSaved: (value) => _values[field.key] = value,
          validator: (value) =>
              value == null && field.required ? 'Choisissez une option.' : null,
        );
      case WorkspaceFieldType.date:
        return FormField<DateTime>(
          initialValue: value as DateTime?,
          onSaved: (value) => _values[field.key] = value,
          validator: (value) => value == null ? 'Choisissez une date.' : null,
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: _busy ? null : () => _pickDate(state),
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  state.value == null
                      ? field.label
                      : '${field.label} : ${workspaceTime(context, state.value!)}',
                ),
              ),
              if (state.hasError) Text(state.errorText!),
            ],
          ),
        );
      case WorkspaceFieldType.text:
      case WorkspaceFieldType.number:
        return TextFormField(
          initialValue: value?.toString() ?? '',
          enabled: !_busy,
          decoration: decoration,
          maxLength: field.maxLength,
          keyboardType: switch (field.type) {
            WorkspaceFieldType.number => TextInputType.numberWithOptions(
              decimal: field.decimals > 0,
            ),
            _ => TextInputType.text,
          },
          validator: field.validate,
          onSaved: (value) {
            final text = (value ?? '').trim();
            _values[field.key] = field.type == WorkspaceFieldType.number
                ? text.replaceAll(',', '.')
                : text;
          },
        );
    }
  }

  /// _pickDate : regroupe le traitement de _pickDate dans ce flux.
  Future<void> _pickDate(FormFieldState<DateTime> field) async {
    final date = field.value ?? DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: DateTime(1970),
      lastDate: DateTime(2038, 1, 18),
      initialDate: date,
    );
    if (day == null || !mounted || !field.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(date),
    );
    if (time == null || !mounted || !field.mounted) return;
    field.didChange(
      DateTime(day.year, day.month, day.day, time.hour, time.minute),
    );
  }

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _field(field),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
}
