part of 'protocol_editor.dart';

extension _Points on _ProtocolEditorState {
  Future<void> add([String? floor, String? room]) async {
    final one = await quickAdd(
      context,
      p,
      change,
      level: floor ?? p.circuits.lastOrNull?.level ?? '',
      room: room ?? '',
    );
    if (one && mounted) addOne(floor, room);
  }

  /// Nowy punkt dziedziczy zabezpieczenia ostatniego w tym miejscu.
  void addOne([String? floor, String? room]) {
    final here = p.circuits.where(
      (c) => floor == null || (c.level == floor && c.room == room),
    );
    final last = here.lastOrNull ?? p.circuits.lastOrNull;
    final c =
        last?.blankCopy(
          name: here.isEmpty ? '' : followingName(p.circuits, last.name),
        ) ??
        Circuit(amps: 16);
    // w nowym miejscu to zwykle inny obwód
    if (here.isEmpty) {
      c
        ..isoShared = false
        ..symbol = nextSymbol(p.circuits);
    }
    if (floor != null) {
      c.level = floor;
      c.room = room ?? '';
    }
    edit(c, added: true);
  }

  Future<void> series(String floor, String room) async {
    final added = await askSeries(
      context,
      p,
      floor: floor,
      room: room,
      own: ownProtections([...widget.app.protocols.peek(), p]),
      others: [
        ('Jeden punkt', () => add(floor, room)),
        ('Z jednego zdania', fromText),
        ('Ze starego protokołu', oldPoints),
        (
          'Z rozdzielnicy',
          () => importFromBoard(context, widget.app, p, change),
        ),
        if (Platform.isLinux)
          ('Miernik USB', () => importFromUsb(context, p, change)),
        if (Platform.isLinux)
          ('Surowe dane miernika', () => saveMeterDump(context)),
        ('Z MPI-520', () => importFromMeter(context, widget.app, p, change)),
        ('Z Sonel PE6', () => importFromPe6(context, widget.app, p, change)),
      ],
    );
    if (added != null && mounted) change(() => p.circuits.addAll(added));
  }

  Future<void> fromText() async {
    final groups = await Navigator.push<List<PointGroup>>(
      context,
      MaterialPageRoute(builder: (_) => DescribeScreen(widget.app)),
    );
    if (groups != null && mounted) {
      change(() => p.circuits.addAll(buildPoints(groups, p)));
    }
  }

  Future<void> saveSet() async {
    final v = await askFields(context, 'Zestaw punktów bez odczytów', {
      'Nazwa zestawu': p.title,
    }, validate: (v) => v[0].trim().isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    savePointSet(widget.app, v[0].trim(), p);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Zapisano zestaw „${v[0].trim()}”.')),
    );
  }

  Future<void> oldPoints() async {
    final added = await Navigator.push<List<Circuit>>(
      context,
      MaterialPageRoute(builder: (_) => OldPointsScreen(widget.app, p)),
    );
    if (added != null && mounted) change(() => p.circuits.addAll(added));
  }

  /// Zalecenia z usterek; dopisują się po sprawdzeniu i tylko raz.
  Future<void> advise() async {
    final lines = [
      for (final line in advice(p))
        if (!p.notes.contains(line)) line,
    ];
    if (lines.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Nie ma nowych zaleceń.')));
      return;
    }
    final v = await askFields(context, 'Zalecenia: sprawdź i popraw', {
      'Dopisze się do uwag do orzeczenia': lines.join('\n'),
    }, lines: 10);
    if (v == null || !mounted || v[0].isEmpty) return;
    change(() {
      p.notes = p.notes.isEmpty ? v[0] : '${p.notes}\n${v[0]}';
      notesFilled++;
    });
  }

  Future<void> removePoint(Circuit c) async {
    final name = c.name.isEmpty ? 'ten punkt' : c.name;
    if (await confirm(context, 'Usunąć $name?') && mounted) {
      change(() {
        handOver(p.circuits, c);
        p.circuits.remove(c);
      });
    }
  }

  Future<void> fix(Gap g) async {
    if (g.circuit case final point?) {
      await edit(point);
    } else {
      tabs.animateTo(stepOf(g));
    }
  }
}
