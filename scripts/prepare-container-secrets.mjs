import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, renameSync, statSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const directory = fileURLToPath(new URL('../secrets/', import.meta.url));
const destination = join(directory, 'hardened');
const appPassword = randomBytes(24).toString('hex');
const files = {
  'jwt_secret.txt': randomBytes(32).toString('hex'),
  'mongo_root_password.txt': randomBytes(24).toString('hex'),
  'mongo_app_password.txt': appPassword,
  'mongo_uri.txt': `mongodb://imsapp:${appPassword}@mongo:27017/ims?authSource=ims`,
};

if (existsSync(destination)) {
  for (const name of Object.keys(files)) {
    const file = join(destination, name);
    if (!existsSync(file) || !statSync(file).isFile() || !statSync(file).size) {
      throw new Error('The existing secret set is incomplete. Restore the missing file before starting.');
    }
  }
  console.log('Using the existing hardened secret set.');
} else {
  mkdirSync(directory, {recursive: true, mode: 0o700});
  const temporary = mkdtempSync(join(directory, '.hardened-'));
  for (const [name, value] of Object.entries(files)) {
    // The private host directory protects the files. Each bind-mounted file is readable by its non-root container user.
    writeFileSync(join(temporary, name), value + '\n', {mode: 0o444, flag: 'wx'});
  }
  renameSync(temporary, destination);
  console.log('Prepared four runtime secret files under secrets/hardened.');
}
