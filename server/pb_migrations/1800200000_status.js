/// <reference path="../pb_data/types.d.ts" />
// Stan serwera dla właściciela: rozmiar danych i kopie. Wypełnia go skrypt
// kopii (tools/serwer-kopie.sh); program może tylko poprosić o nową kopię.
migrate((app) => {
  const owner = '@request.auth.collectionName = "users" && @request.auth.role = "owner"';
  const fields = ["data_bytes", "files_bytes", "version", "backup", "second", "restore", "updated"];
  const status = new Collection({
    type: "base",
    name: "server_status",
    listRule: owner,
    viewRule: owner,
    createRule: null,
    updateRule: `${owner} && ` + fields.map((f) => `@request.body.${f}:isset = false`).join(" && "),
    deleteRule: null,
    fields: [
      { type: "number", name: "data_bytes" },
      { type: "number", name: "files_bytes" },
      ...["version", "backup", "second", "restore", "updated"].map((name) => ({ type: "text", name, max: 500 })),
      { type: "bool", name: "requested" },
    ],
  });
  app.save(status);
  const row = new Record(status);
  row.set("id", "obwodserwer0001");
  app.save(row);
}, (app) => {
  app.delete(app.findCollectionByNameOrId("server_status"));
});
