/// <reference path="../pb_data/types.d.ts" />
// Kolekcja "changes": zmiany pól, tylko dopisywanie. Aplikacja jeszcze z niej
// nie korzysta; dotychczasowa synchronizacja działa na "records".
//
// Uprawnienia do zapisu pilnują wyzwalacze, bo zależą od obecnego stanu
// rekordu (szkic wyceny, czyje zlecenie, zatwierdzony protokół). Stan liczy
// baza w tabeli changes_state, niedostępnej przez API.
migrate((app) => {
  const active = '@request.auth.collectionName = "users" && @request.auth.blocked != true';
  const has = (p) => `@request.auth.perms ~ ",${p},"`;
  const worker = '@request.auth.role = "worker"';
  const old = '@request.auth.perms = ""';

  // odczyt: te same zasady co w "records"
  const mine = "worker = @request.auth.email";
  const areaOf = {
    client: "client", visit: "client", quote: "quote", item: "item",
    protocol: "protocol", preset: "protocol", board: "board",
    stock: "stock", shopping: "shopping", payment: "payment",
  };
  const newSee = [
    'kind = "company"',
    ...Object.entries(areaOf).map(([kind, area]) => `(kind = "${kind}" && ${has(area + ".view")})`),
    `(kind = "photo" && (${has("client.view")} || ${has("job.view")} || ${has("protocol.view")}))`,
    `(kind = "job" && ${has("job.view")} && (${has("job.all")} || ${mine}))`,
  ].join(" || ");
  const oldSee = `${old} && kind != "payment" && (kind != "job" || ${mine})`;
  const bound = ["client", "quote", "protocol", "board", "visit", "photo", "shopping"];
  const free = `@request.auth.role != "worker" || @request.auth.perms !~ ",client.mine,"`;
  const other = bound.map((k) => `kind != "${k}"`).join(" && ");
  const see = `${active} && (@request.auth.role = "owner" || (@request.auth.role = "viewer" && kind != "payment") || (${worker} && ((${oldSee}) || (@request.auth.perms != "" && (${newSee}))))) && (${free} || (${other}) || audience ~ @request.auth.id)`;

  const server = ["seq", "audience", "worker"]
    .map((f) => `@request.body.${f}:isset = false`).join(" && ");

  app.save(new Collection({
    type: "base",
    name: "changes",
    listRule: see,
    viewRule: see,
    createRule: `${active} && @request.auth.role != "viewer" && @request.body.author = @request.auth.email && ${server}`,
    updateRule: null,
    deleteRule: null,
    fields: [
      { type: "text", name: "cid", required: true, max: 64 },
      { type: "text", name: "kind", required: true, max: 20 },
      { type: "text", name: "rid", required: true, max: 64 },
      { type: "text", name: "field", required: true, max: 600 },
      { type: "text", name: "value", max: 2000000 },
      { type: "text", name: "hlc", required: true, max: 100 },
      { type: "text", name: "base", max: 1000000 },
      { type: "text", name: "device", required: true, max: 64 },
      { type: "text", name: "author", max: 200 },
      // wypełnia serwer
      { type: "number", name: "seq", onlyInt: true },
      { type: "text", name: "audience", max: 100000 },
      { type: "text", name: "worker", max: 200 },
    ],
    indexes: [
      "CREATE UNIQUE INDEX idx_changes_cid ON changes (cid)",
      "CREATE INDEX idx_changes_seq ON changes (seq)",
      "CREATE INDEX idx_changes_field ON changes (kind, rid, field, hlc)",
    ],
  }));

  const run = (sql) => app.db().newQuery(sql).execute();

  run(`CREATE TABLE changes_state(
    kind TEXT NOT NULL, rid TEXT NOT NULL, creator TEXT NOT NULL DEFAULT '',
    client TEXT NOT NULL DEFAULT '', worker TEXT NOT NULL DEFAULT '',
    draft TEXT NOT NULL DEFAULT '', deleted INTEGER NOT NULL DEFAULT 0,
    approved INTEGER NOT NULL DEFAULT 0, audience TEXT NOT NULL DEFAULT '',
    dirty INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(kind, rid))`);

  // ----- kto może dopisać zmianę -----
  const F = {
    deleted: `'[0]'`, approved: `'[2]'`, draft: `'["draft"]'`,
    worker: `'["worker"]'`, client: `'["client_id"]'`,
    state: `'["data","protocolState"]'`,
  };
  const can = (p) => `instr(u.perms, ',${p},') > 0`;
  const me = `json_quote(u.email)`;
  const owns = `COALESCE(s.worker, '') = u.email`;
  const keepsMine = `(NEW.field <> ${F.worker} OR NEW.value = ${me})`;
  // usunięcie rekordu albo jego przywrócenie
  const removes = `(NEW.field = ${F.deleted} AND (NEW.value = 'true' OR COALESCE(s.deleted, 0) = 1))`;
  const deny = (message, when) =>
    `SELECT RAISE(ABORT, '${message}') FROM users u
      LEFT JOIN changes_state s ON s.kind = NEW.kind AND s.rid = NEW.rid
      WHERE u.email = NEW.author AND u.role <> 'owner' AND (${when});`;

  const oldKinds = ["client", "quote", "photo", "protocol", "shopping", "visit", "board", "stock", "preset", "item", "job"];
  const edits = Object.entries(areaOf)
    .map(([kind, area]) => `(NEW.kind = '${kind}' AND ${can(area + ".edit")})`).join(" OR ");
  const deletes = Object.entries(areaOf)
    .filter(([kind]) => kind !== "shopping")
    .map(([kind, area]) => `(NEW.kind = '${kind}' AND ${can(area + ".delete")})`).join(" OR ");
  const photo = `(${can("client.edit")} OR ${can("protocol.edit")} OR ${can("job.view")})`;
  const ownJob = `((NEW.field = ${F.worker} AND NEW.value = ${me} AND (s.rid IS NULL OR ${owns}))
      OR (NEW.field <> ${F.worker} AND ${owns}))`;
  const checkOff = `(${can("job.view")} AND s.rid IS NOT NULL AND ${owns} AND ${keepsMine} AND NOT ${removes})`;
  const jobNew = `((${can("job.edit")} AND (${can("job.all")} OR ${ownJob})) OR ${checkOff})`;

  // NEW.author pusty: tylko superużytkownik (przenoszenie danych)
  run(`CREATE TRIGGER changes_guard BEFORE INSERT ON changes WHEN NEW.author <> '' BEGIN
    SELECT RAISE(ABORT, 'nieznane konto') WHERE NOT EXISTS
      (SELECT 1 FROM users WHERE email = NEW.author);
    ${deny("tylko podglad", `u.role <> 'worker'`)}
    ${deny("nie twoj klient", `${can("client.mine")} AND NEW.kind IN (${bound.map((k) => `'${k}'`).join(",")})
        AND s.rid IS NOT NULL AND instr(s.audience, u.id) = 0`)}
    ${deny("brak uprawnien", `u.perms = '' AND (
        NEW.kind NOT IN (${oldKinds.map((k) => `'${k}'`).join(",")})
        OR (NEW.kind = 'item' AND COALESCE(u.can_prices, 0) <> 1)
        OR (NEW.kind = 'job' AND NOT (s.rid IS NOT NULL AND ${owns} AND ${keepsMine} AND NOT ${removes}))
        OR (${removes} AND NEW.kind <> 'shopping' AND COALESCE(u.can_delete, 0) <> 1))`)}
    ${deny("brak uprawnien", `u.perms <> '' AND NEW.kind NOT IN ('photo', 'job') AND NOT (${edits})`)}
    ${deny("brak uprawnien do usuwania", `u.perms <> '' AND ${removes}
        AND NEW.kind NOT IN ('photo', 'job', 'shopping') AND NOT (${deletes})`)}
    ${deny("brak uprawnien do zdjec", `u.perms <> '' AND NEW.kind = 'photo'
        AND (NOT ${photo} OR (${removes} AND NOT ${can("client.delete")}))`)}
    ${deny("brak uprawnien do zlecen", `u.perms <> '' AND NEW.kind = 'job'
        AND (NOT ${jobNew} OR (${removes} AND NOT ${can("job.delete")}))`)}
    ${deny("tylko szkic wyceny", `NEW.kind = 'quote' AND (u.perms = '' OR NOT ${can("quote.full")}) AND (
        NOT ((NEW.field = ${F.draft} AND NEW.value = '1' AND (s.rid IS NULL OR s.draft = '1'))
          OR (NEW.field <> ${F.draft} AND COALESCE(s.draft, '') = '1'))
        OR (NEW.field IN ('["discount_percent"]', '["discount_amount"]') AND NEW.value NOT IN ('0', '')))`)}
    ${deny("protokol zatwierdzony", `NEW.kind = 'protocol' AND NOT ${can("protocol.approve")} AND (
        COALESCE(s.approved, 0) = 1 OR NEW.field = ${F.approved}
        OR (NEW.field = ${F.state} AND NEW.value = '"approved"'))`)}
  END`);

  // ----- tylko dopisywanie -----
  run(`CREATE TRIGGER changes_no_update BEFORE UPDATE OF cid, kind, rid, field, value, hlc, base, device, author ON changes
    BEGIN SELECT RAISE(ABORT, 'zmian nie mozna poprawiac'); END`);
  run(`CREATE TRIGGER changes_no_delete BEFORE DELETE ON changes
    BEGIN SELECT RAISE(ABORT, 'zmian nie mozna kasowac'); END`);

  // ----- stan rekordu i kto go widzi -----
  const current = (field) => `(SELECT value FROM changes WHERE kind = NEW.kind
    AND rid = NEW.rid AND field = ${field} ORDER BY hlc DESC, cid DESC LIMIT 1)`;
  const text = (field) =>
    `COALESCE((SELECT CASE WHEN json_valid(v) THEN json_extract(v, '$') END FROM (SELECT ${current(field)} AS v)), '')`;
  const audience = `COALESCE((SELECT group_concat(u.id, ' ') FROM users u WHERE changes_state.client = ''
      OR u.email = changes_state.creator
      OR u.email IN (SELECT j.worker FROM changes_state j WHERE j.kind = 'job' AND j.deleted = 0 AND j.client = changes_state.client)
      OR u.email IN (SELECT c.creator FROM changes_state c WHERE c.kind = 'client' AND c.rid = changes_state.client)), '')`;
  const spread = `
    UPDATE changes SET
      audience = (SELECT s.audience FROM changes_state s WHERE s.kind = changes.kind AND s.rid = changes.rid),
      worker = (SELECT s.worker FROM changes_state s WHERE s.kind = changes.kind AND s.rid = changes.rid)
    WHERE (kind, rid) IN (SELECT kind, rid FROM changes_state WHERE dirty = 1);
    UPDATE changes_state SET dirty = 0 WHERE dirty = 1;`;
  // zlecenie albo klient odsłania też inne rekordy tego klienta
  const wide = `(NEW.kind IN ('job', 'client') AND NEW.field IN (${F.client}, ${F.worker}, ${F.deleted}))`;

  run(`CREATE TRIGGER changes_apply AFTER INSERT ON changes BEGIN
    UPDATE changes SET seq = (SELECT COALESCE(MAX(seq), 0) + 1 FROM changes) WHERE id = NEW.id;
    INSERT OR IGNORE INTO changes_state(kind, rid, creator) VALUES (NEW.kind, NEW.rid, NEW.author);
    UPDATE changes_state SET
      dirty = dirty OR worker <> ${text(F.worker)},
      client = CASE NEW.kind WHEN 'client' THEN NEW.rid ELSE ${text(F.client)} END,
      worker = ${text(F.worker)},
      draft = COALESCE(${current(F.draft)}, ''),
      deleted = COALESCE(${current(F.deleted)} = 'true', 0),
      approved = COALESCE(${current(F.state)} = '"approved"', 0)
    WHERE kind = NEW.kind AND rid = NEW.rid;
    UPDATE changes_state SET audience = ${audience}, dirty = 1
    WHERE ((kind = NEW.kind AND rid = NEW.rid) OR ${wide}) AND audience <> ${audience};
    ${spread}
    UPDATE changes SET
      audience = (SELECT s.audience FROM changes_state s WHERE s.kind = NEW.kind AND s.rid = NEW.rid),
      worker = (SELECT s.worker FROM changes_state s WHERE s.kind = NEW.kind AND s.rid = NEW.rid)
    WHERE id = NEW.id;
  END`);
  for (const [name, when] of [
    ["changes_user_new", "AFTER INSERT ON users"],
    ["changes_user_email", "AFTER UPDATE OF email ON users WHEN NEW.email <> OLD.email"],
  ]) {
    run(`CREATE TRIGGER ${name} ${when} BEGIN
      UPDATE changes_state SET audience = ${audience}, dirty = 1 WHERE audience <> ${audience};
      ${spread}
    END`);
  }

  // wysyłka paczkami
  const settings = app.settings();
  settings.batch.enabled = true;
  settings.batch.maxRequests = 50;
  settings.batch.timeout = 30;
  app.save(settings);
}, (app) => {});
