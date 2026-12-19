// Create an admin panel login, or reset its password. Run on the VPS:
//   cd /opt/swoopdry/backend && docker compose exec api node src/scripts/admin-user.js devv
// It asks for the password (hidden). Other commands:
//   ... admin-user.js --list
//   ... admin-user.js --delete <username>
import readline from 'node:readline';
import { many, migrate, one, pool, query } from '../db.js';
import { hashPassword, normalizeUsername, passwordProblem } from '../lib/passwords.js';

function ask(prompt) {
  return new Promise((resolve) => {
    const rl = readline.createInterface({ input: process.stdin, output: process.stdout, terminal: true });
    rl._writeToOutput = (s) => {
      if (s.includes(prompt)) rl.output.write(s);
      else if (!s.includes('\n')) rl.output.write('*');
    };
    rl.question(prompt, (answer) => {
      rl.close();
      process.stdout.write('\n');
      resolve(answer);
    });
  });
}

async function main() {
  await migrate({ log: false });
  const [arg, arg2] = process.argv.slice(2);
  if (arg === '--list') {
    const rows = await many('SELECT username, created_at, last_login_at FROM admin_users ORDER BY id');
    if (!rows.length) console.log('No admin logins yet.');
    for (const r of rows) console.log(`${r.username}  created ${r.created_at.toISOString()}  last login ${r.last_login_at?.toISOString() ?? 'never'}`);
    return;
  }
  if (arg === '--delete') {
    const u = normalizeUsername(arg2);
    const r = await query('DELETE FROM admin_users WHERE username = $1', [u]);
    console.log(r.rowCount ? `Deleted ${u}.` : `No login called ${arg2}.`);
    return;
  }
  const username = normalizeUsername(arg);
  if (!username) {
    console.error('Usage: node src/scripts/admin-user.js <username>   (3-40 letters, digits, . _ -)');
    process.exitCode = 1;
    return;
  }
  const password = process.env.ADMIN_PASSWORD || (await ask(`New password for ${username}: `));
  const problem = passwordProblem(password);
  if (problem) {
    console.error(problem);
    process.exitCode = 1;
    return;
  }
  if (!process.env.ADMIN_PASSWORD && (await ask('Type it again: ')) !== password) {
    console.error('The two passwords are different. Nothing changed.');
    process.exitCode = 1;
    return;
  }
  const hash = await hashPassword(password);
  const existing = await one('SELECT id FROM admin_users WHERE username = $1', [username]);
  if (existing) {
    await query('UPDATE admin_users SET password_hash = $2 WHERE id = $1', [existing.id, hash]);
    await query('DELETE FROM admin_sessions WHERE admin_id = $1', [existing.id]);
    console.log(`Password changed for ${username}. Old sign-ins were logged out.`);
  } else {
    await query('INSERT INTO admin_users (username, password_hash) VALUES ($1, $2)', [username, hash]);
    console.log(`Admin login ${username} created. Sign in at https://admin.swoopdry.in`);
  }
}

try {
  await main();
} finally {
  await pool.end();
}
