import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/users/ui/perm_picker.dart';

void main() {
  testWidgets('wybór poziomu na wąskim ekranie', (t) async {
    t.view.physicalSize = const Size(360, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var perms = <String>{};
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) => ListView(
              children: [
                PermPicker(perms, onChanged: (v) => set(() => perms = v)),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('job-edit')));
    await t.pumpAndSettle();
    expect(perms, {'job.view', 'job.edit', 'client.view'});
    expect(find.textContaining('przydziela'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
