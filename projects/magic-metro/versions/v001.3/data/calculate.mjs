// Paper model only. No timetable, fare optimization or routing is implied.
import assert from 'node:assert/strict';

const days = 30;
const lineKm = 58.962;
const loopKm = 33.6;
const gateMinutes = 230;
const legMinutes = 57; // historical estimate
const fares = {35: 190, 45: 210, 60: 270, 90: 390};
const round = n => Number(n.toFixed(2));

function simulate(uses, legsPerUse) {
  const dailyUses = uses / days;
  const dailyLegs = dailyUses * legsPerUse;
  const km = uses * legsPerUse * lineKm;
  const fen = fares[uses] * 100;
  const away = [];
  for (let day = 1; day <= days; day++) {
    // Each day starts where the last ended. Home is Longyang Rd.
    if ((day * dailyLegs) % 2) away.push(day);
  }
  return {
    uses, legsPerUse, dailyUses, dailyLegs, yuan: fares[uses],
    km: round(km), equivalentLoops: round(km / loopKm),
    fenPerKm: round(fen / km), yuanPer100Km: round(fen / km),
    gateHours: uses * gateMinutes / 60,
    fenPerGateMinute: round(fen / (uses * gateMinutes)),
    fenPerTrainMinute: round(fen / (uses * legsPerUse * legMinutes)),
    minutesLeftPerUse: gateMinutes - legsPerUse * legMinutes,
    nightsAway: away.length, lastStop: away.includes(days) ? '滴水湖' : '龙阳路'
  };
}

const simple = simulate(90, 1);
const smaller = simulate(60, 3);
const large = simulate(90, 3);
const diff = {
  extraYuan: large.yuan - smaller.yuan,
  extraGateHours: large.gateHours - smaller.gateHours,
  fenSavedPer100Km: round(10000 * (smaller.yuan / smaller.km - large.yuan / large.km))
};
assert.equal(large.km, 15919.74);
assert.equal(large.nightsAway, 15);
assert.equal(smaller.nightsAway, 0);
assert.equal(large.lastStop, '龙阳路');
assert.deepEqual(diff, {extraYuan: 120, extraGateHours: 115, fenSavedPer100Km: 9.42});
console.log(JSON.stringify({
  assumptions: {days, lineKm, loopKm, gateMinutes, legMinutes, fares},
  fullUseYuan: Object.fromEntries(Object.entries(fares).map(([n, price]) => [n, round(price/n)])),
  simple, smaller, large, diff
}, null, 2));
