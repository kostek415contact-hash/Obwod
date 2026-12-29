/// Jedna zmiana jednego pola. Zmian nikt nie poprawia ani nie kasuje.
class Change {
  const Change({
    required this.cid,
    required this.kind,
    required this.rid,
    required this.field,
    required this.value,
    required this.hlc,
    required this.base,
    required this.device,
    required this.author,
  });

  final String cid, kind, rid, field, device, author;

  /// Wartość zapisana jako JSON; pusty napis to usunięte pole.
  final String value;

  /// Znacznik tej zmiany i znaczniki zmian, które autor widział i zastępuje
  /// (po spacji; zwykle jeden).
  final String hlc, base;

  Iterable<String> get seen => base.isEmpty ? const [] : base.split(' ');

  Map<String, dynamic> toJson() => {
    'cid': cid,
    'kind': kind,
    'rid': rid,
    'field': field,
    'value': value,
    'hlc': hlc,
    'base': base,
    'device': device,
    'author': author,
  };

  static Change fromJson(Map<String, dynamic> j) => Change(
    cid: j['cid'] as String,
    kind: j['kind'] as String,
    rid: j['rid'] as String,
    field: j['field'] as String,
    value: j['value'] as String? ?? '',
    hlc: j['hlc'] as String,
    base: j['base'] as String? ?? '',
    device: j['device'] as String? ?? '',
    author: j['author'] as String? ?? '',
  );
}
