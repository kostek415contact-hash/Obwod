/// <reference path="../pb_data/types.d.ts" />
// Zdjęcia instalacji: opis w "records" (kind = photo), plik w "photos".
migrate((app) => {
  const logged = '@request.auth.collectionName = "users"';
  const owner = '@request.auth.role = "owner"';
  const worker = '@request.auth.role = "worker"';
  const prices = '@request.auth.can_prices = true';

  const records = app.findCollectionByNameOrId("records");
  const create = `(@request.body.kind = "client" || @request.body.kind = "quote" || @request.body.kind = "photo" || (@request.body.kind = "item" && ${prices}))`;
  const update = `(kind = "client" || kind = "quote" || kind = "photo" || (kind = "item" && ${prices}))`;
  const keep = '(@request.auth.can_delete = true || (deleted = false && @request.body.deleted = false))';
  records.createRule = `${logged} && @request.body.rev = 1 && (${owner} || (${worker} && ${create} && @request.body.deleted = false))`;
  records.updateRule = `${logged} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false && (${owner} || (${worker} && ${update} && ${keep}))`;
  app.save(records);

  app.save(new Collection({
    type: "base",
    name: "photos",
    listRule: logged,
    viewRule: logged,
    createRule: `${logged} && (${owner} || ${worker})`,
    updateRule: null, // pliku nie da się podmienić
    deleteRule: owner,
    fields: [
      { type: "text", name: "rid", required: true, max: 64 },
      {
        type: "file", name: "file", required: true, maxSelect: 1,
        maxSize: 20971520, protected: true,
        mimeTypes: ["image/jpeg", "image/png", "image/webp", "image/heic"],
      },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_photos_rid ON photos (rid)"],
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("photos"));
});
