import { auth, db, FieldValue } from '../lib/firebase.js';
import { handleError, handleOptions, readJsonBody, sendJson } from '../lib/http.js';
import { getPlan } from '../lib/plans.js';
import { sendPushToRole } from '../lib/push.js';

export default async function handler(req, res) {
  if (handleOptions(req, res)) return;
  if (req.method !== 'POST') {
    return sendJson(res, 405, { error: 'Method not allowed.' });
  }

  let createdUid = null;
  try {
    const body = await readJsonBody(req);
    const name = String(body.name || '').trim();
    const phone = String(body.phone || '').trim();
    const email = String(body.email || '').trim().toLowerCase();
    const password = String(body.password || '');
    const planId = String(body.planId || '').trim();
    const vehicle = body.vehicle || {};

    const model = String(vehicle.model || '').trim();
    const year = Number(vehicle.year);
    const plate = String(vehicle.plate || '').trim();
    const color = String(vehicle.color || '').trim();

    if (name.length < 2) return sendJson(res, 400, { error: 'Valid name is required.' });
    if (phone.length < 8) return sendJson(res, 400, { error: 'Valid phone is required.' });
    if (!email.includes('@')) return sendJson(res, 400, { error: 'Valid email is required.' });
    if (password.length < 6) {
      return sendJson(res, 400, { error: 'Password must be at least 6 characters.' });
    }
    if (!model || !plate || !color || !Number.isInteger(year) || year < 1950 || year > 2030) {
      return sendJson(res, 400, { error: 'Valid vehicle model, year, plate, and color are required.' });
    }

    const plan = getPlan(planId);
    if (!plan) {
      return sendJson(res, 400, { error: 'Invalid insurance plan selected.' });
    }

    let userRecord;
    try {
      userRecord = await auth.createUser({
        email,
        password,
        displayName: name,
      });
      createdUid = userRecord.uid;
    } catch (err) {
      if (err.code === 'auth/email-already-exists') {
        return sendJson(res, 409, { error: 'An account with this email already exists.' });
      }
      throw err;
    }

    const now = FieldValue.serverTimestamp();
    await db.collection('users').doc(userRecord.uid).set({
      uid: userRecord.uid,
      role: 'customer',
      name,
      phone,
      email,
      applicationStatus: 'pending',
      rejectionReason: null,
      insuranceId: null,
      address: null,
      planId: plan.id,
      planPriceEgp: plan.priceEgp,
      vehicle: {
        model,
        year,
        plate,
        color,
        photoUrls: [],
      },
      fcmTokens: [],
      createdAt: now,
      updatedAt: now,
    });

    await sendPushToRole('company', {
      title: 'New Insurance Application',
      body: `${name} applied for ${plan.name} (${model}).`,
      data: { type: 'application', customerId: userRecord.uid },
    }).catch(() => {});

    return sendJson(res, 201, {
      uid: userRecord.uid,
      applicationStatus: 'pending',
      planId: plan.id,
      planPriceEgp: plan.priceEgp,
    });
  } catch (err) {
    if (createdUid) {
      await auth.deleteUser(createdUid).catch(() => {});
    }
    return handleError(res, err);
  }
}
