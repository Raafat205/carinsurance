import { db, FieldValue } from '../../lib/firebase.js';
import {
  handleError,
  handleOptions,
  readJsonBody,
  sendJson,
  verifyAuth,
} from '../../lib/http.js';
import { sendPushToUser } from '../../lib/push.js';

export default async function handler(req, res) {
  if (handleOptions(req, res)) return;
  if (req.method !== 'POST') {
    return sendJson(res, 405, { error: 'Method not allowed.' });
  }

  try {
    await verifyAuth(req, ['company']);
    const body = await readJsonBody(req);
    const accidentId = String(body.accidentId || '').trim();
    const truckId = String(body.truckId || '').trim();
    const mechanicShopId = String(body.mechanicShopId || '').trim();

    if (!accidentId || !truckId || !mechanicShopId) {
      return sendJson(res, 400, {
        error: 'accidentId, truckId, and mechanicShopId are required.',
      });
    }

    const [accSnap, truckSnap, shopSnap] = await Promise.all([
      db.collection('accidents').doc(accidentId).get(),
      db.collection('users').doc(truckId).get(),
      db.collection('mechanicShops').doc(mechanicShopId).get(),
    ]);

    if (!accSnap.exists) return sendJson(res, 404, { error: 'Accident not found.' });
    if (accSnap.data().status !== 'accepted') {
      return sendJson(res, 409, {
        error: 'Accident must be in "accepted" status before assigning a truck.',
      });
    }
    if (!truckSnap.exists || truckSnap.data().role !== 'truck') {
      return sendJson(res, 400, { error: 'Invalid tow truck selected.' });
    }
    if (!shopSnap.exists) {
      return sendJson(res, 400, { error: 'Invalid mechanic shop selected.' });
    }

        const activeStatuses = ['accepted', 'truck_on_way', 'to_mechanic'];
        const truckJobs = await db
          .collection('accidents')
          .where('assignedTruckId', '==', truckId)
          .get();
        const isBusy = truckJobs.docs.some(
          (doc) => doc.id !== accidentId && activeStatuses.includes(doc.data().status)
        );
        if (isBusy) {
          return sendJson(res, 409, { error: 'This tow truck is busy with another accident.' });
        }

    const truck = truckSnap.data();
    const shop = shopSnap.data();
    if (!Number.isFinite(shop.lat) || !Number.isFinite(shop.lng) ||
        Math.abs(shop.lat) > 90 || Math.abs(shop.lng) > 180) {
      return sendJson(res, 400, { error: 'The mechanic shop needs valid GPS coordinates.' });
    }

    await accSnap.ref.update({
      assignedTruckId: truckId,
      assignedTruckName: truck.name || truck.email,
      mechanicShopId,
      mechanicShopName: shop.name,
      mechanicLocation: {
        lat: shop.lat,
        lng: shop.lng,
        address: shop.address || '',
      },
      updatedAt: FieldValue.serverTimestamp(),
    });

    await sendPushToUser(truckId, {
      title: 'New Tow Job Assigned',
      body: `Assigned to ${accSnap.data().customerName || 'a customer'} (${shop.name}).`,
      data: { type: 'accident', accidentId },
    }).catch(() => {});

    return sendJson(res, 200, {
      ok: true,
      accidentId,
      assignedTruckId: truckId,
      mechanicShopId,
    });
  } catch (err) {
    return handleError(res, err);
  }
}
