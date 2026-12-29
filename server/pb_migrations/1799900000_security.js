/// <reference path="../pb_data/types.d.ts" />
// Zabezpieczenia: hasła od 15 znaków, limit prób logowania, lista urządzeń,
// zmiana własnego hasła (wylogowuje wszystkie urządzenia tej osoby) i znak
// przywrócenia kopii.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  // dotyczy nowych haseł; starsze konta logują się jak dotąd
  users.fields.getByName("password").min = 15;
  // zmienia się po przywróceniu kopii serwera (tools/serwer-kopie.sh)
  users.fields.add(new TextField({ name: "epoch", max: 40 }));

  const owner = '@request.auth.role = "owner"';
  const self = ["role", "perms", "group", "blocked", "can_prices", "can_delete",
    "name", "phone", "email", "emailVisibility", "verified", "epoch"]
    .map((f) => `@request.body.${f}:isset = false`).join(" && ");
  // cudze konto zmienia właściciel; własne hasło każdy (z podaniem starego)
  users.updateRule = `(${owner} && id != @request.auth.id) || (id = @request.auth.id && blocked != true && @request.body.password:isset = true && ${self})`;
  app.save(users);

  const active = '@request.auth.collectionName = "users" && @request.auth.blocked != true';
  const mine = "user = @request.auth.id";
  app.save(new Collection({
    type: "base",
    name: "devices",
    listRule: `${active} && (${mine} || ${owner})`,
    viewRule: `${active} && (${mine} || ${owner})`,
    createRule: `${active} && @request.body.user = @request.auth.id`,
    updateRule: `${active} && ${mine} && @request.body.user:isset = false && @request.body.device:isset = false`,
    deleteRule: `${active} && (${mine} || ${owner})`,
    fields: [
      { type: "text", name: "user", required: true, max: 40 },
      { type: "text", name: "device", required: true, max: 64 },
      { type: "text", name: "name", max: 80 },
      { type: "text", name: "version", max: 20 },
      { type: "autodate", name: "seen", onCreate: true, onUpdate: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_devices ON devices (user, device)"],
  }));

  // 10 prób na minutę z jednego adresu; reszta programu bez limitu
  const settings = app.settings();
  settings.rateLimits.enabled = true;
  settings.rateLimits.rules = [
    { label: "*:authWithPassword", maxRequests: 10, duration: 60 },
  ];
  app.save(settings);
}, (app) => {});
