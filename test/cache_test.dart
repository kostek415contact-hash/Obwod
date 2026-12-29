import 'package:flutter_test/flutter_test.dart' hide matches;
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/protocols/data/protocol_repo.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('zmiana obiektu nie przecieka do następnego odczytu', () {
    final repo = ProtocolRepo(openDatabase(null));
    repo.save(
      Protocol(
        title: 'Dom',
        circuits: [
          Circuit(name: 'Kuchnia', iso: {'L-N': '500'}),
        ],
      ),
    );
    final first = repo.all().single;
    first.title = 'inny';
    first.circuits.single.iso['L-N'] = '1';
    first.circuits.add(Circuit(name: 'Salon'));
    final again = repo.all().single;
    expect(again.title, 'Dom');
    expect(again.circuits.single.iso, {'L-N': '500'});
  });

  test('lista do czytania odnawia tylko zmieniony protokół', () {
    final repo = ProtocolRepo(openDatabase(null));
    final a = Protocol(title: 'A', createdAt: 2);
    final b = Protocol(title: 'B', createdAt: 1);
    repo
      ..save(a)
      ..save(b);
    final before = repo.peek();
    repo.save(b..title = 'B2');
    final after = repo.peek();
    expect(identical(after[0], before[0]), isTrue);
    expect(after[1].title, 'B2');
    expect(before[1].title, 'B');
    expect(identical(repo.byId(a.id), after[0]), isFalse);
    repo.delete(a.id);
    expect(repo.peek().map((p) => p.title), ['B2']);
    expect(repo.byId(a.id), isNull);
  });

  test('wyszukiwanie bez polskich znaków', () {
    expect(fold('Łódź, ŻÓŁĆ 5'), 'lodz, zolc 5');
    expect(fold('Gniezno'), 'gniezno');
    expect(matches('Józef Wróbel Wągrowiec', 'wrobel wagr'), isTrue);
    expect(matches('Józef Wróbel', 'kowal'), isFalse);
    expect(matches('cokolwiek', ''), isTrue);
  });
}
