/// <reference path="../pb_data/types.d.ts" />
// Pierwsze konto właściciela zakłada się w programie: bez logowania, ale tylko
// dopóki na serwerze nie ma żadnego konta. Potem konta dodaje właściciel.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = '@request.auth.role = "owner" || (@collection.users.id ?= "" && @request.body.role = "owner")';
  app.save(users);
}, (app) => {});
