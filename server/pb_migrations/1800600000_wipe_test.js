/// <reference path="../pb_data/types.d.ts" />
// Czyszczenie samych danych testowych. Osobna czynność, a nie argument:
// starszy skrypt serwera jej nie zna i nic nie zrobi, zamiast wyczyścić główne.
migrate((app) => {
  const status = app.findCollectionByNameOrId("server_status");
  status.fields.getByName("action").pattern =
    "^(kopia|sprawdz|restart|pliki|pocketbase|system|przywroc|stan|aktualizuj|wyczysc|wyczysc-test)?$";
  app.save(status);
}, (app) => {
  const status = app.findCollectionByNameOrId("server_status");
  status.fields.getByName("action").pattern =
    "^(kopia|sprawdz|restart|pliki|pocketbase|system|przywroc|stan|aktualizuj|wyczysc)?$";
  app.save(status);
});
