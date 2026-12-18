import { readFileSync } from 'node:fs';

export function readSecret(name, environment = process.env) {
  const file = environment[`${name}_FILE`];
  if (file !== undefined) {
    let value;
    try {
      value = readFileSync(file, 'utf8').trim();
    } catch {
      throw new Error(`Cannot read the configured ${name} secret file`);
    }
    if (!value) throw new Error(`The configured ${name} secret file is empty`);
    return value;
  }

  const value = environment[name];
  if (!value) throw new Error(`Set ${name}_FILE or ${name}`);
  return value;
}
