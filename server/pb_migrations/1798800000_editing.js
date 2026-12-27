/// <reference path="../pb_data/types.d.ts" />
// Kto ma teraz otwarty dokument. Tylko do ostrzeżeń, niczego nie blokuje.
migrate((app) => {
  const logged = '@request.auth.collectionName = "users"';
  const own = `${logged} && user = @request.auth.id`;

  app.save(new Collection({
    type: "base",
    name: "editing",
    listRule: logged,
    viewRule: logged,
    createRule: `${logged} && @request.body.user = @request.auth.id && @request.auth.role != "viewer"`,
    updateRule: `${own} && @request.body.user:isset = false`,
    deleteRule: own,
    fields: [
      { type: "text", name: "kind", required: true, max: 20 },
      { type: "text", name: "rid", required: true, max: 64 },
      { type: "text", name: "device", required: true, max: 64 },
      { type: "text", name: "user", required: true, max: 32 },
      { type: "text", name: "name", max: 200 },
      { type: "number", name: "beat" },
      { type: "autodate", name: "created", onCreate: true },
      { type: "autodate", name: "updated", onCreate: true, onUpdate: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_editing_key ON editing (kind, rid, device, user)"],
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("editing"));
});
