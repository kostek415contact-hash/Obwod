/// <reference path="../pb_data/types.d.ts" />
// Zatwierdzony protokół zmienia tylko właściciel i osoby z protocol.approve.
// Treść protokołu to zapis JSON w data.data, więc szukamy w nim stanu.
migrate((app) => {
  const records = app.findCollectionByNameOrId("records");
  const boss = '@request.auth.role = "owner" || @request.auth.perms ~ ",protocol.approve,"';
  const mark = '\'"protocolState":"approved"\'';
  records.createRule = `${records.createRule} && (@request.body.kind != "protocol" || ${boss} || @request.body.data.data !~ ${mark})`;
  records.updateRule = `${records.updateRule} && (kind != "protocol" || ${boss} || (data.data !~ ${mark} && @request.body.data.data !~ ${mark}))`;
  app.save(records);
}, (app) => {});
