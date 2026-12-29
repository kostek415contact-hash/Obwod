part of 'surveys.dart';

class SurveyScreen extends StatefulWidget {
  const SurveyScreen(
    this.p,
    this.survey, {
    required this.change,
    this.embedded = false,
    this.older = const [],
    this.app,
    super.key,
  });
  final Iterable<Protocol> older;
  final AppData? app;

  /// Bez własnego paska: obok listy badań.
  final bool embedded;
  final Protocol p;
  final Survey survey;
  final void Function(VoidCallback) change;
  @override
  State<SurveyScreen> createState() => _SurveyScreenState();
}

class _SurveyScreenState extends State<SurveyScreen> {
  Protocol get p => widget.p;
  Survey get s => widget.survey;

  /// Odświeża pola po wstawieniu gotowej wartości.
  int picked = 0;

  /// Punkty z otwartym polem uwagi.
  final noted = <String>{};

  /// Jedno pytanie na ekranie; pamiętane do zamknięcia programu.
  static bool single = false;

  /// Numer pytania; null: pierwsze nieocenione.
  int? shown;

  void change(VoidCallback update) {
    widget.change(update);
    setState(() {});
  }

  /// Ramki punktów, żeby po ocenie klawiszem przewinąć do następnego.
  final frames = <String, GlobalKey>{};

  /// Klawisze 1, 2, 3 oceniają pierwszy nieoceniony punkt.
  KeyEventResult rateByKey(FocusNode _, KeyEvent event) {
    final rating = const {'1': 'C', '2': 'NC', '3': 'ND'}[event.character];
    if (event is! KeyDownEvent ||
        rating == null ||
        s.table ||
        !s.isChecklist ||
        isTyping()) {
      return KeyEventResult.ignored;
    }
    String? next() => [
      for (final (id, _) in surveyItems(p, s))
        if (p.forms['${s.id}.$id'] == null) '${s.id}.$id',
    ].firstOrNull;
    final key = next();
    if (key == null) return KeyEventResult.handled;
    change(() => p.forms[key] = rating);
    if (frames[next()]?.currentContext case final at?) {
      Scrollable.ensureVisible(at, alignment: .3);
    }
    return KeyEventResult.handled;
  }

  /// Puste wartości nie zostają w protokole.
  void put(String key, String value) =>
      value.isEmpty ? p.forms.remove(key) : p.forms[key] = value;

  Widget input(String key, String label, {int lines = 1}) => TextFormField(
    key: ValueKey('$key#$picked'),
    initialValue: p.forms[key] ?? '',
    minLines: 1,
    maxLines: lines,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: (v) => widget.change(() => put(key, v.trim())),
  );

  Widget item(int number, (String, String) entry) {
    final (id, text) = entry;
    final key = '${s.id}.$id';
    final note = p.forms['$key.n'] != null || noted.contains(key);
    final scheme = Theme.of(context).colorScheme;
    final mark = switch (p.forms[key]) {
      'C' => Colors.green,
      'NC' => scheme.error,
      'ND' => scheme.outline,
      _ => null,
    };
    // każdy punkt w osobnej ramce, a pasek pokazuje ocenę
    return Card(
      key: frames.putIfAbsent(key, GlobalKey.new),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: mark ?? Colors.transparent, width: 5),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: LayoutBuilder(
          builder: (context, size) {
            final title = Text(
              '$number. $text',
              style: const TextStyle(fontWeight: FontWeight.w600),
            );
            final marks = Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final r in ratings.entries)
                  ChoiceChip(
                    label: Text(r.key == 'ND' ? 'nie dot.' : r.value),
                    visualDensity: VisualDensity.compact,
                    selected: p.forms[key] == r.key,
                    selectedColor:
                        (r.key == 'C'
                                ? Colors.green
                                : r.key == 'NC'
                                ? scheme.error
                                : scheme.outline)
                            .withValues(alpha: 0.35),
                    onSelected: (on) => change(() => put(key, on ? r.key : '')),
                  ),
                IconButton(
                  icon: const Icon(Icons.edit_note),
                  tooltip: 'Uwaga do punktu $number',
                  onPressed: () => setState(() => noted.add(key)),
                ),
                if (id.startsWith('own.'))
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Usuń punkt $number',
                    onPressed: () => change(
                      () => p.forms.removeWhere(
                        (k, _) => k == key || k.startsWith('$key.'),
                      ),
                    ),
                  ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (size.maxWidth >= 620)
                  Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 12),
                      marks,
                    ],
                  )
                else ...[
                  title,
                  const SizedBox(height: 6),
                  marks,
                ],
                if (note) ...[
                  const SizedBox(height: 6),
                  input('$key.n', 'Uwaga', lines: 4),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// Jedno świadome dotknięcie zamiast klikania każdego punktu.
  void restOk() => change(() {
    for (final (id, _) in surveyItems(p, s)) {
      p.forms.putIfAbsent('${s.id}.$id', () => 'C');
    }
  });

  Future<void> addItem() async {
    final v = await askFields(context, 'Własny punkt', {'Treść': ''}, lines: 3);
    if (v == null || v[0].isEmpty || !mounted) return;
    change(() => p.forms['${s.id}.own.${newId()}'] = v[0]);
  }

  Widget question() {
    final entries = surveyItems(p, s);
    final first = entries.indexWhere((e) => p.forms['${s.id}.${e.$1}'] == null);
    final at = shown ?? (first < 0 ? entries.length : first);
    if (at >= entries.length) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            unrated(p, s) == 0
                ? 'Wszystkie punkty ocenione.'
                : 'Zostały pominięte punkty: ${unrated(p, s)}.',
          ),
          const SizedBox(height: 12),
          if (unrated(p, s) > 0)
            OutlinedButton(
              onPressed: () => setState(() => shown = first),
              child: const Text('Wróć do pominiętych'),
            )
          else
            OutlinedButton(
              onPressed: () => setState(() => shown = 0),
              child: const Text('Przejrzyj od początku'),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Gotowe'),
          ),
        ],
      );
    }
    final (id, text) = entries[at];
    final key = '${s.id}.$id';
    final rated = p.forms[key];
    final scheme = Theme.of(context).colorScheme;
    void rate(String r) => change(() {
      p.forms[key] = r;
      // przy niezgodności zostajemy, żeby dopisać uwagę
      shown = r == 'NC' ? at : at + 1;
    });
    Widget answer(String r, String label, IconData icon, Color color) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
              backgroundColor: rated == r ? color.withValues(alpha: .25) : null,
              side: BorderSide(color: color, width: rated == r ? 3 : 1),
            ),
            onPressed: () => rate(r),
            icon: Icon(icon, color: color),
            label: Text(label, style: const TextStyle(fontSize: 18)),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GrowingBar(
          at / entries.length,
          from: at == 0 ? 0 : (at - 1) / entries.length,
        ),
        const SizedBox(height: 6),
        Text('${at + 1} z ${entries.length}'),
        const SizedBox(height: 16),
        Text(text, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 20),
        answer('C', 'Zgodne', Icons.check, Colors.green),
        answer('NC', 'Niezgodne', Icons.close, scheme.error),
        answer('ND', 'Nie dotyczy', Icons.remove, scheme.outline),
        if (rated == 'NC' || p.forms['$key.n'] != null || noted.contains(key))
          KeyedSubtree(
            key: ValueKey('note $key'),
            child: input('$key.n', 'Uwaga', lines: 4),
          )
        else
          TextButton.icon(
            onPressed: () => setState(() {
              noted.add(key);
              shown = at;
            }),
            icon: const Icon(Icons.edit_note),
            label: const Text('Dodaj uwagę'),
          ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: at == 0 ? null : () => setState(() => shown = at - 1),
              child: const Text('Wstecz'),
            ),
            TextButton(
              onPressed: () => setState(() => shown = at + 1),
              child: Text(rated == null ? 'Pomiń' : 'Dalej'),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> checklist() => [
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: unrated(p, s) == 0 ? null : restOk,
        icon: const Icon(Icons.done_all),
        label: const Text('Pozostałe: zgodne'),
      ),
    ),
    const SizedBox(height: 12),
    for (final (i, entry) in surveyItems(p, s).indexed) item(i + 1, entry),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: addItem,
        icon: const Icon(Icons.add),
        label: const Text('Własny punkt'),
      ),
    ),
    input('${s.id}.remarks', 'Uwagi', lines: 6),
  ];

  Map<String, Hint> get hints =>
      s.id == 'supply' ? supplyHints(p, widget.older) : const {};

  void take(Map<String, Hint> from) => change(() {
    for (final MapEntry(key: key, value: hint) in from.entries) {
      put('${s.id}.$key', hint.value);
    }
    picked++;
  });

  /// Podpowiedzi do pól, które są jeszcze puste.
  Map<String, Hint> get waiting => {
    for (final e in hints.entries)
      if (p.forms['${s.id}.${e.key}'] == null) e.key: e.value,
  };

  /// Rozdział instrukcji dla tego badania, jeśli jest.
  String get chapter => s.id == 'lightningVisual' ? 'lightning' : s.id;

  List<Widget> form() => [
    if (widget.app != null && instructions.any((i) => i.id == chapter))
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () =>
              InstructionsScreen.show(context, widget.app!, chapter),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Jak zmierzyć'),
        ),
      ),
    if (s.id == 'supply') ...[
      Text(
        'Układ sieci: ${p.usedNetworks.join(', ')} (ustawiasz go w kroku '
        '„Dane” albo przy punktach).',
      ),
      const SizedBox(height: 8),
      if (waiting case final empty when empty.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => take(empty),
            icon: const Icon(Icons.auto_fix_high),
            label: Text('Wpisz podpowiedzi do pustych pól: ${empty.length}'),
          ),
        ),
      const SizedBox(height: 12),
    ],
    // na szerszym ekranie dwie kolumny; nagłówki i długie opisy na całość
    LayoutBuilder(
      builder: (context, size) {
        final half = size.maxWidth >= 640 ? (size.maxWidth - 12) / 2 : null;
        return Wrap(
          spacing: 12,
          children: [
            for (final f in s.fields) ...[
              if (f.head.isNotEmpty)
                SizedBox(
                  width: size.maxWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 10),
                    child: Text(
                      f.head,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              SizedBox(
                width: f.lines > 1 ? size.maxWidth : half ?? size.maxWidth,
                child: block(f),
              ),
            ],
          ],
        );
      },
    ),
  ];

  /// Pole z wyborami; zaznaczony wybór drugim dotknięciem się kasuje.
  Widget block(SurveyField f) {
    final content = fieldOf(f);
    // pole z opisem we własnej ramce, żeby było widać, co do czego należy
    return f.help.isEmpty
        ? content
        : Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: content,
            ),
          );
  }

  Widget fieldOf(SurveyField f) {
    final key = '${s.id}.${f.key}';
    // w opisach kilkuliniowych wybory się dopisują
    List<String> parts() =>
        (p.forms[key] ?? '').split(', ').where((v) => v.isNotEmpty).toList();
    bool on(String v) => f.lines > 1 ? parts().contains(v) : p.forms[key] == v;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // długa nazwa nad polem, żeby się nie ucinała
        if (f.help.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(f.label, style: Theme.of(context).textTheme.titleSmall),
          ),
        input(key, f.help.isEmpty ? f.label : 'Wpisz', lines: f.lines),
        if (f.picks.isNotEmpty)
          QuickPicks(f.picks, (v) {
            change(() {
              put(
                key,
                f.lines > 1
                    ? (on(v) ? (parts()..remove(v)) : [...parts(), v]).join(
                        ', ',
                      )
                    : on(v)
                    ? ''
                    : v,
              );
              picked++;
            });
          }, selected: on),
        if (waiting[f.key] case final hint?)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.auto_fix_high, size: 18),
              label: Text('Podpowiedź: ${hint.value} · ${hint.why}'),
              onPressed: () => take({f.key: hint}),
            ),
          ),
        if (f.help.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(f.help, style: Theme.of(context).textTheme.bodySmall),
          ),
        const SizedBox(height: 14),
      ],
    );
  }

  List<Widget> get actions => [
    if (s.isChecklist && !s.table)
      IconButton(
        tooltip: single ? 'Cała lista' : 'Po jednym pytaniu',
        icon: Icon(single ? Icons.view_list : Icons.view_carousel),
        onPressed: () => setState(() {
          single = !single;
          shown = null;
        }),
      ),
  ];

  Widget get body => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      // arkusz potrzebuje całej szerokości
      constraints: BoxConstraints(
        maxWidth: s.table && s.id != 'earth'
            ? 1600
            : widget.embedded
            ? 980
            : 760,
      ),
      // zwykła kolumna: punkty poza ekranem też zachowują wpisany tekst
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: s.table
              ? [
                  MeasureRows(p, s.id, change: widget.change),
                  const SizedBox(height: 14),
                  ...form(),
                ]
              : s.isChecklist
              ? (single ? [question()] : checklist())
              : form(),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: rateByKey,
    child: widget.embedded
        ? Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    ...actions,
                  ],
                ),
              ),
              Expanded(child: body),
            ],
          )
        : Scaffold(
            appBar: AppBar(
              title: Text(
                s.title,
                maxLines: 2,
                style: const TextStyle(fontSize: 16),
              ),
              actions: actions,
            ),
            body: body,
          ),
  );
}
