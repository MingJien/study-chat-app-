import { randomBytes } from 'node:crypto';
import { firebaseAdapters } from '../../src/adapters.mjs';
import { AccountEmailService } from '../../src/service.mjs';

export function createEmulatorMailFixture(publicBaseUrl) {
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const databaseHost = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
  if (!authHost || !databaseHost) {
    throw new Error('Start Firebase Emulator and configure the test hosts.');
  }
  const project = 'demo-auth-contacts';
  const messages = [];
  const service = new AccountEmailService({
    ...firebaseAdapters({
      FIREBASE_PROJECT_ID: project,
      FIREBASE_AUTH_EMULATOR_HOST: authHost,
      FIREBASE_DATABASE_EMULATOR_HOST: databaseHost,
      FIREBASE_DATABASE_URL: `http://${databaseHost}?ns=${project}-default-rtdb`,
      FIREBASE_API_KEY: 'emulator-only',
    }),
    mailer: {
      async send(message) {
        messages.push(message);
      },
    },
    secret: randomBytes(32).toString('hex'),
    publicBaseUrl,
  });
  return {
    service,
    mail: (email, kind) =>
      messages.findLast(message => message.to === email && message.kind === kind),
  };
}
