'use strict';

/**
 * Known dev-infrastructure noise that must NOT be reported as a real page
 * failure. This is deliberately narrow: it exists only to stop Vite's own
 * HMR/live-reload plumbing from tripping strict checks in bin/snapshot-page
 * and bin/journey. Nothing about application behavior is ever whitelisted
 * here — a reviewer should be able to read this file top to bottom and see
 * exactly what's ignored and why.
 *
 * config/dev.exs pins the Vite dev server to port 5288
 * (`static_url: [host: "localhost", port: 5288]`).
 */
const VITE_DEV_SERVER_PORT = '5288';

const KNOWN_NOISE = [
  {
    name: 'vite-dev-server-port',
    reason: 'Any request to the Vite dev server itself (asset/HMR websocket).',
    test: (url) => url.port === VITE_DEV_SERVER_PORT,
  },
  {
    name: 'vite-client-paths',
    reason: 'Vite client/HMR probe paths, even when proxied through the app origin.',
    test: (url) =>
      url.pathname.includes('/@vite/') ||
      url.pathname.includes('/@react-refresh') ||
      url.pathname.includes('__vite_ping'),
  },
];

/**
 * True if this URL is known dev-infrastructure noise that should never fail
 * a check on its own — covers both non-2xx/3xx responses from it and
 * requestfailed events against it (including net::ERR_ABORTED fired when a
 * browser context closes mid-poll).
 */
function isKnownNoise(urlString) {
  let url;
  try {
    url = new URL(urlString);
  } catch {
    return false;
  }
  return KNOWN_NOISE.some((rule) => rule.test(url));
}

module.exports = { isKnownNoise, VITE_DEV_SERVER_PORT, KNOWN_NOISE };
