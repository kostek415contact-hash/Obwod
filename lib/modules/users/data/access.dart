/// Uprawnienia pracownika. Te same zapisy sprawdza serwer
/// (server/pb_migrations), program tylko chowa to, czego nie wolno.
library;

enum Level {
  none('Brak'),
  view('Podgląd'),
  edit('Edycja'),
  delete('Edycja i usuwanie');

  const Level(this.label);
  final String label;
}

typedef Area = ({String key, String label, String about});

const areas = <Area>[
  (key: 'client', label: 'Klienci', about: 'dane, opisy prac, zdjęcia'),
  (key: 'quote', label: 'Wyceny', about: ''),
  (key: 'item', label: 'Cennik', about: ''),
  (key: 'job', label: 'Zlecenia', about: 'kalendarz'),
  (key: 'protocol', label: 'Protokoły', about: 'pomiary i zestawy punktów'),
  (key: 'board', label: 'Rozdzielnice', about: ''),
  (key: 'stock', label: 'Magazyn', about: 'paragony i faktury'),
  (key: 'shopping', label: 'Zakupy', about: 'lista zakupów'),
  (key: 'payment', label: 'Płatności i zysk', about: 'także ceny zakupu'),
];

typedef Extra = ({String key, String area, String label});

const extras = <Extra>[
  (
    key: 'client.mine',
    area: 'client',
    label:
        'Tylko klienci z przydzielonych mu zleceń i dodani na tym urządzeniu',
  ),
  (
    key: 'protocol.approve',
    area: 'protocol',
    label: 'Zatwierdza i odblokowuje protokoły',
  ),
  (
    key: 'quote.full',
    area: 'quote',
    label: 'Rabat, podpis i zatwierdzanie wycen (bez tego tylko szkice)',
  ),
  (
    key: 'job.all',
    area: 'job',
    label: 'Widzi wszystkie zlecenia i przydziela je innym',
  ),
];

/// Uprawnienie, bez którego dany dział nie ma sensu (np. wycena bez klientów).
const _needs = {
  'quote': ['client', 'item'],
  'job': ['client'],
  'protocol': ['client'],
  'board': ['client'],
  'stock': ['item'],
  'shopping': ['item'],
  'payment': ['quote', 'client', 'item'],
};

Level levelOf(Set<String> perms, String area) => perms.contains('$area.delete')
    ? Level.delete
    : perms.contains('$area.edit')
    ? Level.edit
    : perms.contains('$area.view')
    ? Level.view
    : Level.none;

/// Zmienia poziom działu i pilnuje zależności: nadanie dokłada podgląd tego,
/// co potrzebne, a odebranie podglądu zabiera działy, które na nim stoją.
Set<String> withLevel(Set<String> perms, String area, Level level) {
  final out = {...perms}
    ..removeWhere(
      (p) => p == '$area.view' || p == '$area.edit' || p == '$area.delete',
    );
  for (final l in Level.values) {
    if (l != Level.none && l.index <= level.index) out.add('$area.${l.name}');
  }
  if (level == Level.none) {
    out.removeWhere((p) => p.startsWith('$area.'));
    for (final e in _needs.entries) {
      if (e.value.contains(area) && levelOf(out, e.key) != Level.none) {
        return withLevel(withLevel(out, e.key, Level.none), area, level);
      }
    }
  } else {
    for (final other in _needs[area] ?? const <String>[]) {
      out.add('$other.view');
    }
  }
  return out;
}

/// Zapis na koncie: „,client.view,client.edit,”. Przecinki z obu stron, żeby
/// serwer mógł szukać całej nazwy. Sam przecinek to „nic nie wolno”.
String encodePerms(Set<String> perms) =>
    perms.isEmpty ? ',' : ',${(perms.toList()..sort()).join(',')},';

Set<String> decodePerms(String text) =>
    text.split(',').where((p) => p.isNotEmpty).toSet();

/// To, co pracownik mógł przed wprowadzeniem uprawnień; obowiązuje, dopóki
/// właściciel nie zapisze mu nowych.
Set<String> legacyPerms({bool prices = false, bool delete = false}) {
  var out = <String>{};
  for (final area in ['client', 'quote', 'protocol', 'board', 'stock']) {
    out = withLevel(out, area, delete ? Level.delete : Level.edit);
  }
  out = withLevel(out, 'shopping', Level.delete);
  out = withLevel(out, 'job', delete ? Level.delete : Level.view);
  return withLevel(
    out,
    'item',
    !prices
        ? Level.view
        : delete
        ? Level.delete
        : Level.edit,
  );
}

/// Gotowe grupy na początek; właściciel może je zmieniać i usuwać.
Map<String, Set<String>> starterGroups() {
  Set<String> make(Map<String, Level> levels, [List<String> more = const []]) {
    var out = <String>{};
    for (final e in levels.entries) {
      out = withLevel(out, e.key, e.value);
    }
    return {...out, ...more};
  }

  const view = Level.view, edit = Level.edit;
  return {
    'Pomiarowiec': make({
      'protocol': edit,
      'board': edit,
      'client': edit,
      'job': view,
      'stock': edit,
      'shopping': edit,
    }),
    'Sprawdzający': make(
      {
        'protocol': edit,
        'board': edit,
        'client': edit,
        'quote': edit,
        'job': edit,
        'stock': edit,
        'shopping': edit,
      },
      ['job.all', 'protocol.approve'],
    ),
    'Monter': make({
      'quote': edit,
      'client': edit,
      'board': edit,
      'job': view,
      'stock': edit,
      'shopping': edit,
    }),
  };
}

/// Co wolno zalogowanej osobie.
class Access {
  const Access({
    this.role = '',
    this.perms = '',
    this.prices = false,
    this.delete = false,
  });

  /// Puste: program bez serwera.
  final String role, perms;
  final bool prices, delete;

  bool get all => role.isEmpty || role == 'owner';

  Set<String> get _set => perms.isEmpty
      ? legacyPerms(prices: prices, delete: delete)
      : decodePerms(perms);

  bool can(String permission) {
    if (all) return true;
    if (role == 'viewer') {
      return permission.endsWith('.view') &&
              !permission.startsWith('payment.') ||
          permission == 'job.all';
    }
    return role == 'worker' && _set.contains(permission);
  }

  /// Może zatwierdzać protokoły.
  bool get approves => edits('protocol') && can('protocol.approve');

  /// Ma widzieć tylko swoich klientów. To porządek na ekranie, nie zamek:
  /// dane innych i tak trafiają na urządzenie.
  bool get onlyMine => role == 'worker' && can('client.mine');

  bool sees(String area) => can('$area.view');
  bool edits(String area) => can('$area.edit');
  bool deletes(String area) => can('$area.delete');
}
