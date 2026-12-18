const password = require('node:fs').readFileSync('/run/secrets/mongo_app_password', 'utf8').trim();
db.getSiblingDB('ims').createUser({
  user: 'imsapp',
  pwd: password,
  roles: [{role: 'readWrite', db: 'ims'}],
});
