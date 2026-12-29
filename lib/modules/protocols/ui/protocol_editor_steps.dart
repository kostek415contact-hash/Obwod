part of 'protocol_editor.dart';

extension _Steps on _ProtocolEditorState {
  Widget helpMenu() => PopupMenuButton<VoidCallback>(
    tooltip: 'Pomoc i narzędzia',
    icon: const Icon(Icons.menu_book_outlined),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: () => InstructionsScreen.show(context, widget.app),
        child: const Text('Instrukcje pomiarów'),
      ),
      PopupMenuItem(
        value: () => showStepHelp(context, tabs.index),
        child: const Text('Jak wypełnić ten krok'),
      ),
      PopupMenuItem(
        value: () => showShortcuts(context),
        child: const Text('Skróty klawiszowe'),
      ),
      PopupMenuItem(value: search, child: const Text('Szukaj punktu')),
      PopupMenuItem(
        value: undo,
        enabled: undoSteps.isNotEmpty,
        child: const Text('Cofnij zmianę'),
      ),
    ],
  );

  Widget field(
    String label,
    String value,
    ValueChanged<String> set, {
    int lines = 1,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
      key: key,
      initialValue: value,
      minLines: 1,
      maxLines: lines,
      keyboardType: label.startsWith('Data') || label.endsWith('(dd.mm.rrrr)')
          ? TextInputType.datetime
          : null,
      // nazwiska i adres od wielkich liter
      textCapitalization: label.startsWith('Adres')
          ? TextCapitalization.words
          : label.startsWith('Numer')
          ? TextCapitalization.characters
          : TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) {
        set(v.trim());
        widget.app.protocols.save(p);
      },
    ),
  );

  Widget extra(String label, String key) =>
      field(label, p.text(key), (v) => p.extra[key] = v, lines: 4);

  /// Kto i czym mierzył w tym protokole.
  String who() {
    final lines = [
      if (p.inspector.isNotEmpty) 'Mierzył: ${p.inspector}',
      if (p.supervisor.isNotEmpty) 'Sprawdził: ${p.supervisor}',
      if (p.meter.isNotEmpty || p.text('meterSerial').isNotEmpty)
        [p.meter, p.text('meterSerial')].where((s) => s.isNotEmpty).join(', '),
    ];
    return lines.isEmpty
        ? 'Uzupełnij w „Danych do protokołów”'
        : lines.join('\n');
  }

  Widget measurements() => Measurements(
    widget.app,
    p,
    onQuick: quick,
    onDescribe: fromText,
    saveSet: saveSet,
    onPictures: () => tabs.animateTo(4),
    onData: () => tabs.animateTo(0),
    change: change,
    typed: typed,
    onEdit: edit,
    onSeries: series,
    onAdd: add,
    onDuplicate: duplicate,
    onRemove: removePoint,
    imports: [
      (Icons.history, 'Ze starego protokołu', oldPoints),
      (
        Icons.electrical_services,
        'Z rozdzielnicy',
        () => importFromBoard(context, widget.app, p, change),
      ),
      if (Platform.isLinux)
        (
          Icons.usb,
          'Prosto z miernika (USB)',
          () => importFromUsb(context, p, change),
        ),
      (
        Icons.upload_file_outlined,
        'Z MPI-520 (.val6)',
        () => importFromMeter(context, widget.app, p, change),
      ),
      (
        Icons.description_outlined,
        'Z Sonel PE6 (.pe6)',
        () => importFromPe6(context, widget.app, p, change),
      ),
    ],
  );

  List<Widget> objectFields() => [
    ClientSection(widget.app, p, onChoose: chooseClient, change: change),
    field('Numer protokołu', p.number, (v) => p.number = v),
    field('Nazwa', p.title, (v) => p.title = v),
    field('Adres obiektu', p.place, (v) => p.place = v),
    const Padding(
      padding: EdgeInsets.only(top: 4),
      child: Text('Puste: obiekt pod adresem klienta.'),
    ),
  ];

  List<Widget> performerFields() => [
    const SizedBox(height: 10),
    Card(
      child: ListTile(
        leading: const Icon(Icons.badge_outlined),
        title: const Text('Wykonawcy, przyrząd i normy'),
        subtitle: Text(who()),
        trailing: const Icon(Icons.chevron_right),
        onTap: protocolData,
      ),
    ),
    for (final (role, label) in const [
      ('inspector', 'Pomiary wykonał'),
      ('supervisor', 'Sprawdził'),
    ])
      if (people(widget.app, role) case final list when list.length > 1) ...[
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(label),
            for (final person in list)
              ChoiceChip(
                label: Text(person.name),
                selected:
                    (role == 'inspector' ? p.inspector : p.supervisor) ==
                    person.name,
                onSelected: (_) => change(() => usePerson(p, role, person)),
              ),
          ],
        ),
      ],
    if (meters(widget.app).length > 1) ...[
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Miernik'),
          for (final m in meters(widget.app))
            ChoiceChip(
              label: Text(m.name),
              selected: p.text('meterSerial') == m.serial,
              onSelected: (_) => change(() => useMeter(p, m)),
            ),
        ],
      ),
    ],
  ];

  List<Widget> testFields() => [
    field(
      'Pogoda',
      p.conditions,
      (v) => p.conditions = v,
      key: ValueKey('weather$weatherPicked'),
    ),
    QuickPicks(
      const ['słonecznie, sucho', 'pochmurno', 'deszcz', 'mróz'],
      (v) => change(() {
        p.conditions = v;
        weatherPicked++;
      }),
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      children: [
        for (final k in testKinds)
          ChoiceChip(
            label: Text('badanie $k'),
            selected: p.testKind == k,
            onSelected: (_) => change(() => p.testKind = k),
          ),
      ],
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Instalacja'),
        for (final k in installations)
          ChoiceChip(
            label: Text(k),
            selected: p.installation == k,
            onSelected: (_) => change(() => p.installation = k),
          ),
      ],
    ),
  ];

  Widget strictSwitch() => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Poprawka 2/3 dla pętli zwarcia'),
    subtitle: const Text('Surowsza ocena: przewody nagrzewają się'),
    value: p.strict,
    onChanged: (v) => change(() => p.strict = v),
  );

  Widget data() => MediaQuery.sizeOf(context).width >= railFrom
      ? TwoColumns(
          [
            Section('Obiekt', [...objectFields(), ...testFields()]),
          ],
          [
            Section('Wykonawcy i przyrząd', [
              ...performerFields(),
              strictSwitch(),
            ]),
            SupplySection(
              p,
              older: widget.app.protocols.peek(),
              change: change,
            ),
          ],
        )
      : Narrow(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            children: [
              ...objectFields(),
              ...performerFields(),
              ...testFields(),
              strictSwitch(),
            ],
          ),
        );

  Widget summary() => SummaryStep(
    p,
    onFix: fix,
    onStep: tabs.animateTo,
    onPdf: pdf,
    children: [
      field(
        'Data następnego badania (dd.mm.rrrr)',
        p.nextDate,
        (v) => p.nextDate = v,
        key: ValueKey(nextDatePicked),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final (label, years) in [('za rok', 1), ('za 5 lat', 5)])
            ActionChip(
              label: Text(label),
              onPressed: () => change(() {
                final d = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
                p.nextDate = formatDay(
                  DateTime(
                    d.year + years,
                    d.month,
                    d.day,
                  ).millisecondsSinceEpoch,
                );
                nextDatePicked++;
              }),
            ),
        ],
      ),
      field(
        'Uwagi do orzeczenia',
        p.notes,
        (v) => p.notes = v,
        lines: 6,
        key: ValueKey('notes$notesFilled'),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: advise,
          icon: const Icon(Icons.edit_note),
          label: const Text('Dopisz zalecenia z usterek'),
        ),
      ),
      ...ready('Dopisek do orzeczenia', 'verdictNote', const [
        'Usterki należy usunąć i powtórzyć pomiary.',
        'Sprawdzać przyciskiem TEST wyłączniki różnicowoprądowe.',
        'Zaleca się modernizację instalacji z przewodem PEN.',
      ]),
      extra('Opis prac instalacyjnych', 'works'),
      ...ready('Ograniczenia przy pomiarach', 'limitations', const [
        'Brak dostępu do części pomieszczeń.',
        'Nie odłączano urządzeń wrażliwych.',
      ]),
      extra('Niezgodności z normami', 'deviations'),
      const Divider(),
      SignatureTile(
        p,
        onSign: sign,
        onRemove: () => change(() => p.signature = ''),
      ),
    ],
  );
}
