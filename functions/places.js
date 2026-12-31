// Address search for the map: suggestions while typing, the exact spot of a
// suggestion, and the address under the pin. Google is asked from here so the
// key never leaves the server. Needs "Places API (New)" and "Geocoding API".
const { HttpsError } = require('firebase-functions/v2/https');

const PER_HOUR = 300; // far more than one customer needs
const HOUR = 60 * 60 * 1000;
const NEARBY = 50000; // metres: closer places are listed first
// Anything wider than these ("Accra, Ghana") says less than Google's plus code.
const CLOSE = ['street_address', 'premise', 'subpremise', 'establishment', 'point_of_interest',
  'route', 'intersection', 'neighborhood', 'sublocality'];

const fail = (code, message) => { throw new HttpsError(code, message); };

/** The most useful address among Google's answers for one point. */
function bestAddress(results) {
  const named = results.filter((r) => !/^unnamed/i.test(r.formatted_address || ''));
  const best = named.find((r) => r.types?.some((t) => CLOSE.includes(t)))
    ?? named.find((r) => r.types?.includes('plus_code'))
    ?? named[0];
  return best?.formatted_address ?? '';
}

function point(d) {
  const { lat, lng } = d;
  return Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180
    ? { latitude: lat, longitude: lng } : null;
}

function makePlaces({ key, fetch: get = fetch, now = Date.now }) {
  const used = new Map(); // uid → { from, count }, for this server only

  function count(uid) {
    const t = now();
    if (used.size > 5000) for (const [k, u] of used) if (t - u.from > HOUR) used.delete(k);
    let u = used.get(uid);
    if (!u || t - u.from > HOUR) used.set(uid, u = { from: t, count: 0 });
    if (++u.count > PER_HOUR) fail('resource-exhausted', 'Too many searches. Please move the map instead.');
  }

  async function ask(what, url, options = {}) {
    let r, body;
    try {
      r = await get(url, { ...options, signal: AbortSignal.timeout(7000) });
      body = await r.json();
    } catch (e) {
      // Only the name: the message could hold the address, and so the key.
      console.error(`Google ${what}: ${e.name}`);
      return fail('unavailable', 'Address search is not working right now.');
    }
    const status = body.error?.status ?? body.status;
    if (!r.ok || (status && !['OK', 'ZERO_RESULTS'].includes(status))) {
      console.error(`Google ${what}: ${r.status} ${status} ${body.error?.message ?? body.error_message ?? ''}`);
      fail('unavailable', 'Address search is not working right now.');
    }
    return body;
  }

  const headers = (fields) => ({
    'Content-Type': 'application/json', 'X-Goog-Api-Key': key(), 'X-Goog-FieldMask': fields,
  });

  const work = {
    async search(d, session) {
      const input = String(d.text ?? '').trim().slice(0, 120);
      if (input.length < 2) fail('invalid-argument', 'Type a street, area or place.');
      const centre = point(d);
      const r = await ask('search', 'https://places.googleapis.com/v1/places:autocomplete', {
        method: 'POST',
        headers: headers('suggestions.placePrediction.placeId,suggestions.placePrediction.structuredFormat'),
        body: JSON.stringify({
          input,
          languageCode: 'en',
          includedRegionCodes: [d.region === 'GB' ? 'gb' : 'gh'],
          ...(session && { sessionToken: session }),
          ...(centre && { locationBias: { circle: { center: centre, radius: NEARBY } } }),
        }),
      });
      return {
        places: (r.suggestions ?? []).map((s) => s.placePrediction).filter((p) => p?.placeId).map((p) => ({
          id: p.placeId,
          name: p.structuredFormat?.mainText?.text ?? '',
          area: p.structuredFormat?.secondaryText?.text ?? '',
        })),
      };
    },

    async place(d, session) {
      if (!/^[\w-]{10,400}$/.test(d.id ?? '')) fail('invalid-argument', 'Unknown place.');
      const query = new URLSearchParams({ languageCode: 'en', ...(session && { sessionToken: session }) });
      const r = await ask('place', `https://places.googleapis.com/v1/places/${d.id}?${query}`,
        { headers: headers('id,formattedAddress,location') });
      if (!r.location) fail('not-found', 'That place has no exact spot.');
      return { address: r.formattedAddress ?? '', lat: r.location.latitude ?? 0, lng: r.location.longitude ?? 0 };
    },

    async address(d) {
      const at = point(d);
      if (!at) fail('invalid-argument', 'Unknown point.');
      const query = new URLSearchParams({ latlng: `${at.latitude},${at.longitude}`, language: 'en', key: key() });
      const r = await ask('address', `https://maps.googleapis.com/maps/api/geocode/json?${query}`);
      return { address: bestAddress(r.results ?? []) };
    },
  };

  return async function find(auth, d) {
    if (!auth) fail('unauthenticated', 'Sign in first.');
    if (!Object.hasOwn(work, d.op ?? '')) fail('invalid-argument', 'Unknown request.');
    count(auth.uid);
    return work[d.op](d, /^[\w-]{8,36}$/.test(d.session ?? '') ? d.session : null);
  };
}

module.exports = { makePlaces, bestAddress };
