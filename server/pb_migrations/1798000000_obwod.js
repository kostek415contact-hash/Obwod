/// <reference path="../pb_data/types.d.ts" />
// Kolekcje i uprawnienia programu Obwód. Role: owner, worker, viewer.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  // konta i role zakłada tylko administrator w panelu
  users.createRule = null;
  users.updateRule = null;
  users.deleteRule = null;
  users.manageRule = null;
  users.listRule = "id = @request.auth.id";
  users.viewRule = "id = @request.auth.id";
  users.authToken.duration = 2592000; // 30 dni
  users.fields.add(new SelectField({
    name: "role", required: true, maxSelect: 1,
    values: ["owner", "worker", "viewer"],
  }));
  app.save(users);

  const logged = '@request.auth.collectionName = "users"';
  const owner = '@request.auth.role = "owner"';
  const workerKind = '@request.auth.role = "worker" && (kind = "client" || kind = "quote")';
  const workerBody = '@request.auth.role = "worker" && (@request.body.kind = "client" || @request.body.kind = "quote")';

  app.save(new Collection({
    type: "base",
    name: "records",
    listRule: logged,
    viewRule: logged,
    createRule: `${logged} && @request.body.rev = 1 && (${owner} || (${workerBody} && @request.body.deleted = false))`,
    // rev musi rosnąć: zapis na starej wersji zostaje odrzucony
    updateRule: `${logged} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false && (${owner} || (${workerKind} && deleted = false && @request.body.deleted = false))`,
    deleteRule: null, // usuwanie to znacznik deleted
    fields: [
      { type: "text", name: "kind", required: true, max: 20 },
      { type: "text", name: "rid", required: true, max: 64 },
      { type: "json", name: "data", maxSize: 1000000 },
      { type: "bool", name: "deleted" },
      { type: "number", name: "rev", required: true, onlyInt: true },
      { type: "autodate", name: "created", onCreate: true },
      { type: "autodate", name: "updated", onCreate: true, onUpdate: true },
    ],
    indexes: [
      "CREATE UNIQUE INDEX idx_records_key ON records (kind, rid)",
      "CREATE INDEX idx_records_updated ON records (updated, id)",
    ],
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("records"));
});
