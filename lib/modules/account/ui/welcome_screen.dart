import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/sync/ui/login_form.dart';

/// Pierwsze uruchomienie: logowanie albo praca bez serwera.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen(this.app, {super.key, required this.onDone});
  final AppData app;
  final VoidCallback onDone;

  void done() {
    app.settings.set('welcomed', '1');
    onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Narrow(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Obwód',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                ),
                const Text('pierwsze uruchomienie · zaloguj się'),
                const SizedBox(height: 8),
                LoginForm(app, onDone: done),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: done,
                  child: const Text('Pracuj bez serwera'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
