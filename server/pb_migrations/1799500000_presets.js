/// <reference path="../pb_data/types.d.ts" />
// Zestawy punktów i mierniki (kind = preset): właściciel i pracownik.
migrate((app) => {
  const logged = '@request.auth.collectionName = "users"';
  const owner = '@request.auth.role = "owner"';
  const worker = '@request.auth.role = "worker"';
  const prices = '@request.auth.can_prices = true';
  const mine = 'data.worker = @request.auth.email';
  const sent = '@request.body.data';
  const draft = `${sent}.draft = 1 && ${sent}.discount_percent = 0 && ${sent}.discount_amount = 0`;

  const records = app.findCollectionByNameOrId("records");
  const see = `${logged} && (kind != "payment" || ${owner}) && (kind != "job" || @request.auth.role != "worker" || ${mine})`;
  records.listRule = see;
  records.viewRule = see;

  const create = `(@request.body.kind = "client" || (@request.body.kind = "quote" && ${draft}) || @request.body.kind = "photo" || @request.body.kind = "protocol" || @request.body.kind = "shopping" || @request.body.kind = "visit" || @request.body.kind = "board" || @request.body.kind = "stock" || @request.body.kind = "preset" || (@request.body.kind = "item" && ${prices}))`;
  const update = `(kind = "client" || (kind = "quote" && data.draft = 1 && ${draft}) || kind = "photo" || kind = "protocol" || kind = "visit" || kind = "board" || kind = "stock" || kind = "preset" || (kind = "item" && ${prices}))`;
  const keep = '(@request.auth.can_delete = true || (deleted = false && @request.body.deleted = false))';
  const job = `(kind = "job" && ${mine} && ${sent}.worker = @request.auth.email && deleted = false && @request.body.deleted = false)`;
  records.createRule = `${logged} && @request.body.rev = 1 && (${owner} || (${worker} && ${create} && @request.body.deleted = false))`;
  records.updateRule = `${logged} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false && (${owner} || (${worker} && (kind = "shopping" || ${job} || (${update} && ${keep}))))`;
  app.save(records);
}, (app) => {});
