/// <reference path="../pb_data/types.d.ts" />
// Uprawnienia do działów, grupy i blokowanie kont. Pracownik z pustym polem
// perms (starsze konto) zachowuje to, co mógł dotąd.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  if (!users.fields.getByName("name")) {
    users.fields.add(new TextField({ name: "name", max: 120 }));
  }
  users.fields.add(new TextField({ name: "phone", max: 40 }));
  users.fields.add(new TextField({ name: "group", max: 40 }));
  users.fields.add(new TextField({ name: "perms", max: 2000 }));
  users.fields.add(new BoolField({ name: "blocked" }));
  users.authRule = "blocked != true";
  app.save(users);

  const owner = '@request.auth.role = "owner"';
  app.save(new Collection({
    type: "base",
    name: "groups",
    listRule: owner,
    viewRule: owner,
    createRule: owner,
    updateRule: owner,
    deleteRule: owner,
    fields: [
      { type: "text", name: "name", required: true, max: 80 },
      { type: "text", name: "perms", max: 2000 },
    ],
  }));

  const active = '@request.auth.collectionName = "users" && @request.auth.blocked != true';
  const worker = '@request.auth.role = "worker"';
  const has = (p) => `@request.auth.perms ~ ",${p},"`;
  const old = '@request.auth.perms = ""';
  const now = '@request.auth.perms != ""';

  const prices = '@request.auth.can_prices = true';
  const mine = 'data.worker = @request.auth.email';
  const sent = '@request.body.data';
  const draft = `${sent}.draft = 1 && ${sent}.discount_percent = 0 && ${sent}.discount_amount = 0`;
  const live = 'deleted = false && @request.body.deleted = false';
  const gives = `${sent}.worker = @request.auth.email`;

  const records = app.findCollectionByNameOrId("records");

  // co kto widzi
  const oldSee = `${old} && kind != "payment" && (kind != "job" || ${mine})`;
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
  const see = `${active} && (@request.auth.role = "owner" || (@request.auth.role = "viewer" && kind != "payment") || (${worker} && ((${oldSee}) || (${now} && (${newSee})))))`;
  records.listRule = see;
  records.viewRule = see;

  // zakładanie
  const oldCreate = `(@request.body.kind = "client" || (@request.body.kind = "quote" && ${draft}) || @request.body.kind = "photo" || @request.body.kind = "protocol" || @request.body.kind = "shopping" || @request.body.kind = "visit" || @request.body.kind = "board" || @request.body.kind = "stock" || @request.body.kind = "preset" || (@request.body.kind = "item" && ${prices}))`;
  const plain = { client: "client", visit: "client", item: "item", protocol: "protocol", preset: "protocol", board: "board", stock: "stock", shopping: "shopping", payment: "payment" };
  const newCreate = [
    ...Object.entries(plain).map(([kind, area]) => `(@request.body.kind = "${kind}" && ${has(area + ".edit")})`),
    `(@request.body.kind = "quote" && ${has("quote.edit")} && (${has("quote.full")} || (${draft})))`,
    `(@request.body.kind = "photo" && (${has("client.edit")} || ${has("protocol.edit")} || ${has("job.view")}))`,
    `(@request.body.kind = "job" && ${has("job.edit")} && (${has("job.all")} || ${gives}))`,
  ].join(" || ");
  records.createRule = `${active} && @request.body.rev = 1 && (@request.auth.role = "owner" || (${worker} && @request.body.deleted = false && ((${old} && ${oldCreate}) || (${now} && (${newCreate})))))`;

  // zmiany i usuwanie (usunięcie to deleted = true)
  const oldUpdate = `(kind = "client" || (kind = "quote" && data.draft = 1 && ${draft}) || kind = "photo" || kind = "protocol" || kind = "visit" || kind = "board" || kind = "stock" || kind = "preset" || (kind = "item" && ${prices}))`;
  const oldKeep = `(@request.auth.can_delete = true || (${live}))`;
  const oldJob = `(kind = "job" && ${mine} && ${gives} && ${live})`;
  const keep = (area) => `(${has(area + ".delete")} || (${live}))`;
  const newUpdate = [
    ...Object.entries(plain)
      .filter(([kind]) => kind !== "shopping")
      .map(([kind, area]) => `(kind = "${kind}" && ${has(area + ".edit")} && ${keep(area)})`),
    `(kind = "shopping" && ${has("shopping.edit")})`,
    `(kind = "quote" && ${has("quote.edit")} && ${keep("quote")} && (${has("quote.full")} || (data.draft = 1 && ${draft})))`,
    `(kind = "photo" && (${has("client.edit")} || ${has("protocol.edit")} || ${has("job.view")}) && (${has("client.delete")} || (${live})))`,
    `(kind = "job" && ${has("job.edit")} && ${keep("job")} && (${has("job.all")} || (${mine} && ${gives})))`,
    // wykonawca może odhaczyć swoje zlecenie
    `(kind = "job" && ${has("job.view")} && ${mine} && ${gives} && ${live})`,
  ].join(" || ");
  records.updateRule = `${active} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false && (@request.auth.role = "owner" || (${worker} && ((${old} && (kind = "shopping" || ${oldJob} || (${oldUpdate} && ${oldKeep}))) || (${now} && (${newUpdate})))))`;
  app.save(records);

  // zablokowane konto nie ma też dostępu do zdjęć i znaczników edycji
  for (const name of ["photos", "editing"]) {
    const c = app.findCollectionByNameOrId(name);
    for (const rule of ["listRule", "viewRule", "createRule", "updateRule", "deleteRule"]) {
      if (c[rule] !== null && c[rule] !== undefined) {
        c[rule] = `@request.auth.blocked != true && (${c[rule]})`;
      }
    }
    app.save(c);
  }
}, (app) => {});
