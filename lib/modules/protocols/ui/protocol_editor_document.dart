part of 'protocol_editor.dart';

extension _Document on _ProtocolEditorState {
  Future<void> search() async {
    final found = await findPoint(context, p);
    if (found == null || !mounted) return;
    tabs.animateTo(2);
    await edit(found);
  }

  /// Stałe dane ustawia się w jednym miejscu; do istniejącego protokołu
  /// przepisują się dopiero po potwierdzeniu.
  Future<void> protocolData() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ProtocolDataScreen(widget.app)),
    );
    if (!mounted || !differsFromData(widget.app, p)) return;
    if (await confirm(context, 'Przepisać te dane do tego protokołu?') &&
        mounted) {
      change(() => applyProtocolData(widget.app, p));
    }
    if (mounted) update(() {});
  }

  /// Lista braków przed wydrukiem; true, gdy można tworzyć PDF.
  Future<bool> checked() async {
    final missing = gaps(p);
    if (missing.isEmpty) return true;
    final choice = await showDialog<Object>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Do uzupełnienia: ${missing.length}'),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final g in missing)
                ListTile(
                  dense: true,
                  title: Text(g.text),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(context, g),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wróć'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Utwórz mimo to'),
          ),
        ],
      ),
    );
    if (choice == true) return true;
    if (choice is Gap && mounted) {
      final point = choice.circuit;
      if (point != null) {
        await edit(point);
      } else {
        tabs.animateTo(stepOf(choice));
      }
    }
    return false;
  }

  Future<void> pdf() async {
    // zablokowanego nie zapisujemy i nie wchodzimy z listy braków w punkty
    if (!isLocked(widget.app, p)) {
      widget.app.protocols.save(p);
      if (!await checked() || !mounted) return;
    }
    final short = await askPdfKind(context);
    if (short == null || !mounted) return;
    final bytes = await withProgress(context, 'Tworzę PDF…', (report) async {
      final files = ProtocolFiles(widget.app.directory, widget.app.settings);
      final job = protocolPdfJob(
        protocol: p,
        client: protocolClient(p, widget.app.clients.byId(p.clientId)),
        settings: {
          for (final k in documentSettings) k: widget.app.settings.get(k),
        },
        logo: await files.logoBytes(),
        attachments: [
          // skany tylko tych osób i miernika, które są w protokole
          ...await expandPdfs(
            await files.read(
              persons: {
                for (final MapEntry(key: role, value: letter)
                    in roleLetters.entries)
                  if (isOwnChoice(widget.app, p, role))
                    letter: personScan(
                      role,
                      role == 'inspector' ? p.inspector : p.supervisor,
                    ),
                if (isOwnChoice(widget.app, p, 'meter'))
                  'W': meterScanId(p.text('meterSerial')),
              },
            ),
          ),
          ...await ownAttachments(),
        ],
        pictures: await pictures(),
        regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
        bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
        short: short,
      );
      return inBackground(job, report);
    });
    if (bytes == null) return;
    if (!mounted) return;
    final d = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
    await showPdf(
      context,
      'protokol-${d.year}-${d.month}-${d.day}-${p.id.substring(0, 4)}'
      '${short ? '-skrocony' : ''}.pdf',
      bytes,
    );
  }

  Future<void> sign() async {
    final result = await Navigator.push<Signature>(
      context,
      MaterialPageRoute(
        builder: (_) => SignatureScreen(
          name:
              protocolClient(p, widget.app.clients.byId(p.clientId))?.name ??
              '',
          print: p.fingerprint,
          administrator: [
            widget.app.settings.get('company'),
            widget.app.settings.get('address'),
          ].where((s) => s.isNotEmpty).join(', '),
          statement:
              'Potwierdzam odbiór protokołu'
              '${p.number.isEmpty ? '' : ' nr ${p.number}'}'
              ' (obwodów: ${p.circuits.length}).',
        ),
      ),
    );
    if (result != null && mounted) change(() => p.signature = result.encode());
  }

  Future<void> chooseClient() async {
    final choice = await pickClient(
      context,
      widget.app,
      allowNone: p.clientId != null,
    );
    if (choice != null && mounted) {
      change(() {
        // dane poprzedniego klienta nie mogą przejść na nowego
        if (choice.client?.id != p.clientId) useCard(p);
        p.clientId = choice.client?.id;
      });
      // zdjęcia idą za protokołem do galerii nowego klienta
      for (final ph in protocolPhotos(widget.app, p)) {
        widget.app.photos.save(ph..clientId = p.clientId ?? '');
      }
    }
  }

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć ten protokół?') || !mounted) return;
    widget.app.protocols.delete(p.id);
    Navigator.pop(context);
  }
}
