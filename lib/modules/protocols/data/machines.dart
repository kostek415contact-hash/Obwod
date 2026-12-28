import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/rows.dart';

/// Rodzaje urządzeń w badaniach izolacji; pierwszy jest domyślny.
const machineKinds = {
  'motors': {
    'zwarty': 'zwarty, uzwojenia połączone',
    'rozdzielony': 'zwarty, uzwojenia rozdzielone',
    'pierscieniowy': 'pierścieniowy',
  },
  'switches': {'stycznik': 'stycznik', 'wylacznik': 'wyłącznik'},
  'transformers': {
    'nn': 'niskiego napięcia',
    'suchy10': 'suchy SN do 10 kV',
    'suchy': 'suchy SN powyżej 10 kV',
    'olejowy': 'olejowy',
  },
};

/// Silnik, stycznik, wyłącznik albo transformator.
class MachineRow extends InsulationRow {
  MachineRow(super.p, super.survey, super.id);

  String get kind => get('rodzaj').isNotEmpty
      ? get('rodzaj')
      : machineKinds[survey]!.keys.first;

  @override
  List<String> get pairs => switch ((survey, kind)) {
    ('motors', 'rozdzielony') => [
      'U-PE', 'V-PE', 'W-PE', 'U-V', 'V-W', 'U-W', //
    ],
    ('motors', 'pierscieniowy') => ['UVW-PE', 'KLM-PE', 'UVW-KLM'],
    ('motors', _) => ['UVW-PE'],
    ('switches', _) => [
      'L1-L2', 'L1-L3', 'L2-L3', 'L1-PE', 'L2-PE', 'L3-PE', //
      'L1-T1', 'L2-T2', 'L3-T3', //
      if (kind == 'stycznik') 'A1-PE',
    ],
    _ => ['GN-DN', 'GN-PE', 'DN-PE'],
  };

  /// Wartość wymagana z literatury; wpisana ręcznie ma pierwszeństwo. Silniki:
  /// 5 MΩ przy odbiorze, okresowo 1000 Ω na 1 V napięcia znamionowego.
  String get suggested => switch ((survey, kind)) {
    ('motors', _) when get('tryb') == 'okresowe' => formatNumber(
      (parseNumber(get('un')) ?? 400) / 1000,
    ),
    ('motors', _) => '5',
    ('transformers', 'suchy10') => '15',
    ('transformers', 'suchy') => '25',
    ('transformers', 'olejowy') => '',
    _ => '1',
  };

  @override
  String get required => get('ra').isNotEmpty ? get('ra') : suggested;

  /// Napięcie probiercze: wpisane albo zwykłe dla rodzaju.
  String get voltage => get('u').isNotEmpty
      ? get('u')
      : survey == 'transformers' && kind != 'nn'
      ? '2500'
      : '500';
}

List<MachineRow> machineRows(Protocol p, String survey) => [
  for (final id in rowIds(p, survey)) MachineRow(p, survey, id),
];

/// Nowe urządzenie: ustawienia jak w poprzednim, odczyty puste.
MachineRow addMachineRow(Protocol p, String survey, String id) {
  final last = machineRows(p, survey).lastOrNull;
  final row = MachineRow(p, survey, id)..set('n', nextOrder(p, survey));
  for (final field in ['rodzaj', 'u', 'ra', 'un', 'tryb']) {
    row.set(field, last?.get(field) ?? '');
  }
  return row;
}
