import 'package:obwod/modules/sync/data/documents.dart';

class Conflict {
  Conflict(
    this.id,
    this.kind,
    this.rid,
    this.doc,
    this.reason,
    this.at, {
    this.field = '',
    this.value = '',
    this.other = '',
  });
  final int id, at;
  final String kind, rid, reason;

  /// Dla „sprawdź”: pole, wartość obowiązująca i ta druga (JSON).
  final String field, value, other;
  final Doc doc;
  String get title => doc.deleted
      ? 'usunięcie'
      : '${doc.data['name'] ?? doc.data['title'] ?? doc.data['value'] ?? doc.data['text'] ?? ''}';
}

class SyncResult {
  int received = 0, sent = 0, conflicts = 0, skipped = 0;
  int files = 0, failedFiles = 0;

  /// Dokumenty połączone ze zmianami z innego urządzenia.
  int merged = 0;

  /// Usunięcia wstrzymane do potwierdzenia przez użytkownika.
  int held = 0;

  /// Zmiany z serwera czekają, aż użytkownik skończy edycję.
  bool deferred = false;
  @override
  String toString() => [
    'Pobrane: $received',
    'wysłane: $sent',
    if (merged > 0) 'połączone: $merged',
    if (conflicts > 0) 'konflikty: $conflicts',
    if (skipped > 0) 'niewysłane: $skipped',
    if (files > 0) 'zdjęcia: $files',
    if (failedFiles > 0)
      'zdjęcia nieprzesłane: $failedFiles (czy serwer jest zaktualizowany?)',
    if (held > 0) 'usunięcia do potwierdzenia: $held',
    if (deferred) 'pobieranie po zakończeniu edycji',
  ].join(', ');
}
