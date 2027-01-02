// Twitch African Market: who hears about what, as in stays.js. Gets the order
// before and after a change and returns { to: 'admin' | uid, title, body }.
const cash = (n) => `GH₵ ${(n / 100).toFixed(2)}`;
const hasMoney = (o) => ['paid', 'part_refunded'].includes(o.payState?.status);
const KINDS = { express: 'express', scheduled: 'scheduled', prebooked: 'pre-booked' };

function orderNews(before, after) {
  if (!after) return [];
  const out = [];
  const tell = (to, title, body) => { if (to) out.push({ to, title, body }); };
  const name = `Your market order ${after.ref || ''}`;
  if (!before) {
    tell('admin', after.kind === 'express' ? 'New EXPRESS market order' : 'New market order',
      `${after.customerName || 'A customer'}: ${Math.round((after.total ?? 0) * 100) ? cash(Math.round(after.total * 100)) : ''}, ${after.area || ''}, ${KINDS[after.kind] ?? ''} for ${after.day || ''} ${after.slot || ''}`.trim());
    return out;
  }
  // For card payments the payment server thanks the customer.
  if (hasMoney(after) && !hasMoney(before) && after.payState.by === 'manual') {
    tell(after.uid, 'Payment received', `Thank you. TEHCS has received ${cash(after.payState.amount)}. We shop for you in time.`);
  }
  const back = (after.payState?.refunded ?? 0) - (before.payState?.refunded ?? 0);
  if (back > 0 && after.payState.id === before.payState?.id) {
    tell(after.uid, 'Money given back', `${cash(back)} for your market order ${after.ref || ''}.`);
  }
  if (before.status === after.status) return out;
  const text = {
    confirmed: 'is confirmed. Open My market orders to see how to pay.',
    shopping: ': we are at the market now. Keep your phone near in case we have a question.',
    packed: 'is bought and packed.',
    on_the_way: 'is on the way to you.',
    completed: 'is delivered. Thank you!',
    cancelled: 'is cancelled.',
  }[after.status];
  if (after.status === 'cancelled' && !after.cancelledByTehcs) tell('admin', 'A market order is cancelled', `${after.customerName || 'A customer'}, order ${after.ref || ''}`);
  else if (text) tell(after.uid, 'Twitch African Market', `${name}${text.startsWith(':') ? '' : ' '}${text}`);
  return out;
}

module.exports = { orderNews };
