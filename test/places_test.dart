import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/places.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('przeniesienie pomieszczenia zabiera punkty i puste miejsca', () {
    final p = Protocol()
      ..circuits.add(Circuit(name: 'a', floor: 'Parter', room: 'Salon'))
      ..circuits.add(Circuit(name: 'b', floor: 'Parter', room: 'Kuchnia'));
    savePlace(p, (building: '', floor: 'Parter', room: 'Spiżarnia'));
    savePlace(p, (building: '', floor: '1 piętro', room: null));

    movePlace(
      p,
      (building: '', floor: 'Parter', room: 'Salon'),
      (building: '', floor: '1 piętro', room: null),
    );
    expect(p.circuits.first.floor, '1 piętro');
    expect(p.circuits.first.room, 'Salon');
    expect(p.circuits.last.floor, 'Parter');

    movePlace(
      p,
      (building: '', floor: 'Parter', room: null),
      (building: 'Dom', floor: null, room: null),
    );
    expect(p.circuits.last.building, 'Dom');
    expect(savedPlaces(p).any((x) => x.room == 'Spiżarnia'), isTrue);
    expect(savedPlaces(p).first.building, 'Dom');

    removePlace(p, (building: 'Dom', floor: 'Parter', room: 'Spiżarnia'));
    expect(savedPlaces(p).any((x) => x.room == 'Spiżarnia'), isFalse);
  });
}
