/// <reference path="../pb_data/types.d.ts" />
// Wpłaty od klientów (kind = payment) widzi i zapisuje tylko właściciel.
migrate((app) => {
  const records = app.findCollectionByNameOrId("records");
  const rule = '@request.auth.collectionName = "users" && (kind != "payment" || @request.auth.role = "owner")';
  records.listRule = rule;
  records.viewRule = rule;
  app.save(records);
}, (app) => {});
