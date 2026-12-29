import 'package:obwod/modules/sync/data/crdt/change_log.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';

/// Ten sam rekord poprawiony na dwóch urządzeniach i złożony jak przy
/// synchronizacji.
Doc together(String kind, Doc base, Doc first, Doc second) {
  final one = ChangeLog(HlcClock('a'), author: 'a@test.pl');
  final two = ChangeLog(HlcClock('b'), author: 'b@test.pl')
    ..add(one.record(kind, 'r', base));
  one.record(kind, 'r', first);
  one.add(two.record(kind, 'r', second));
  return one.doc(kind, 'r')!;
}
