/// <reference path="../pb_data/types.d.ts" />
// Rozdzielnice klientów (kind = board).
migrate((app) => {
  const logged = '@request.auth.collectionName = "users"';
  const owner = '@request.auth.role = "owner"';
  const worker = '@request.auth.role = "worker"';
  const prices = '@request.auth.can_prices = true';

  const records = app.findCollectionByNameOrId("records");
  const create = `(@request.body.kind = "client" || @request.body.kind = "quote" || @request.body.kind = "photo" || @request.body.kind = "protocol" || @request.body.kind = "shopping" || @request.body.kind = "visit" || @request.body.kind = "board" || (@request.body.kind = "item" && ${prices}))`;
  const update = `(kind = "client" || kind = "quote" || kind = "photo" || kind = "protocol" || kind = "visit" || kind = "board" || (kind = "item" && ${prices}))`;
  const keep = '(@request.auth.can_delete = true || (deleted = false && @request.body.deleted = false))';
  records.createRule = `${logged} && @request.body.rev = 1 && (${owner} || (${worker} && ${create} && @request.body.deleted = false))`;
  records.updateRule = `${logged} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false && (${owner} || (${worker} && (kind = "shopping" || (${update} && ${keep}))))`;
  app.save(records);
}, (app) => {});
