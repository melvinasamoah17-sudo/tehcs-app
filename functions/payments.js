// Payments. One record per attempt in payments/{id}, written here and never by
// a customer's phone. The booking or order carries a short copy in `payState`.
//
// Stripe is always asked what really happened: neither the app nor the webhook
// message is believed. The same `sync` therefore serves the webhook, the
// customer coming back to the app, and refunds.
const crypto = require('crypto');
const { HttpsError } = require('firebase-functions/v2/https');

// A new part of the app that takes money needs a line here, and its amount in
// `whatIsOwed`. New services and shops use the two that exist.
const PLACES = { booking: 'bookings', fashion: 'fashion_orders', stay: 'stay_bookings' };
// Flutterwave for GHS is added here once TEHCS has an account.
const PROVIDERS = { GBP: 'stripe' };
// The choice at checkout for paying at once; same words as in the app.
const PAY_ONLINE = 'Pay online (card and more)';
// The store is another Firebase project. This key is public: its website sends
// it to every visitor.
const STORE_PRODUCTS = 'https://firestore.googleapis.com/v1/projects/twitch-empire-store/databases/(default)/documents/products/';
const STORE_KEY = 'AIzaSyC5V9Xd1Lxz5b7tS-UrZFCQYMZkWjgj2d0';
const RATES = 'https://open.er-api.com/v6/latest/GBP';
// Phone and server may have the rate of another day.
const RATE_SLACK = 0.03;
const SESSION_MINUTES = 31; // Stripe allows 30 at the least
const BACK = 'https://tehcs.com/payment.html';
const HAS_MONEY = ['paid', 'part_refunded'];
// Orders from every shop are kept together; the seller's name tells them apart.
// Customers cannot give a shop of their own this name.
const STORE = 'Twitchempire Store';

/** How a payment is named on receipts and on the Payments page. */
function describe(kind, d) {
  if (kind === 'booking') return { what: d.service || 'Booking', category: d.category || '' };
  if (kind === 'stay') return { what: `Stay ${d.ref}`, category: 'TEHCS Stays' };
  return !d.vendorId && d.vendorName === STORE
    ? { what: `Store order ${d.ref}`, category: STORE }
    : { what: `Fashion order ${d.ref}`, category: 'Fashion & Style' };
}

/** 'Card ending 4242', 'Klarna', 'Revolut Pay'... whatever Stripe let them use. */
function wayPaid(details) {
  const type = details?.type;
  if (!type) return null;
  if (type === 'card') return `Card ending ${details.card?.last4 ?? '****'}`;
  const own = { paypal: 'PayPal', afterpay_clearpay: 'Clearpay', bacs_debit: 'Bank debit' };
  return own[type] ?? type.split('_').map((w) => w[0].toUpperCase() + w.slice(1)).join(' ');
}

const fail = (code, message) => { throw new HttpsError(code, message); };

/** '£1,200.50' or 'GH₵ 80' → pence and currency. Null for anything that is not
 *  one clear amount ('£25 per hour'). Same rule as Money.parse in the app. */
function parsePrice(text) {
  const m = /^(£|GBP|GH[₵¢CS])?\s*(\d{1,3}(?:,\d{3})+|\d{1,7})(?:\.(\d{1,2}))?\s*(£|GBP|GH[₵¢CS])?$/i
    .exec(String(text ?? '').trim());
  if (!m || !m[1] === !m[4]) return null;
  const amount = Number(m[2].replace(/,/g, '')) * 100 + Number((m[3] || '').padEnd(2, '0'));
  if (!amount) return null;
  return { amount, currency: /^GH/i.test(m[1] || m[4]) ? 'GHS' : 'GBP' };
}

/** What is to be paid now, or a sentence that says why nothing is. The names
 *  go to the payment company, so they never say which service it is: that can
 *  be about someone's health. */
function whatIsOwed(kind, d) {
  if (d.status === 'cancelled') return 'This is cancelled, so there is nothing to pay.';
  if (kind === 'booking') {
    const price = parsePrice(d.agreedPrice);
    if (!price) return 'The price is not agreed yet. TEHCS will contact you.';
    return { ...price, parts: [{ name: `TEHCS booking ${d.date || ''}`.trim(), amount: price.amount }] };
  }
  if (kind === 'stay') {
    if (d.status === 'requested') return 'TEHCS confirms this stay first. Then you can pay.';
    if (d.status === 'cancel_asked') return 'You asked to cancel this stay, so please do not pay for it now.';
    if (d.status !== 'confirmed') return 'This stay is not available, so there is nothing to pay.';
    const amount = Math.round(d.total * 100);
    if (!(amount >= 30)) return 'This is too little to pay online. Please choose another way to pay.';
    return { amount, currency: d.currency, parts: [{ name: `TEHCS stay ${d.ref}`, amount }] };
  }
  const now = d.status === 'placed'; // paying at checkout: `checkOrder` looks at the prices
  if (now && d.payment !== PAY_ONLINE) return 'TEHCS confirms this order first. Then you can pay.';
  if (now) {
    const amount = Math.round(d.itemsTotal * 100);
    if (!(amount >= 30)) return 'This is too little to pay online. Please choose another way to pay.';
    // The delivery cost is agreed, and paid, afterwards.
    return { amount, currency: d.currency, parts: [{ name: `TEHCS order ${d.ref}`, amount }] };
  }
  if (d.delivery && d.deliveryFee == null) return 'The delivery cost is not agreed yet.';
  const parts = [
    { name: `TEHCS order ${d.ref}`, amount: Math.round((d.agreedPrice ?? d.itemsTotal) * 100) },
    { name: 'Delivery', amount: Math.round((d.deliveryFee ?? 0) * 100) },
  ].filter((p) => p.amount > 0);
  const amount = parts.reduce((a, p) => a + p.amount, 0);
  return amount > 0 ? { amount, currency: d.currency, parts } : 'There is nothing to pay.';
}

/** Letters and numbers that are easy to read out on the phone. */
const newRef = () => Array.from({ length: 8 },
  () => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[crypto.randomInt(32)]).join('');

/** { a: { b: [1] } } → a[b][0]=1, the way Stripe wants it. */
function encode(value, key = '', out = new URLSearchParams()) {
  if (value && typeof value === 'object') {
    for (const [k, v] of Object.entries(value)) encode(v, key ? `${key}[${k}]` : k, out);
  } else if (value != null) out.append(key, String(value));
  return out;
}

/** Checks that a webhook message was signed by Stripe in the last 5 minutes. */
function signedByStripe(rawBody, header, secret, now = Date.now()) {
  const parts = String(header || '').split(',').map((x) => x.split('='));
  const time = parts.find(([k]) => k === 't')?.[1];
  if (!time || !(Math.abs(now / 1000 - Number(time)) <= 300)) return false;
  const want = crypto.createHmac('sha256', secret).update(`${time}.`).update(rawBody).digest();
  return parts.some(([k, v]) => {
    const got = Buffer.from(k === 'v1' ? v || '' : '', 'hex');
    return got.length === want.length && crypto.timingSafeEqual(got, want);
  });
}

/** `key` gives the Stripe secret key; `notify(payment, record)` tells people. */
function makePayments({ db, admin, key, notify = async () => {}, fetch = globalThis.fetch }) {
  const { FieldValue, Timestamp } = admin.firestore;
  const payments = db.collection('payments');
  const isTest = () => key().includes('_test_');

  async function stripe(method, path, params, idempotencyKey) {
    const res = await fetch(`https://api.stripe.com/v1${path}`, {
      method,
      headers: {
        Authorization: `Bearer ${key()}`,
        'Stripe-Version': '2024-06-20',
        ...(params && { 'Content-Type': 'application/x-www-form-urlencoded' }),
        ...(idempotencyKey && { 'Idempotency-Key': idempotencyKey }),
      },
      body: params && encode(params).toString(),
    });
    const data = await res.json();
    if (!res.ok) {
      console.error('Stripe', method, path, res.status, data.error?.code, data.error?.message);
      fail('internal', 'The payment company did not answer as expected. Please try again.');
    }
    return data;
  }

  let rate = null; // cedis for one pound
  async function ghsPerGbp() {
    if (rate && Date.now() - rate.at < 6 * 3600e3) return rate.value;
    try {
      const value = (await (await fetch(RATES, {})).json()).rates.GHS;
      if (value > 3 && value < 100) rate = { value, at: Date.now() };
    } catch (e) { console.error('Exchange rate', e.message); }
    return rate && Date.now() - rate.at < 7 * 864e5 ? rate.value : null;
  }

  /** A product as it is in its shop now: { price, stock, slack }, or null. */
  async function inShop(order, item) {
    const uk = order.currency === 'GBP';
    if (!/^[\w-]{1,128}$/.test(item.productId ?? '')) return null;
    if (order.vendorId || order.vendorName !== STORE) {
      const p = (await db.collection('fashion_products').doc(item.productId).get()).data();
      const v = p?.variants.find((x) => x.size === item.size && x.colour === item.colour);
      if (!v || !p.active || p.vendorId !== order.vendorId) return null;
      return { price: uk ? p.priceGbp : p.priceGhs, stock: v.qty, slack: 0 };
    }
    const r = await fetch(`${STORE_PRODUCTS}${item.productId}?key=${STORE_KEY}`, {});
    if (r.status === 404) return null;
    if (!r.ok) throw new Error(`store answered ${r.status}`);
    const { fields = {} } = await r.json();
    const number = (k) => {
      const v = fields[k] ?? {};
      const n = parseFloat(v.integerValue ?? v.doubleValue ?? v.stringValue);
      return Number.isNaN(n) ? null : n;
    };
    const own = number(uk ? 'price_gbp' : 'price_ghs');
    const stock = number('stock');
    if (own > 0 || !uk) return { price: own, stock, slack: 0 };
    const cedis = number('price_ghs');
    const perPound = cedis > 0 ? await ghsPerGbp() : null;
    return { price: perPound && cedis / perPound, stock, slack: RATE_SLACK };
  }

  /** An order that nobody at TEHCS has seen yet holds the prices the
   *  customer's phone sent. Before taking money, compare them with the shop. */
  async function checkOrder(order) {
    const items = Array.isArray(order.items) ? order.items : [];
    let found;
    try { found = await Promise.all(items.map((i) => inShop(order, i))); } catch (e) {
      console.error('Prices not checked', e.message);
      fail('failed-precondition', 'The prices could not be checked just now. Please try again in a minute.');
    }
    const wanted = {};
    items.forEach((item, n) => {
      const now = found[n];
      if (!Number.isInteger(item.qty) || item.qty < 1) fail('failed-precondition', 'This order is not complete. Please order again.');
      const key = [item.productId, item.size, item.colour].join('|');
      wanted[key] = (wanted[key] ?? 0) + item.qty;
      if (!now || !(now.price > 0) || (now.stock != null && now.stock < wanted[key])) {
        fail('failed-precondition', `${item.name} is not available any more. Please order again without it.`);
      }
      if (!(Math.abs(item.price - now.price) <= 0.0051 + now.price * now.slack)) {
        fail('failed-precondition', `The price of ${item.name} has changed. Please order again.`);
      }
    });
    const sum = items.reduce((a, i) => a + i.price * i.qty, 0);
    if (!items.length || Math.abs(sum - order.itemsTotal) > 0.0051) fail('failed-precondition', 'This order is not complete. Please order again.');
  }

  /** Brings our record in line with Stripe. Returns the payment as it is now. */
  async function sync(id) {
    const ref = payments.doc(id);
    const seen = (await ref.get()).data();
    if (!seen || seen.provider !== 'stripe' || seen.test !== isTest()) return seen ?? null;
    const s = await stripe('GET', `/checkout/sessions/${seen.session}?expand[]=payment_intent.latest_charge`);
    const paid = s.payment_status === 'paid';
    // Shown in the customer's own currency: compare what we asked for.
    const asked = s.currency_conversion ?? s;
    const currency = asked.source_currency ?? asked.currency;
    if (paid && (asked.amount_total !== seen.amount || currency !== seen.currency.toLowerCase())) {
      console.error('Payment', id, 'has a different amount at Stripe', asked.amount_total, currency);
      return seen;
    }
    const charge = s.payment_intent?.latest_charge;
    const refunded = charge?.amount_refunded ?? 0;
    const way = wayPaid(charge?.payment_method_details);
    // Some ways, such as a bank debit, take days: the customer is done, the
    // money is not here yet, and it can still fail.
    const failed = ['requires_payment_method', 'canceled'].includes(s.payment_intent?.status);
    const now = {
      status: paid ? (refunded >= seen.amount ? 'refunded' : refunded ? 'part_refunded' : 'paid')
        : s.status === 'complete' ? (failed ? 'expired' : 'processing')
          : s.status === 'expired' ? 'expired' : 'pending',
      refunded,
      disputed: charge?.disputed === true,
      ...(s.payment_intent && { intent: s.payment_intent.id }),
      ...(way && { method: way }),
    };

    const result = await db.runTransaction(async (tx) => {
      const p = (await tx.get(ref)).data();
      const target = db.collection(PLACES[p.kind]).doc(p.recordId);
      const record = (await tx.get(target)).data();
      const first = paid && !p.paidAt;
      const same = !first && Object.entries(now).every(([k, v]) => p[k] === v);
      if (same) return { p };
      const change = { ...now, updatedAt: FieldValue.serverTimestamp() };
      if (first) change.paidAt = FieldValue.serverTimestamp();

      if (record) {
        const other = record.payState?.id !== id;
        const settled = HAS_MONEY.includes(record.payState?.status);
        if (other && settled) {
          if (paid) change.duplicate = true; // paid twice: the admin gives one back
        } else if (!other || paid) {
          tx.update(target, {
            payState: { id, by: 'stripe', status: now.status, amount: p.amount, currency: p.currency, refunded, test: p.test },
            ...(p.kind === 'fashion' && paid && { paid: HAS_MONEY.includes(now.status) }),
          });
        }
      }
      tx.update(ref, change);
      return { p: { ...p, ...change }, record, first };
    });
    if (result.first) {
      await notify({ id, ...result.p }, result.record)
        .catch((e) => console.error('Payment message not sent', e));
    }
    return result.p;
  }

  /** The customer taps Pay now. Returns { url } to pay at, or { paid: true }. */
  async function start(auth, { kind, id } = {}) {
    if (!auth) fail('unauthenticated', 'Sign in first.');
    if (!Object.hasOwn(PLACES, kind ?? '') || !/^[\w-]{1,128}$/.test(id ?? '')) fail('invalid-argument', 'Unknown payment.');
    const target = db.collection(PLACES[kind]).doc(id);
    const read = async (get) => {
      const d = (await get(target)).data();
      if (!d || d.uid !== auth.uid) fail('not-found', 'This booking or order was not found.');
      return d;
    };
    let record = await read((r) => r.get());

    if (['pending', 'processing'].includes(record.payState?.status)) {
      const old = await sync(record.payState.id);
      if (old?.status === 'processing' && old.test === isTest()) {
        fail('failed-precondition', 'Your payment is on its way. Some ways to pay take a few days, so please do not pay again.');
      }
      if (old?.status === 'pending' && old.test === isTest()) {
        const owed = whatIsOwed(kind, record);
        if (owed.amount === old.amount && owed.currency === old.currency
          && old.expiresAt.toMillis() > Date.now() + 60000) return { url: old.url, paymentId: record.payState.id };
        // The price changed: the old payment page may not take money any more.
        await stripe('POST', `/checkout/sessions/${old.session}/expire`, {}).catch(() => {});
        await sync(record.payState.id);
      }
      record = await read((r) => r.get());
    }
    if (record.paid === true || HAS_MONEY.includes(record.payState?.status)) return { paid: true };
    if (record.payState?.status === 'refunded') fail('failed-precondition', 'This payment was given back. Please contact TEHCS.');
    const owed = whatIsOwed(kind, record);
    if (typeof owed === 'string') fail('failed-precondition', owed);
    const on = (await db.collection('payment_settings').doc('main').get()).data() ?? {};
    if (!PROVIDERS[owed.currency] || on[owed.currency] !== true) {
      fail('failed-precondition', 'Paying in the app is not available yet. TEHCS will tell you how to pay.');
    }

    if (kind === 'fashion' && record.status === 'placed') await checkOrder(record);

    const ref = payments.doc();
    const email = auth.token?.email || undefined;
    const expires = Math.floor(Date.now() / 1000) + SESSION_MINUTES * 60;
    const payRef = newRef();
    const session = await stripe('POST', '/checkout/sessions', {
      mode: 'payment',
      // No payment_method_types: Stripe offers every way to pay that is switched
      // on in its dashboard and suits this customer and amount.
      client_reference_id: ref.id,
      customer_email: email,
      line_items: owed.parts.map((p) => ({
        quantity: 1,
        price_data: { currency: owed.currency.toLowerCase(), unit_amount: p.amount, product_data: { name: p.name } },
      })),
      metadata: { paymentId: ref.id },
      payment_intent_data: { description: `TEHCS payment ${payRef}`, receipt_email: email, metadata: { paymentId: ref.id } },
      expires_at: expires,
      success_url: BACK,
      cancel_url: BACK,
    }, ref.id);

    const kept = await db.runTransaction(async (tx) => {
      const now = await read((r) => tx.get(r));
      const still = whatIsOwed(kind, now);
      // Two taps, or a price change in between: only one payment page may live.
      if (now.payState?.id !== record.payState?.id || now.paid === true
        || still.amount !== owed.amount || still.currency !== owed.currency) return false;
      tx.set(ref, {
        ref: payRef,
        kind,
        recordId: id,
        uid: auth.uid,
        customer: now.clientName || now.customerName || now.guestName || '',
        email: email ?? '',
        ...describe(kind, now),
        parts: owed.parts,
        amount: owed.amount,
        currency: owed.currency,
        refunded: 0,
        status: 'pending',
        provider: 'stripe',
        test: isTest(),
        session: session.id,
        url: session.url,
        expiresAt: Timestamp.fromMillis(expires * 1000),
        createdAt: FieldValue.serverTimestamp(),
      });
      tx.update(target, {
        payState: { id: ref.id, by: 'stripe', status: 'pending', amount: owed.amount, currency: owed.currency, refunded: 0, test: isTest() },
      });
      return true;
    });
    if (!kept) {
      await stripe('POST', `/checkout/sessions/${session.id}/expire`, {}).catch(() => {});
      fail('aborted', 'Something changed just now. Please tap Pay now again.');
    }
    return { url: session.url, paymentId: ref.id };
  }

  /** The customer is back in the app: did it work? */
  async function check(auth, isAdmin, { paymentId } = {}) {
    if (!auth) fail('unauthenticated', 'Sign in first.');
    if (!/^[\w-]{1,128}$/.test(paymentId ?? '')) fail('invalid-argument', 'Unknown payment.');
    const p = (await payments.doc(paymentId).get()).data();
    if (!p || (p.uid !== auth.uid && !isAdmin)) fail('not-found', 'This payment was not found.');
    return { status: (await sync(paymentId)).status };
  }

  /** Admin only: gives back all that is left, or `amount` in pence. */
  async function refund(isAdmin, { paymentId, amount } = {}) {
    if (!isAdmin) fail('permission-denied', 'Only the TEHCS admin can give money back.');
    if (!/^[\w-]{1,128}$/.test(paymentId ?? '')) fail('invalid-argument', 'Unknown payment.');
    const p = await sync(paymentId);
    if (p?.provider !== 'stripe' || !p.intent) fail('failed-precondition', 'This was not paid online.');
    if (p.test !== isTest()) fail('failed-precondition', 'This payment was made in the other Stripe mode (test or live).');
    const left = p.amount - p.refunded;
    const back = amount ?? left;
    if (!HAS_MONEY.includes(p.status)) fail('failed-precondition', 'There is no money to give back.');
    if (!Number.isInteger(back) || back < 1 || back > left) fail('invalid-argument', 'That is more than is left of this payment.');
    // Two clicks send the same key, so Stripe gives the money back once.
    await stripe('POST', '/refunds', { payment_intent: p.intent, amount: back, metadata: { paymentId } },
      `refund-${paymentId}-${p.refunded}-${back}`);
    const now = await sync(paymentId);
    return { status: now.status, refunded: now.refunded };
  }

  /** Stripe tells us something happened. Returns the HTTP status to answer. */
  async function webhook(rawBody, signature, secret) {
    if (!signedByStripe(rawBody, signature, secret)) return 400;
    const object = JSON.parse(rawBody.toString('utf8')).data?.object ?? {};
    let id = object.metadata?.paymentId;
    if (!id && typeof object.payment_intent === 'string') {
      id = (await payments.where('intent', '==', object.payment_intent).limit(1).get()).docs[0]?.id;
    }
    if (typeof id === 'string' && /^[\w-]{1,128}$/.test(id)) await sync(id);
    return 200;
  }

  return { start, check, refund, webhook, sync };
}

module.exports = { makePayments, parsePrice, whatIsOwed, describe, wayPaid, signedByStripe, encode };
