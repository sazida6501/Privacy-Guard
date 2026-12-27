import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const PROJECT_ID = 'privacy-guard-rules-test';
let testEnv;

function validProfile(uid, email, emailVerified) {
  return {
    uid,
    email,
    displayName: 'Test Guardian',
    emailVerified,
    lastSignInAt: serverTimestamp(),
  };
}

describe('Privacy Guard Firestore Security Rules', () => {
  before(async () => {
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        rules: readFileSync('../firestore.rules', 'utf8'),
      },
    });
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  after(async () => {
    await testEnv.cleanup();
  });

  it('denies all unauthenticated reads and writes', async () => {
    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(unauthDb, 'users', 'userA')));
    await assertFails(
      setDoc(
        doc(unauthDb, 'users', 'userA'),
        validProfile('userA', 'a@example.com', true),
      ),
    );
    await assertFails(getDoc(doc(unauthDb, 'users', 'userA', 'audits', 'a1')));
  });

  it('allows initial profile creation before email verification, but blocks spoofing emailVerified or protected access', async () => {
    const unverifiedDb = testEnv
      .authenticatedContext('userA', {
        email: 'a@example.com',
        email_verified: false,
      })
      .firestore();

    // Unverified user cannot falsely set emailVerified: true
    await assertFails(
      setDoc(
        doc(unverifiedDb, 'users', 'userA'),
        validProfile('userA', 'a@example.com', true),
      ),
    );

    // Unverified user can create initial profile with emailVerified: false
    await assertSucceeds(
      setDoc(
        doc(unverifiedDb, 'users', 'userA'),
        validProfile('userA', 'a@example.com', false),
      ),
    );
    await assertFails(getDoc(doc(unverifiedDb, 'users', 'userA')));
    await assertFails(
      setDoc(doc(unverifiedDb, 'users', 'userA', 'audits', 'a1'), {
        score: 86,
      }),
    );
  });

  it('allows verified owner to read, update, delete own profile and subcollections', async () => {
    const verifiedDb = testEnv
      .authenticatedContext('userA', {
        email: 'a@example.com',
        email_verified: true,
      })
      .firestore();

    await assertSucceeds(
      setDoc(
        doc(verifiedDb, 'users', 'userA'),
        validProfile('userA', 'a@example.com', true),
      ),
    );
    await assertSucceeds(getDoc(doc(verifiedDb, 'users', 'userA')));
    await assertSucceeds(
      updateDoc(doc(verifiedDb, 'users', 'userA'), {
        displayName: 'Updated Guardian',
        lastSignInAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      setDoc(doc(verifiedDb, 'users', 'userA', 'audits', 'a1'), { score: 90 }),
    );
    await assertSucceeds(getDoc(doc(verifiedDb, 'users', 'userA', 'audits', 'a1')));
    await assertSucceeds(deleteDoc(doc(verifiedDb, 'users', 'userA')));
  });

  it('denies cross-user access and collection listing', async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'users', 'userB'), {
        uid: 'userB',
        email: 'b@example.com',
        displayName: 'User B',
        emailVerified: true,
      });
    });

    const userADb = testEnv
      .authenticatedContext('userA', {
        email: 'a@example.com',
        email_verified: true,
      })
      .firestore();

    await assertFails(getDoc(doc(userADb, 'users', 'userB')));
    await assertFails(
      setDoc(
        doc(userADb, 'users', 'userB'),
        validProfile('userB', 'b@example.com', true),
      ),
    );
    await assertFails(
      updateDoc(doc(userADb, 'users', 'userB'), { displayName: 'Hacked' }),
    );
    await assertFails(deleteDoc(doc(userADb, 'users', 'userB')));
    await assertFails(getDoc(doc(userADb, 'users', 'userB', 'audits', 'b1')));
    await assertFails(getDocs(collection(userADb, 'users')));
  });
});
