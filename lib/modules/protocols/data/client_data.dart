import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Dane klienta, które protokół może mieć inne niż kartoteka.
enum ClientField {
  name,
  phone,
  email,
  address,
  zip,
  city;

  String of(Client c) => switch (this) {
    name => c.name,
    phone => c.phone,
    email => c.email,
    address => c.address,
    zip => c.zip,
    city => c.city,
  };

  void set(Client c, String v) {
    switch (this) {
      case name:
        c.name = v;
      case phone:
        c.phone = v;
      case email:
        c.email = v;
      case address:
        c.address = v;
      case zip:
        c.zip = v;
      case city:
        c.city = v;
    }
  }

  String get key => 'client.${this.name}';
}

/// Wartość w tym protokole: własna, a gdy jej nie ma, z karty klienta.
String clientValue(Protocol p, Client card, ClientField f) =>
    p.forms[f.key] ?? f.of(card);

/// Zapisuje w protokole tylko to, co różni się od karty.
void setClientValue(Protocol p, Client card, ClientField f, String v) {
  if (v == f.of(card)) {
    p.forms.remove(f.key);
  } else {
    p.forms[f.key] = v;
  }
}

bool differsFromCard(Protocol p, Client card) =>
    ClientField.values.any((f) => p.forms.containsKey(f.key));

void useCard(Protocol p) =>
    p.forms.removeWhere((k, _) => k.startsWith('client.'));

/// Klient tak, jak ma wyglądać w protokole i na wydruku.
Client? protocolClient(Protocol p, Client? card) {
  if (card == null) return null;
  final shown = Client(id: card.id, company: card.company, notes: card.notes);
  for (final f in ClientField.values) {
    f.set(shown, clientValue(p, card, f));
  }
  return shown;
}

/// „Zapisz w karcie klienta”: protokół przestaje mieć własne dane.
void saveToCard(Protocol p, Client card) {
  for (final f in ClientField.values) {
    f.set(card, clientValue(p, card, f));
  }
  useCard(p);
}
