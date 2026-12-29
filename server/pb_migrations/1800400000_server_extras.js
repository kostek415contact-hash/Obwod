/// <reference path="../pb_data/types.d.ts" />
// Dysk, rozmiar ostatniej kopii, wyłącznik aktualizacji plików i jedna czynność
// „zaktualizuj serwer” oraz czyszczenie danych.
// reguła składana od nowa: odczytanej z kolekcji nie da się pewnie doklejać
const owner = '@request.auth.collectionName = "users" && @request.auth.role = "owner"';
const before = ["data_bytes", "files_bytes", "version", "backup", "second", "restore", "updated",
  "running_since", "system_updates", "log", "backups", "history"];
const added = ["disk_used", "disk_total", "backup_size"];
const rule = (fields) =>
  `${owner} && ` + fields.map((f) => `@request.body.${f}:isset = false`).join(" && ");
const pattern = (extra) =>
  `^(kopia|sprawdz|restart|pliki|pocketbase|system|przywroc|stan${extra})?$`;

migrate((app) => {
  const status = app.findCollectionByNameOrId("server_status");
  for (const name of added) status.fields.add(new NumberField({ name }));
  status.fields.add(new TextField({ name: "auto_files", max: 1, pattern: "^[01]?$" }));
  status.fields.getByName("action").pattern = pattern("|aktualizuj|wyczysc");
  status.updateRule = rule(before.concat(added));
  app.save(status);
}, (app) => {
  const status = app.findCollectionByNameOrId("server_status");
  for (const name of ["disk_used", "disk_total", "backup_size", "auto_files"]) {
    status.fields.removeByName(name);
  }
  status.fields.getByName("action").pattern = pattern("");
  status.updateRule = rule(before);
  app.save(status);
});
