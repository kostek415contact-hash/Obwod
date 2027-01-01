/// <reference path="../pb_data/types.d.ts" />
// Hasła kont w programie od 8 znaków (było 15). Limit prób logowania zostaje.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.getByName("password").min = 8;
  app.save(users);
}, (app) => {});
