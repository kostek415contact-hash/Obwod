import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/ai/data/ollama.dart';

/// Gdzie działa model i który.
class AiSettings extends StatefulWidget {
  const AiSettings(this.app, {super.key});
  final AppData app;

  @override
  State<AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends State<AiSettings> {
  late final server = TextEditingController(
    text: widget.app.settings.get('aiServer'),
  );
  late final model = TextEditingController(
    text: widget.app.settings.get('aiModel'),
  );
  List<String> models = [];
  String status = '';
  bool busy = false;

  @override
  void dispose() {
    server.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> check() async {
    setState(() {
      busy = true;
      status = '';
    });
    try {
      final address = Ollama.normalize(
        server.text.trim().isEmpty ? Ollama.defaultServer : server.text,
      );
      final found = await Ollama(address, '').models();
      if (!mounted) return;
      var chosen = model.text.trim();
      if (chosen.isEmpty) {
        chosen = found.contains(Ollama.defaultModel) || found.isEmpty
            ? Ollama.defaultModel
            : found.first;
      }
      server.text = address;
      model.text = chosen;
      widget.app.settings.set('aiServer', address);
      widget.app.settings.set('aiModel', chosen);
      models = found;
      status = found.contains(chosen)
          ? 'Połączono. Model $chosen jest gotowy.'
          : 'Połączono, ale brak modelu $chosen. Na komputerze wpisz: '
                'ollama pull $chosen';
    } on FormatException catch (e) {
      status = e.message;
    } on AiException catch (e) {
      status = e.message;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: server,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          labelText: 'Adres komputera z Ollamą',
          hintText: '192.168.1.10:11434 (na tym komputerze: puste)',
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: model,
        decoration: const InputDecoration(
          labelText: 'Model',
          hintText: Ollama.defaultModel,
        ),
        onChanged: (v) => widget.app.settings.set('aiModel', v.trim()),
      ),
      if (models.isNotEmpty)
        Wrap(
          spacing: 6,
          children: [
            for (final m in models)
              ChoiceChip(
                label: Text(m),
                selected: model.text == m,
                onSelected: (_) => setState(() {
                  model.text = m;
                  widget.app.settings.set('aiModel', m);
                }),
              ),
          ],
        ),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: busy ? null : check,
        child: Text(busy ? 'Sprawdzam…' : 'Połącz i zapisz'),
      ),
      if (status.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(status)),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Zdjęcia i opisy idą tylko na Twój komputer. Do zdjęć potrzebny jest '
          'model z obsługą obrazu. Instrukcja: docs/AI.md.',
        ),
      ),
    ],
  );
}
