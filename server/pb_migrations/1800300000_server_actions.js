/// <reference path="../pb_data/types.d.ts" />
// Więcej o serwerze i prośby o czynności. Właściciel zapisuje tylko prośbę i
// ustawienia kopii; wykonuje je skrypt na serwerze z zamkniętej listy.
migrate((app) => {
  const status = app.findCollectionByNameOrId("server_status");
  const owner = '@request.auth.collectionName = "users" && @request.auth.role = "owner"';
  const readOnly = ["data_bytes", "files_bytes", "version", "backup", "second", "restore", "updated",
    "running_since", "system_updates", "log", "backups", "history"];
  for (const name of ["running_since", "system_updates", "hour", "keep_daily", "keep_weekly", "keep_monthly"]) {
    status.fields.add(new NumberField({ name }));
  }
  for (const name of ["log", "backups", "history"]) status.fields.add(new TextField({ name, max: 20000 }));
  status.fields.add(new TextField({ name: "action", max: 20, pattern: "^(kopia|sprawdz|restart|pliki|pocketbase|system|przywroc|stan)?$" }));
  status.fields.add(new TextField({ name: "action_arg", max: 80, pattern: "^[A-Za-z0-9./_-]*$" }));
  status.fields.add(new TextField({ name: "night", max: 1, pattern: "^[01]?$" }));
  status.updateRule = `${owner} && ` + readOnly.map((f) => `@request.body.${f}:isset = false`).join(" && ");
  app.save(status);
}, (app) => {
  const status = app.findCollectionByNameOrId("server_status");
  for (const name of ["running_since", "system_updates", "hour", "keep_daily", "keep_weekly", "keep_monthly",
    "log", "backups", "history", "action", "action_arg", "night"]) status.fields.removeByName(name);
  app.save(status);
});
