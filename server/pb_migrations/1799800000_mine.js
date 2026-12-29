/// <reference path="../pb_data/types.d.ts" />
// Uprawnienie client.mine: pracownik dostaje tylko klientów ze swoich zleceń
// i tych, których sam założył, razem z ich dokumentami i zdjęciami.
//
// Kto należy do klienta, liczy baza (wyzwalacze) i zapisuje w "audience".
// Dzięki temu reguła jest prosta i nie spowalnia pobierania.
migrate((app) => {
  const records = app.findCollectionByNameOrId("records");
  records.fields.add(new TextField({ name: "creator", max: 200 }));
  records.fields.add(new TextField({ name: "audience", max: 100000 }));
  app.save(records);
  const photos = app.findCollectionByNameOrId("photos");
  photos.fields.add(new TextField({ name: "audience", max: 100000 }));
  app.save(photos);

  const bound = ["client", "quote", "protocol", "board", "visit", "photo", "shopping"];
  const kinds = bound.map((k) => `'${k}'`).join(",");
  const client = (row) => `(CASE ${row}.kind WHEN 'client' THEN ${row}.rid ELSE COALESCE(json_extract(${row}.data, '$.client_id'), '') END)`;
  const mine = client("records");
  // dokument bez klienta widzą wszyscy; resztę: założyciel, osoby ze zleceń
  // tego klienta i założyciel samego klienta
  const fill = (where) => `UPDATE records SET audience = COALESCE((
    SELECT group_concat(u.id, ' ') FROM users u WHERE ${mine} = ''
      OR u.email = records.creator
      OR u.email IN (SELECT json_extract(j.data, '$.worker') FROM records j
        WHERE j.kind = 'job' AND j.deleted = 0 AND json_extract(j.data, '$.client_id') = ${mine})
      OR u.email IN (SELECT c.creator FROM records c WHERE c.kind = 'client' AND c.rid = ${mine})
    ), '') WHERE records.kind IN (${kinds}) AND (${where})`;
  // co przeliczyć po zmianie wiersza: jego samego, a przy zleceniu i kliencie
  // wszystko, co do tego klienta należy
  const touched = (rows) => [
    "records.id = NEW.id",
    ...rows.map((r) => `(${r}.kind = 'job' AND ${mine} <> '' AND ${mine} = json_extract(${r}.data, '$.client_id'))`),
    `(NEW.kind = 'client' AND ${mine} = NEW.rid)`,
  ].join(" OR ");
  const run = (sql) => app.db().newQuery(sql).execute();

  run(`CREATE TRIGGER audience_insert AFTER INSERT ON records BEGIN ${fill(touched(["NEW"]))}; END`);
  run(`CREATE TRIGGER audience_update AFTER UPDATE OF data, deleted ON records BEGIN ${fill(touched(["NEW", "OLD"]))}; END`);
  run(`CREATE TRIGGER audience_user_new AFTER INSERT ON users BEGIN ${fill("1")}; END`);
  run(`CREATE TRIGGER audience_user_email AFTER UPDATE OF email ON users WHEN NEW.email <> OLD.email BEGIN ${fill("1")}; END`);
  run(`CREATE TRIGGER audience_photo AFTER UPDATE OF audience ON records WHEN NEW.kind = 'photo' BEGIN
    UPDATE photos SET audience = NEW.audience WHERE rid = NEW.rid; END`);
  run(`CREATE TRIGGER audience_file AFTER INSERT ON photos BEGIN
    UPDATE photos SET audience = COALESCE((SELECT r.audience FROM records r WHERE r.kind = 'photo' AND r.rid = NEW.rid), '') WHERE id = NEW.id; END`);
  run(fill("1"));
  run(`UPDATE photos SET audience = COALESCE((SELECT r.audience FROM records r WHERE r.kind = 'photo' AND r.rid = photos.rid), '')`);

  const free = `@request.auth.role != "worker" || @request.auth.perms !~ ",client.mine,"`;
  const other = bound.map((k) => `kind != "${k}"`).join(" && ");
  const see = `${free} || (${other}) || audience ~ @request.auth.id`;
  records.listRule = `(${records.listRule}) && (${see})`;
  records.viewRule = `(${records.viewRule}) && (${see})`;
  records.createRule = `(${records.createRule}) && (@request.body.creator = "" || @request.body.creator = @request.auth.email) && @request.body.audience:isset = false`;
  records.updateRule = `(${records.updateRule}) && (${see}) && @request.body.creator:isset = false && @request.body.audience:isset = false`;
  app.save(records);

  const files = `${free} || audience ~ @request.auth.id`;
  photos.listRule = `(${photos.listRule}) && (${files})`;
  photos.viewRule = `(${photos.viewRule}) && (${files})`;
  photos.createRule = `(${photos.createRule}) && @request.body.audience:isset = false`;
  app.save(photos);
}, (app) => {});
