// TEHCS Stays: who hears about what. Each function gets the record before and
// after a change (null when there was none) and returns the alerts to send,
// as { to: 'admin' | uid, title, body }.

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const day = (iso) => {
  const m = /^(\d{4})-(\d\d)-(\d\d)$/.exec(iso || '');
  return m ? `${Number(m[3])} ${MONTHS[Number(m[2]) - 1]}` : '';
};
const dates = (b) => `${day(b.checkIn)} to ${day(b.checkOut)}`;

function bookingNews(before, after) {
  if (!after) return [];
  const what = `${after.title || 'a place'}, ${dates(after)}`;
  const out = [];
  const tell = (to, title, body) => { if (to) out.push({ to, title, body }); };
  if (!before) {
    tell('admin', 'New stay request', `${after.guestName || 'A guest'}: ${what}`);
    tell(after.ownerId, 'A guest asks for your place', `${what}. Is it free? Open My places to answer.`);
    return out;
  }
  if (after.status === 'requested' && after.ownerSays && before.ownerSays !== after.ownerSays) {
    tell('admin', after.ownerSays === 'yes' ? 'Owner says it is free' : 'Owner says it is not free', what);
  }
  if (before.status === after.status) return out;
  switch (after.status) {
    case 'confirmed':
      if (before.status === 'cancel_asked') {
        tell(after.uid, 'Your stay is not cancelled', `${what} is still booked. TEHCS will contact you.`);
        break;
      }
      tell(after.uid, 'Your stay is confirmed', `${what}. Open My stays to see the address and how to pay.`);
      tell(after.ownerId, 'Your place is booked', what);
      break;
    case 'declined':
      tell(after.uid, 'This stay is not available', `${what}. Open My stays to see why.`);
      break;
    case 'cancel_asked':
      tell('admin', 'A guest wants to cancel', `${after.guestName || 'A guest'}: ${what}`);
      break;
    case 'cancelled':
      if (before.status === 'requested') tell('admin', 'A guest took back a request', what);
      else {
        tell(after.uid, 'Your stay is cancelled', what);
        tell(after.ownerId, 'A booking is cancelled', `${what}. These nights are free again.`);
      }
      break;
  }
  return out;
}

function ownerNews(uid, before, after) {
  if (!after || before?.status === after.status) return [];
  if (after.status === 'pending') return [{ to: 'admin', title: 'New property owner', body: `${after.name || 'Someone'} asks to list a property` }];
  if (after.status === 'approved') return [{ to: uid, title: 'You are approved', body: 'Open List your property in the menu to add your places.' }];
  return [];
}

function placeNews(before, after) {
  if (!after || before?.status === after.status) return [];
  // Places the admin adds have no owner in the app.
  if (!after.ownerId) return [];
  const title = after.title || 'Your place';
  if (after.status === 'pending') return [{ to: 'admin', title: 'A place to check', body: title }];
  const text = {
    approved: 'is approved.',
    rejected: 'is not approved yet. Open My places to see why.',
    suspended: 'is paused. Open My places to see why.',
  }[after.status];
  return text ? [{ to: after.ownerId, title: 'TEHCS Stays', body: `${title} ${text}` }] : [];
}

module.exports = { bookingNews, ownerNews, placeNews };
