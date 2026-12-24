// Writes splits.json: fixed expenses and what everyone owes, for ../golden_test.dart.
//
// This program follows docs/MONEY_LOGIC.md on its own, with exact fractions, and shares no code with
// lib/. So the test finds mistakes in lib/, and not only changes. Run it only when a rule in
// MONEY_LOGIC.md changes: a result that changes here is a cent that moves from one person to another.
//
//   node test/golden/make_splits.mjs      (needs Node.js)

import { writeFileSync } from 'node:fs';

// A simple generator with a fixed start, so that the file is the same after every run.
let state = 20261223n;
function below(max) {
  state = (state * 6364136223846793005n + 1442695040888963407n) % 2n ** 64n;
  return Number((state >> 11n) % BigInt(max));
}
const pick = (list) => list[below(list.length)];
const between = (low, high) => low + below(high - low + 1);

function uuid() {
  const hex = Array.from({ length: 32 }, () => below(16).toString(16)).join('');
  return [hex.slice(0, 8), hex.slice(8, 12), hex.slice(12, 16), hex.slice(16, 20), hex.slice(20)].join('-');
}

const members = Array.from({ length: 12 }, uuid);

// Between 1 and `most` different people, in no special order.
function somePeople(most) {
  const rest = members.map((_, index) => index);
  return Array.from({ length: between(1, most) }, () => rest.splice(below(rest.length), 1)[0]);
}

// Up to 10^12, the limit of an expense.
const total = () =>
  pick([
    () => between(1, 20),
    () => between(1, 100000),
    () => between(1, 100000),
    () => between(1, 1000000000000),
    () => 1000000000000,
    () => 999999999999,
  ])();

function hash(text) {
  let value = 0x811c9dc5n;
  for (const byte of new TextEncoder().encode(text)) value = ((value ^ BigInt(byte)) * 0x01000193n) % 2n ** 32n;
  return value;
}

const byMemberId = (a, b) => (members[a] < members[b] ? -1 : 1);

// 1 unit each to the first people after the start person, who comes from the id of the expense.
function equally(id, amount, people) {
  const sorted = [...people].sort(byMemberId);
  const count = BigInt(people.length);
  const start = hash(id) % count;
  const extra = BigInt(amount) % count;
  const owed = new Map();
  sorted.forEach((person, index) => {
    const turn = (BigInt(index) - start + count) % count;
    owed.set(person, Number(BigInt(amount) / count + (turn < extra ? 1n : 0n)));
  });
  return people.map((person) => owed.get(person));
}

// `ideals` holds a fraction [numerator, denominator] for each person.
function largestRemainder(amount, people, ideals) {
  const owed = ideals.map(([top, bottom]) => top / bottom);
  const cutOff = ideals.map(([top, bottom]) => [top % bottom, bottom]);
  const waiting = people.map((_, index) => index).sort((a, b) => byMemberId(people[a], people[b]));
  let left = BigInt(amount) - owed.reduce((a, b) => a + b, 0n);
  for (; left > 0n; left--) {
    let next = waiting[0];
    for (const index of waiting) {
      if (cutOff[index][0] * cutOff[next][1] > cutOff[next][0] * cutOff[index][1]) next = index;
    }
    waiting.splice(waiting.indexOf(next), 1);
    owed[next] += 1n;
  }
  return owed.map(Number);
}

function byWeight(amount, people, weights) {
  const sum = weights.reduce((a, b) => a + BigInt(b), 0n);
  return largestRemainder(amount, people, weights.map((weight) => [BigInt(amount) * BigInt(weight), sum]));
}

// Cuts `amount` into `count` parts of 0 or more.
function cut(amount, count) {
  const cuts = Array.from({ length: count - 1 }, () => below(amount + 1)).sort((a, b) => a - b);
  return [...cuts, amount].map((end, index) => end - (index === 0 ? 0 : cuts[index - 1]));
}

const makers = {
  equal(id) {
    const amount = total();
    const people = somePeople(12);
    return { total: amount, people, owed: equally(id, amount, people) };
  },
  exact() {
    const amount = total();
    const people = somePeople(12);
    const typed = cut(amount, people.length);
    return { total: amount, people, typed, owed: typed };
  },
  percent() {
    const amount = total();
    const people = somePeople(12);
    const typed = cut(10000, people.length);
    return { total: amount, people, typed, owed: byWeight(amount, people, typed) };
  },
  shares() {
    const amount = total();
    const people = somePeople(12);
    const most = pick([1, 3, 10, 1000000]);
    const typed = people.map((_, index) => (index === 0 ? between(1, most) : between(0, most)));
    return { total: amount, people, typed, owed: byWeight(amount, people, typed) };
  },
  adjustment(id) {
    for (;;) {
      const amount = total();
      const people = somePeople(12);
      const most = Math.ceil(amount / people.length);
      const typed = people.map(() => pick([0, between(0, most), -between(0, most)]) || 0);
      const rest = typed.reduce((sum, value) => sum - BigInt(value), BigInt(amount));
      // Nobody may owe less than zero, also without a leftover unit.
      if (rest < 0n || typed.some((value) => rest / BigInt(people.length) + BigInt(value) < 0n)) continue;
      const owed = equally(id, rest, people).map((value, index) => value + typed[index]);
      return { total: amount, people, typed, owed };
    }
  },
  itemized() {
    const items = Array.from({ length: between(1, 8) }, () => [between(1, pick([10, 5000, 1000000000])), somePeople(7)]);
    const people = [...new Set(items.flatMap(([, sharing]) => sharing))];
    const sum = items.reduce((a, [price]) => a + BigInt(price), 0n);
    // With tax and tip, with a discount, or the plain sum of the items.
    const amount = Math.max(1, Math.round((Number(sum) * pick([100, 119, 137, 80])) / 100));
    const ideals = people.map((person) => {
      let [top, bottom] = [0n, 1n];
      for (const [price, sharing] of items) {
        if (!sharing.includes(person)) continue;
        const count = BigInt(sharing.length);
        [top, bottom] = [top * count + BigInt(price) * bottom, bottom * count];
      }
      return [BigInt(amount) * top, bottom * sum];
    });
    return { total: amount, items, people, owed: largestRemainder(amount, people, ideals) };
  },
};

const lines = [];
for (const [method, make] of Object.entries(makers)) {
  for (let i = 0; i < 60; i++) {
    const id = uuid();
    lines.push(JSON.stringify({ method, id, ...make(id) }));
  }
}
const text = `{"members":${JSON.stringify(members)},\n"expenses":[\n${lines.join(',\n')}\n]}\n`;
writeFileSync(new URL('splits.json', import.meta.url), text);
