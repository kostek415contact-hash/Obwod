/// <reference path="../pb_data/types.d.ts" />
// Zarządzanie pracownikami z programu i dodatkowe uprawnienia pracownika.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.add(new BoolField({ name: "can_prices" }));
  users.fields.add(new BoolField({ name: "can_delete" }));
  const owner = '@request.auth.role = "owner"';
  // własnego konta właściciel nie zmieni ani nie usunie: nie zablokuje się przypadkiem
  const other = `${owner} && id != @request.auth.id`;
  users.listRule = `id = @request.auth.id || ${owner}`;
  users.viewRule = `id = @request.auth.id || ${owner}`;
  users.createRule = owner;
  users.updateRule = other;
  users.deleteRule = other;
  users.manageRule = other;
  app.save(users);

  const records = app.findCollectionByNameOrId("records");
  const logged = '@request.auth.collectionName = "users"';
  const worker = '@request.auth.role = "worker"';
  const prices = '@request.auth.can_prices = true';
  const create = `(@request.body.kind = "client" || @request.body.kind = "quote" || (@request.body.kind = "item" && ${prices}))`;
  const update = `(kind = "client" || kind = "quote" || (kind = "item" && ${prices}))`;
  const keep = '(@request.auth.can_delete = true || (deleted = false && @request.body.deleted = false))';
  records.createRule = `${logged} && @request.body.rev = 1 && (${owner} || (${worker} && ${create} && @request.body.deleted = false))`;
  records.updateRule = `${logged} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false && (${owner} || (${worker} && ${update} && ${keep}))`;
  app.save(records);
}, (app) => {});
