/// Układ pomiarów: rozdzielnica → różnicówka → obwody. Różnicówka to osobna
/// pozycja na liście punktów (badanie bez pętli), a obwód wskazuje ją w
/// [Circuit.rcdFrom]. Różnicówka może stać za inną różnicówką.
library;

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

/// Przenosi starsze punkty na nowy układ: badanie RCD dostaje własną pozycję,
/// a połączenia są zapisane wprost. Nie usuwa żadnego odczytu i można to
/// powtarzać. Zwraca, czy coś się zmieniło.
bool prepareRcd(List<Circuit> all) {
  var changed = splitInsulation(all);
  // najpierw punkty z odczytem RCD, żeby puste miały się do czego podpiąć
  for (final read in [true, false]) {
    for (final c in all.toList()) {
      if (!c.testsRcd || c.rcbo || rcdOnly(c) || hasRcdReading(c) != read) {
        continue;
      }
      final behind = [
        for (final o in all)
          if (o.rcdShared && rcdSource(all, o)?.id == c.id) o,
      ];
      bool same(Circuit o) =>
          rcdOnly(o) &&
          o.board == c.board &&
          o.rcdMa == c.rcdMa &&
          o.rcdType == c.rcdType &&
          o.selective == c.selective;
      final existing = read ? null : all.where(same).lastOrNull;
      final Circuit device;
      if (existing != null) {
        device = existing;
        linkRcd(c, device);
      } else {
        var r = splitRcd(c);
        // znak zajęty po wcześniejszym rozdzieleniu
        if (all.any((o) => o.id == r.id)) {
          r = Circuit.fromJson({...r.toJson(), 'id': newId()});
          c.rcdFrom = r.id;
        }
        all.insert(all.indexOf(c) + 1, r);
        device = r;
      }
      for (final o in behind) {
        o.rcdFrom = device.id;
      }
      changed = true;
    }
  }
  for (final c in all) {
    if (!c.rcdShared) continue;
    final source = rcdSource(all, c)?.id;
    if (source != null && source != c.rcdFrom) {
      c.rcdFrom = source;
      changed = true;
    }
  }
  return changed;
}

/// Wiersz drzewa: pozycja i jej głębokość (0 to samo zasilanie).
typedef RcdRow = ({Circuit c, int depth, bool device});

typedef RcdTree = ({List<RcdRow> protected, List<Circuit> open});

/// Drzewo jednej rozdzielnicy ([board]): różnicówki z tym, co za nimi, a
/// osobno obwody bez różnicówki.
RcdTree rcdTree(List<Circuit> all, [String board = '']) {
  final here = [
    for (final c in all)
      if (c.board == board) c,
  ];
  final parent = <String, String>{};
  for (final c in here) {
    final source = rcdOnly(c) || c.testsRcd || c.rcdShared
        ? rcdSource(here, c)
        : null;
    if (source != null) parent[c.id] = source.id;
  }
  final rows = <RcdRow>[];
  final seen = <String>{};
  void visit(Circuit c, int depth) {
    if (!seen.add(c.id)) return;
    rows.add((c: c, depth: depth, device: rcdOnly(c)));
    final children = here.where((o) => parent[o.id] == c.id).toList();
    // najpierw obwody, potem różnicówki niżej
    for (final o in children.where((o) => !rcdOnly(o))) {
      visit(o, depth + 1);
    }
    for (final o in children.where(rcdOnly)) {
      visit(o, depth + 1);
    }
  }

  for (final c in here) {
    if (!parent.containsKey(c.id) && (rcdOnly(c) || c.testsRcd)) visit(c, 0);
  }
  // zapętlone połączenia też muszą być widoczne
  for (final c in here) {
    if (rcdOnly(c)) visit(c, 0);
  }
  return (
    protected: rows,
    open: [
      for (final c in here)
        if (!seen.contains(c.id)) c,
    ],
  );
}

/// Rozdzielnice w protokole, w kolejności pojawienia się.
List<String> boardsOf(List<Circuit> all) {
  final found = {for (final c in all) c.board};
  return found.isEmpty ? [''] : found.toList();
}

String boardName(String board) => board.isEmpty ? 'RG' : board;

/// Czy różnicówka [device] może stać za [above] bez zapętlenia.
bool canFeed(List<Circuit> all, Circuit above, Circuit device) {
  final seen = <String>{device.id};
  for (Circuit? c = above; c != null; c = rcdSource(all, c)) {
    if (!seen.add(c.id)) return false;
  }
  return true;
}

/// Przestawia [c] pod różnicówkę [device]; null: bez różnicówki.
void placeUnder(List<Circuit> all, Circuit c, Circuit? device) {
  if (device != null && device.id == c.id) return;
  if (rcdOnly(c) || c.testsRcd) {
    // ma własne badanie, więc zmienia się tylko to, co jest nad nim
    if (device == null) {
      c.rcdFrom = '';
    } else if (canFeed(all, device, c)) {
      c.rcdFrom = device.id;
    }
  } else if (device == null) {
    unlinkRcd(c);
  } else {
    linkRcd(c, device);
  }
  if (device != null) c.board = device.board;
}

/// Przenosi [c] do innej rozdzielnicy, a z różnicówką wszystko, co za nią.
void moveToBoard(List<Circuit> all, Circuit c, String board) {
  if (c.board == board) return;
  final moved = <String>{c.id};
  for (var more = true; more;) {
    more = false;
    for (final o in all) {
      if (!moved.contains(o.id) && moved.contains(o.rcdFrom)) {
        moved.add(o.id);
        more = true;
      }
    }
  }
  // różnicówka nad przenoszoną pozycją zostaje w starej rozdzielnicy
  placeUnder(all, c, null);
  for (final o in all) {
    if (moved.contains(o.id)) o.board = board;
  }
}

/// „RCD2” przy obwodzie za nią, pusty, gdy nie ma.
String rcdMark(List<Circuit> all, Circuit c) {
  if (!c.hasRcd && !c.testsRcd) return '';
  final source = rcdSource(all, c);
  final numbers = rcdNumbers(all);
  return source == null ? '' : 'RCD${numbers[source.id]}';
}
