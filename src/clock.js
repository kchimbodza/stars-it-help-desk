// The app's idea of "now".
// Normally this is the real time.
// When the online app shows a copy of the Oracle data, "now" starts at the moment
// the copy was taken, so SLA results (Overdue, At Risk ...) match what Oracle showed.

// How far the app's "now" is from the real time, in milliseconds. 0 = real time.
let offset = 0;

// Makes "now" start at the given time (the moment the Oracle copy was taken).
export function startClockAt(time) {
  offset = time.getTime() - Date.now();
}

// The app's "now" as a number of milliseconds.
export function now() {
  return Date.now() + offset;
}

// The app's "now" as a Date.
export function nowDate() {
  return new Date(now());
}
