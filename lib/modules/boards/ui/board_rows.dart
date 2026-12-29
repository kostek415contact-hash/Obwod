part of 'board_screen.dart';

extension _Rows on _BoardScreenState {
  /// Jeden rząd jako drzewo: aparaty wcięte pod swoim RCD z tego rzędu.
  List<Widget> tree(int row, Map<String, String> marks) {
    final devices = board.row(row);
    final here = {for (final d in devices) d.id};
    final out = <Widget>[];
    final seen = <String>{};
    void add(Device d, int depth) {
      if (!seen.add(d.id)) return;
      final card = tile(d, marks[d.id]!, marks, nested: depth > 0);
      out.add(
        depth == 0
            ? card
            : Padding(
                padding: EdgeInsets.only(left: 20.0 * depth),
                child: Container(
                  padding: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        width: 2,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                  child: card,
                ),
              ),
      );
      for (final c in devices.where((c) => c.rcdId == d.id)) {
        add(c, depth + 1);
      }
    }

    for (final d in devices) {
      if (!here.contains(d.rcdId)) add(d, 0);
    }
    return out;
  }

  Widget tile(
    Device d,
    String mark,
    Map<String, String> marks, {
    bool nested = false,
  }) {
    final behind = board.byId(d.rcdId);
    return Card(
      child: ListTile(
        onTap: () => edit(d),
        leading: Container(
          width: 48,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF17191C),
            border: Border.all(color: const Color(0xFF6B737C)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                mark,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        title: Text(d.name.isEmpty ? deviceKinds[d.kind] ?? 'Aparat' : d.name),
        subtitle: Text(
          [
            d.spec,
            // RCD z innego rzędu nie widać po wcięciu
            if (!nested && behind != null) 'za ${marks[behind.id]}',
            d.product,
            if (d.pen) 'PEN',
            if (d.rcdOnPen) 'UWAGA: RCD przed PEN',
            if (d.note.isNotEmpty) d.note,
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'up') change(() => board.move(d, -1));
            if (v == 'down') change(() => board.move(d, 1));
            if (v == 'delete' &&
                await confirm(context, 'Usunąć $mark?') &&
                mounted) {
              change(() => board.remove(d));
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'up', child: Text('Przesuń w lewo (wyżej)')),
            PopupMenuItem(
              value: 'down',
              child: Text('Przesuń w prawo (niżej)'),
            ),
            PopupMenuItem(value: 'delete', child: Text('Usuń')),
          ],
        ),
      ),
    );
  }

  Future<void> menu(Device d, String mark, String v) async {
    if (v == 'up') change(() => board.move(d, -1));
    if (v == 'down') change(() => board.move(d, 1));
    if (v == 'delete' && await confirm(context, 'Usunąć $mark?') && mounted) {
      change(() => board.remove(d));
    }
  }

  Widget badge(String mark) => Container(
    width: 48,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF17191C),
      border: Border.all(color: const Color(0xFF6B737C)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: FittedBox(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          mark,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );

  List<PopupMenuEntry<String>> get actions => const [
    PopupMenuItem(value: 'up', child: Text('Przesuń w lewo (wyżej)')),
    PopupMenuItem(value: 'down', child: Text('Przesuń w prawo (niżej)')),
    PopupMenuItem(value: 'delete', child: Text('Usuń')),
  ];

  String details(Device d, Map<String, String> marks, bool nested) {
    final behind = board.byId(d.rcdId);
    return [
      d.spec,
      // RCD z innego rzędu nie widać po wcięciu
      if (!nested && behind != null) 'za ${marks[behind.id]}',
      d.product,
      if (d.pen) 'PEN',
      if (d.rcdOnPen) 'UWAGA: RCD przed PEN',
      if (d.note.isNotEmpty) d.note,
    ].where((s) => s.isNotEmpty).join(' · ');
  }

  /// Aparat jako moduł na szynie.
  Widget module(Device d, Map<String, String> marks, bool nested) => SizedBox(
    width: 160,
    height: 170,
    child: Card(
      child: InkWell(
        onTap: () => edit(d),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  badge(marks[d.id]!),
                  const Spacer(),
                  PopupMenuButton<String>(
                    onSelected: (v) => menu(d, marks[d.id]!, v),
                    itemBuilder: (_) => actions,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                d.name.isEmpty ? deviceKinds[d.kind] ?? 'Aparat' : d.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Expanded(
                child: Text(
                  details(d, marks, nested),
                  overflow: TextOverflow.fade,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Rząd jak na szynie; obwody za RCD stoją z nim w jednej ramce.
  Widget rail(int row, Map<String, String> marks) {
    final devices = board.row(row);
    final here = {for (final d in devices) d.id};
    final seen = <String>{};
    List<Widget> group(Device d, bool nested) => [
      if (seen.add(d.id)) ...[
        module(d, marks, nested),
        for (final c in devices.where((c) => c.rcdId == d.id))
          ...group(c, true),
      ],
    ];
    return Section(
      'Rząd ${row + 1}',
      action: row > 0 && row == board.rows - 1 && devices.isEmpty
          ? TextButton(
              onPressed: () => change(() => board.rows--),
              child: const Text('Usuń pusty rząd'),
            )
          : null,
      [
        Wrap(
          spacing: 4,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final d in devices)
              if (!here.contains(d.rcdId))
                if (devices.any((c) => c.rcdId == d.id))
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        width: 2,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Wrap(spacing: 4, children: group(d, false)),
                    ),
                  )
                else
                  ...group(d, false),
            OutlinedButton.icon(
              onPressed: () => edit(board.next(row), isNew: true),
              icon: const Icon(Icons.add),
              label: const Text('Dodaj aparat'),
            ),
          ],
        ),
      ],
    );
  }
}
