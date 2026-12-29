part of 'client_screen.dart';

/// Zakupy, rezerwacje i materiały wydane klientowi.
extension _Materials on _ClientScreenState {
  List<Widget> materialTab() {
    final app = widget.app;
    final toBuy = app.shopping
        .all()
        .where((i) => i.clientId == client.id && !i.done)
        .length;
    final stock = app.stock.all().where((m) => m.clientId == client.id);
    // historia zakupów pogrupowana po dniach, od najnowszych
    final history = <String, List<ShopItem>>{};
    for (final i in app.shopping.history(client.id)) {
      final day = i.doneAt == null ? 'bez daty' : formatDay(i.doneAt!);
      history.putIfAbsent(day, () => []).add(i);
    }
    return <Widget>[
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.shopping_cart_outlined),
        label: Text(toBuy > 0 ? 'Zakupy ($toBuy)' : 'Zakupy'),
        onPressed: () => open(ShoppingScreen(app, client: client.id)),
      ),
      Reservations(app, clientId: client.id, onChanged: refresh),
      if (stock.isNotEmpty) header('Z magazynu'),
      for (final m in stock)
        ListTile(
          dense: true,
          title: Text(m.name),
          subtitle: Text('${m.kind.label} · ${formatDay(m.day)}'),
          trailing: Text('${formatQty(m.qty)} ${m.unit}'),
        ),
      header('Kupione materiały'),
      if (history.isEmpty) empty('Jeszcze nic nie odhaczono.'),
      for (final day in history.entries)
        ExpansionTile(
          title: Text(day.key),
          subtitle: Text('Pozycji: ${day.value.length}'),
          children: [
            for (final i in day.value)
              ListTile(
                dense: true,
                title: Text(i.name),
                trailing: Text('${formatQty(i.qty)} ${i.unit}'),
              ),
          ],
        ),
    ];
  }
}
