/// <reference path="../pb_data/types.d.ts" />
// Przełączenie na "changes": w "records" nie da się już nic zapisać, więc
// starsza wersja programu niczego nie zepsuje. Jej odrzucone poprawki trafiają
// do odłożonych zmian na tym urządzeniu. Dane zostają do odczytu.
migrate((app) => {
  const records = app.findCollectionByNameOrId("records");
  records.createRule = null;
  records.updateRule = null;
  app.save(records);

  // Kto widzi zdjęcie ("tylko moi klienci"), wynikało z "records". Teraz
  // wynika ze stanu rekordu liczonego ze zmian.
  const run = (sql) => app.db().newQuery(sql).execute();
  run(`DROP TRIGGER IF EXISTS audience_file`);
  run(`DROP TRIGGER IF EXISTS audience_photo`);
  const known = `(SELECT s.audience FROM changes_state s
    WHERE s.kind = 'photo' AND s.rid = photos.rid)`;
  run(`CREATE TRIGGER changes_photo_file AFTER INSERT ON photos BEGIN
    UPDATE photos SET audience = COALESCE(${known}, audience) WHERE id = NEW.id; END`);
  run(`CREATE TRIGGER changes_photo_seen AFTER UPDATE OF audience ON changes_state
    WHEN NEW.kind = 'photo' BEGIN
    UPDATE photos SET audience = NEW.audience WHERE rid = NEW.rid; END`);
  run(`UPDATE photos SET audience = COALESCE(${known}, audience)`);
}, (app) => {});
